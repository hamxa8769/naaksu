import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:pointycastle/export.dart';

import 'db.dart';

/// Attachment encryption: every file gets its own random AES-256-GCM key.
/// The encrypted file goes to the server's blob store; the key and blob id
/// travel inside the end-to-end encrypted message. GCM's tag also proves the
/// downloaded bytes were not changed.
class MediaCrypto {
  static final _rand = Random.secure();

  static Uint8List randomBytes(int n) => Uint8List.fromList(List.generate(n, (_) => _rand.nextInt(256)));

  /// Returns nonce || ciphertext || tag, and the key.
  static (Uint8List, Uint8List) encrypt(Uint8List plain, {Uint8List? key}) {
    key ??= randomBytes(32);
    final nonce = randomBytes(12);
    final gcm = GCMBlockCipher(AESEngine())..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    final ct = gcm.process(plain);
    return (Uint8List.fromList([...nonce, ...ct]), key);
  }

  /// Throws if the key is wrong or the bytes were changed.
  static Uint8List decrypt(Uint8List blob, Uint8List key) {
    if (blob.length < 12 + 16) throw const FormatException('blob too short');
    final nonce = Uint8List.sublistView(blob, 0, 12);
    final gcm = GCMBlockCipher(AESEngine())..init(false, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    return gcm.process(Uint8List.sublistView(blob, 12));
  }
}

extension MediaRefs on MediaRef {
  /// The same attachment with a new caption, as a message body; null if
  /// [body] is not an attachment.
  static String? withCaption(String body, String caption) {
    final r = MediaRef.tryParse(body);
    if (r == null) return null;
    final j = jsonDecode(body) as Map<String, dynamic>;
    j['caption'] = caption;
    return jsonEncode(j);
  }
}

/// What a media message's body holds (JSON).
class MediaRef {
  final String? blob; // server blob id, set once uploaded
  final String? key; // base64 AES key, set once uploaded
  final String? local; // cache key while still in the outbox
  final String mime;
  final int size;
  final int durationMs; // voice notes and videos
  final String caption;
  final String name; // documents: the file name
  final String thumb; // videos: a small JPEG preview, base64
  final String wave; // voice notes: loudness bars, one letter (a-z) each

  const MediaRef({
    this.blob,
    this.key,
    this.local,
    required this.mime,
    required this.size,
    this.durationMs = 0,
    this.caption = '',
    this.name = '',
    this.thumb = '',
    this.wave = '',
  });

  /// The name that marks a picture as a home-made sticker.
  static const stickerName = 'sticker.png';

  bool get uploaded => blob != null && key != null;

  /// A view-once photo, video or voice note after it was seen: only its kind
  /// is left.
  bool get gone => blob == null && local == null;
  MediaRef get seen => MediaRef(mime: mime, size: 0);
  String get cacheKey => blob ?? local!;

  // Read again and again while scrolling: the last ones are kept.
  static final _parsed = <String, MediaRef?>{};
  static MediaRef? tryParse(String body) {
    if (_parsed.length > 200) _parsed.clear();
    return _parsed.putIfAbsent(body, () => _parse(body));
  }

  static MediaRef? _parse(String body) {
    try {
      final j = jsonDecode(body) as Map<String, dynamic>;
      return MediaRef(
        blob: j['blob'] as String?,
        key: j['key'] as String?,
        local: j['local'] as String?,
        mime: (j['mime'] ?? 'application/octet-stream') as String,
        size: (j['size'] ?? 0) as int,
        durationMs: (j['dur'] ?? 0) as int,
        caption: (j['caption'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        thumb: (j['thumb'] ?? '') as String,
        wave: (j['wave'] ?? '') as String,
      );
    } catch (_) {
      return null;
    }
  }

  /// [forWire] drops the local cache key: the other phone has no use for it.
  String encode({bool forWire = false}) => jsonEncode({
        if (blob != null) 'blob': blob,
        if (key != null) 'key': key,
        if (local != null && !forWire) 'local': local,
        'mime': mime,
        'size': size,
        if (durationMs > 0) 'dur': durationMs,
        if (caption.isNotEmpty) 'caption': caption,
        if (name.isNotEmpty) 'name': name,
        if (name == stickerName) 'e': '🖼️', // what older apps show
        if (thumb.isNotEmpty) 'thumb': thumb,
        if (wave.isNotEmpty) 'wave': wave,
      });

  MediaRef uploadedAs(String blobId, String keyB64) => MediaRef(
        blob: blobId,
        key: keyB64,
        local: local,
        mime: mime,
        size: size,
        durationMs: durationMs,
        caption: caption,
        name: name,
        thumb: thumb,
        wave: wave,
      );
}

/// The blob store on the server (implemented by Api).
abstract class BlobServer {
  Future<String> uploadBlob(Uint8List bytes);
  Future<Uint8List> downloadBlob(String id);
}

/// Gets attachment bytes: from the local cache, else download and decrypt.
class MediaStore {
  final AppDb db;
  final BlobServer server;
  MediaStore(this.db, this.server);

  final _inflight = <String, Future<Uint8List>>{};

  // The photos looked at last, so scrolling back shows them at once.
  static const _keep = 24 * 1024 * 1024;
  final _mem = <String, Uint8List>{};
  int _memSize = 0;

  Uint8List? peek(MediaRef ref) => _mem[ref.cacheKey];

  void _remember(String key, Uint8List b) {
    if (b.length > _keep ~/ 4 || _mem.containsKey(key)) return;
    _mem[key] = b;
    _memSize += b.length;
    while (_memSize > _keep) {
      _memSize -= _mem.remove(_mem.keys.first)!.length;
    }
  }

  // Large files on another core: here they would freeze the screen.
  static Future<Uint8List> _decrypt(Uint8List blob, Uint8List key) async =>
      blob.length < 64 * 1024 ? MediaCrypto.decrypt(blob, key) : await compute(_decryptJob, (blob, key));
  static Uint8List _decryptJob((Uint8List, Uint8List) j) => MediaCrypto.decrypt(j.$1, j.$2);
  static (Uint8List, Uint8List) _encryptJob(Uint8List plain) => MediaCrypto.encrypt(plain);

  Future<Uint8List> bytes(MediaRef ref) {
    final hit = _mem.remove(ref.cacheKey);
    if (hit != null) {
      _mem[ref.cacheKey] = hit; // newest again
      return Future.value(hit);
    }
    // Block body on purpose: returning the removed Future from whenComplete
    // would make the Future wait for itself.
    return _inflight[ref.cacheKey] ??= _load(ref).then((b) {
      _remember(ref.cacheKey, b);
      return b;
    }).whenComplete(() {
      _inflight.remove(ref.cacheKey);
    });
  }

  Future<Uint8List> _load(MediaRef ref) async {
    for (final k in [ref.blob, ref.local]) {
      if (k == null) continue;
      final hit = await db.cachedMedia(k);
      if (hit != null) return hit.bytes;
    }
    if (!ref.uploaded) throw StateError('media not available');
    final plain = await _decrypt(await server.downloadBlob(ref.blob!), base64Decode(ref.key!));
    await db.cacheMedia(ref.blob!, ref.mime, plain);
    return plain;
  }

  /// Leaves nothing of it on this device (view once).
  Future<void> forget(MediaRef ref) async {
    final keys = [?ref.blob, ?ref.local];
    for (final k in keys) {
      final b = _mem.remove(k);
      if (b != null) _memSize -= b.length;
    }
    if (keys.isNotEmpty) await (db.delete(db.mediaCache)..where((c) => c.key.isIn(keys))).go();
  }

  /// Keeps freshly made media (a recording, a picked photo) on this device.
  Future<String> keepLocal(Uint8List bytes, String mime) async {
    final key = 'local-${base64Url.encode(MediaCrypto.randomBytes(12))}';
    await db.cacheMedia(key, mime, bytes);
    return key;
  }

  /// Encrypts and uploads an outbox attachment; returns the updated ref.
  Future<MediaRef> upload(MediaRef ref) async {
    if (ref.uploaded) return ref;
    final hit = await db.cachedMedia(ref.local!);
    if (hit == null) throw StateError('attachment lost before upload');
    final (blob, key) = hit.bytes.length < 64 * 1024 ? MediaCrypto.encrypt(hit.bytes) : await compute(_encryptJob, hit.bytes);
    final id = await server.uploadBlob(blob);
    await db.cacheMedia(id, ref.mime, hit.bytes); // so the sender plays it from cache too
    return ref.uploadedAs(id, base64Encode(key));
  }
}
