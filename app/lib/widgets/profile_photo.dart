import 'dart:typed_data';

import '../data/api.dart';
import '../data/db.dart';

/// Profile photos are public (like on WhatsApp, anyone who has your number
/// can see your picture), so they are stored unencrypted on the server and
/// cached on the phone after the first download.
class PhotoCache {
  static Api? api;
  static AppDb? db;
  static final _mem = <String, Future<Uint8List?>>{};

  static Future<Uint8List?> load(String blobId) {
    if (blobId.isEmpty) return Future.value(null);
    return _mem[blobId] ??= _fetch(blobId);
  }

  static Future<Uint8List?> _fetch(String id) async {
    final key = 'pub-$id';
    final hit = await db?.cachedMedia(key);
    if (hit != null) return hit.bytes;
    try {
      final bytes = await api!.downloadBlob(id);
      await db?.cacheMedia(key, 'image', bytes);
      return bytes;
    } catch (_) {
      _mem.remove(id); // try again next time
      return null;
    }
  }

  /// Remember a photo we just uploaded, so it shows without a download.
  static void prime(String blobId, Uint8List bytes) {
    _mem[blobId] = Future.value(bytes);
    db?.cacheMedia('pub-$blobId', 'image', bytes);
  }
}
