import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:libsignal_protocol_dart/libsignal_protocol_dart.dart';

import 'db.dart';

/// End-to-end encryption with the Signal protocol: X3DH to start a session,
/// then the Double Ratchet for every message, so each message has its own key
/// and an old key leak does not open past or future messages.
///
/// Private keys stay in the local database and never go to the server. The
/// server only ever sees ciphertext and who it is addressed to.
///
/// Phase 2 limits, on purpose: one device per account; a changed safety
/// number is shown in the chat but does not block sending (trust on first
/// use); the local database itself is not encrypted at rest yet.

/// What the server holds for us.
class KeyStatus {
  final String? identityKey; // base64, null if nothing uploaded
  final int preKeys;
  KeyStatus(this.identityKey, this.preKeys);
}

/// The public key directory on the server (implemented by Api).
abstract class KeyServer {
  Future<void> uploadKeys(Map<String, dynamic> keys);
  Future<KeyStatus> keyStatus();
  Future<Map<String, dynamic>> fetchBundle(String userId);
}

/// A decrypted message.
class Plain {
  final String kind; // text, voice, image, or a control kind (group, status, call, ...)
  final String body;

  /// Extra fields that must stay private too: group id, reply-to, the
  /// message's own id inside a group, etc.
  final Map<String, dynamic> extra;
  Plain(this.kind, this.body, [this.extra = const {}]);
}

class E2E {
  final AppDb db;
  final KeyServer server;

  /// Called when a contact's identity key changes (new phone or reinstall).
  void Function(String userId)? onIdentityChanged;

  late final DbSignalStore store = DbSignalStore(db, (name) => onIdentityChanged?.call(name));

  E2E(this.db, this.server);

  static const deviceId = 1;
  static const preKeyBatch = 100;
  static const preKeyLowWater = 25;
  static const signedPreKeyMaxAge = Duration(days: 7);

  SignalProtocolAddress _addr(String userId) => SignalProtocolAddress(userId, deviceId);

  // All ratchet operations run one at a time: two at once could read the
  // same session state and lose one update.
  Future<void> _tail = Future.value();
  Future<T> _locked<T>(Future<T> Function() fn) {
    final result = _tail.then((_) => fn());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  // ---------------- our keys ----------------

  /// Makes sure the server has our current public keys and enough one-time
  /// prekeys. Safe to call often (one small request when nothing is needed).
  Future<void> ensureKeys() => _locked(() async {
        final identity = await store.getIdentityKeyPair(); // creates on first run
        var spk = await store.currentSignedPreKey();
        final spkAge = DateTime.now().difference(await store.signedPreKeyCreated());
        final rotate = spk == null || spkAge > signedPreKeyMaxAge;
        if (rotate) spk = await store.newSignedPreKey(identity);

        final status = await server.keyStatus();
        final myKey = base64Encode(identity.getPublicKey().serialize());
        final sameIdentity = status.identityKey == myKey;
        final needPreKeys = !sameIdentity || status.preKeys < preKeyLowWater;
        if (sameIdentity && !rotate && !needPreKeys) return;

        final preKeys = needPreKeys ? await store.newPreKeys(preKeyBatch) : <PreKeyRecord>[];
        await server.uploadKeys({
          'registrationId': await store.getLocalRegistrationId(),
          'identityKey': myKey,
          'signedPreKey': {
            'id': spk.id,
            'publicKey': base64Encode(spk.getKeyPair().publicKey.serialize()),
            'signature': base64Encode(spk.signature),
          },
          'preKeys': [
            for (final p in preKeys) {'id': p.id, 'publicKey': base64Encode(p.getKeyPair().publicKey.serialize())},
          ],
        });
      });

  // ---------------- messages ----------------

  /// Encrypts for [userId]. Starts a session from their key bundle first if
  /// we have none. Returns the wire kind ('prekey' or 'whisper') and base64.
  Future<(String, String)> encrypt(String userId, Plain msg) => _locked(() async {
        final addr = _addr(userId);
        if (!await store.canSendTo(addr)) {
          final b = await server.fetchBundle(userId);
          await SessionBuilder.fromSignalStore(store, addr).processPreKeyBundle(_bundle(b));
        }
        final payload = utf8.encode(jsonEncode({'v': 1, 'k': msg.kind, 'b': msg.body, if (msg.extra.isNotEmpty) 'x': msg.extra}));
        final c = await SessionCipher.fromStore(store, addr).encrypt(_pad(Uint8List.fromList(payload)));
        final kind = c.getType() == CiphertextMessage.prekeyType ? 'prekey' : 'whisper';
        return (kind, base64Encode(c.serialize()));
      });

  /// Forgets the session with [userId]; the next message to them starts a new
  /// one from their current keys. Their identity key is remembered, so a change
  /// is still noticed and announced.
  Future<void> resetSession(String userId) => _locked(() => store.deleteSession(_addr(userId)));

  /// True for a message that was already decrypted once (delivered twice).
  static bool isDuplicate(Object error) => error is DuplicateMessageException;

  /// Decrypts a message from [userId]. Throws if it cannot be decrypted.
  Future<Plain> decrypt(String userId, String wireKind, String body) => _locked(() async {
        final cipher = SessionCipher.fromStore(store, _addr(userId));
        final bytes = base64Decode(body);
        final Uint8List padded;
        if (wireKind == 'prekey') {
          padded = await cipher.decrypt(PreKeySignalMessage(bytes));
        } else if (wireKind == 'whisper') {
          padded = await cipher.decryptFromSignal(SignalMessage.fromSerialized(bytes));
        } else {
          throw const FormatException('not an encrypted message');
        }
        final j = jsonDecode(utf8.decode(_unpad(padded))) as Map<String, dynamic>;
        return Plain(
          (j['k'] ?? 'text') as String,
          j['b'] as String,
          (j['x'] as Map<String, dynamic>?) ?? const {},
        );
      });

  /// The 60-digit safety number both people see for this chat. Matching
  /// numbers prove nobody is in the middle. Null before the first message.
  Future<String?> safetyNumber(String myId, String userId) async {
    final theirs = await store.getIdentity(_addr(userId));
    if (theirs == null) return null;
    final mine = (await store.getIdentityKeyPair()).getPublicKey();
    final fp = NumericFingerprintGenerator(5200).createFor(
      2,
      Uint8List.fromList(utf8.encode(myId)),
      mine,
      Uint8List.fromList(utf8.encode(userId)),
      theirs,
    );
    return fp.displayableFingerprint.getDisplayText();
  }

  static PreKeyBundle _bundle(Map<String, dynamic> j) {
    Uint8List b(String s) => base64Decode(s);
    final spk = j['signedPreKey'] as Map<String, dynamic>;
    final pk = j['preKey'] as Map<String, dynamic>?;
    return PreKeyBundle(
      j['registrationId'] as int,
      (j['deviceId'] ?? deviceId) as int,
      pk?['id'] as int?,
      pk == null ? null : Curve.decodePoint(b(pk['publicKey'] as String), 0),
      spk['id'] as int,
      Curve.decodePoint(b(spk['publicKey'] as String), 0),
      b(spk['signature'] as String),
      IdentityKey.fromBytes(b(j['identityKey'] as String), 0),
    );
  }

  // Pad to a multiple of 160 bytes (as Signal does) so the length of the
  // ciphertext says little about the length of the message.
  static const _block = 160;

  static Uint8List _pad(Uint8List m) {
    final len = ((m.length + 1 + _block - 1) ~/ _block) * _block;
    final out = Uint8List(len)..setRange(0, m.length, m);
    out[m.length] = 0x80;
    return out;
  }

  static Uint8List _unpad(Uint8List p) {
    var i = p.length - 1;
    while (i >= 0 && p[i] == 0) {
      i--;
    }
    if (i < 0 || p[i] != 0x80) throw const FormatException('bad padding');
    return Uint8List.sublistView(p, 0, i);
  }
}

/// Signal protocol state kept in the app database.
class DbSignalStore extends SignalProtocolStore {
  final AppDb db;
  final void Function(String userId) _identityChanged;
  DbSignalStore(this.db, this._identityChanged);

  IdentityKeyPair? _identity;
  int? _regId;

  // ---- small values ----

  Future<Uint8List?> _get(String key) async =>
      (await (db.select(db.signalKv)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> _put(String key, Uint8List value) =>
      db.into(db.signalKv).insertOnConflictUpdate(SignalKvCompanion.insert(key: key, value: value));

  // Stored as decimal text: 64-bit ByteData accessors do not exist on the web.
  Future<int?> _getInt(String key) async {
    final v = await _get(key);
    return v == null ? null : int.parse(utf8.decode(v));
  }

  Future<void> _putInt(String key, int v) => _put(key, Uint8List.fromList(utf8.encode('$v')));

  // ---- identity ----

  @override
  Future<IdentityKeyPair> getIdentityKeyPair() async {
    if (_identity != null) return _identity!;
    final saved = await _get('identity');
    if (saved != null) return _identity = IdentityKeyPair.fromSerialized(saved);
    final kp = generateIdentityKeyPair();
    // Both or neither: a half-written identity would break key upload.
    await db.transaction(() async {
      await _put('identity', kp.serialize());
      await _putInt('regId', generateRegistrationId(false));
    });
    return _identity = kp;
  }

  @override
  Future<int> getLocalRegistrationId() async {
    if (_regId != null) return _regId!;
    await getIdentityKeyPair();
    var id = await _getInt('regId');
    if (id == null) {
      // Repairs state left by an older build that crashed between the writes.
      id = generateRegistrationId(false);
      await _putInt('regId', id);
    }
    return _regId = id;
  }

  @override
  Future<IdentityKey?> getIdentity(SignalProtocolAddress address) async {
    final row = await (db.select(db.signalIdentities)..where((t) => t.address.equals(address.toString())))
        .getSingleOrNull();
    return row == null ? null : IdentityKey.fromBytes(row.identityKey, 0);
  }

  @override
  Future<bool> saveIdentity(SignalProtocolAddress address, IdentityKey? identityKey) async {
    if (identityKey == null) return false;
    final old = await getIdentity(address);
    final changed = old != null && !_same(old.serialize(), identityKey.serialize());
    if (old != null && !changed) return false;
    await db.into(db.signalIdentities).insertOnConflictUpdate(
        SignalIdentitiesCompanion.insert(address: address.toString(), identityKey: identityKey.serialize()));
    if (changed) _identityChanged(address.getName());
    return changed;
  }

  // Trust on first use: a changed key is accepted (and announced in the chat
  // through saveIdentity) rather than blocking the conversation.
  @override
  Future<bool> isTrustedIdentity(SignalProtocolAddress address, IdentityKey? identityKey, Direction direction) async =>
      true;

  static bool _same(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ---- one-time prekeys ----

  Future<List<PreKeyRecord>> newPreKeys(int count) async {
    final start = await _getInt('nextPreKeyId') ?? 1;
    final keys = generatePreKeys(start, count);
    await db.batch((b) {
      for (final k in keys) {
        b.insert(db.signalPreKeys, SignalPreKeysCompanion.insert(id: Value(k.id), record: k.serialize()),
            mode: InsertMode.insertOrReplace);
      }
    });
    // generatePreKeys wraps ids at 0xFFFFFE; keep counting from where it stopped.
    await _putInt('nextPreKeyId', (start + count) % 0xFFFFFE);
    return keys;
  }

  @override
  Future<PreKeyRecord> loadPreKey(int preKeyId) async {
    final row = await (db.select(db.signalPreKeys)..where((t) => t.id.equals(preKeyId))).getSingleOrNull();
    if (row == null) throw InvalidKeyIdException('No such prekey: $preKeyId');
    return PreKeyRecord.fromBuffer(row.record);
  }

  @override
  Future<void> storePreKey(int preKeyId, PreKeyRecord record) => db
      .into(db.signalPreKeys)
      .insertOnConflictUpdate(SignalPreKeysCompanion.insert(id: Value(preKeyId), record: record.serialize()));

  @override
  Future<bool> containsPreKey(int preKeyId) async =>
      await (db.select(db.signalPreKeys)..where((t) => t.id.equals(preKeyId))).getSingleOrNull() != null;

  @override
  Future<void> removePreKey(int preKeyId) =>
      (db.delete(db.signalPreKeys)..where((t) => t.id.equals(preKeyId))).go();

  // ---- signed prekeys ----

  Future<SignedPreKeyRecord?> currentSignedPreKey() async {
    final id = await _getInt('signedPreKeyId');
    if (id == null) return null;
    return (await containsSignedPreKey(id)) ? loadSignedPreKey(id) : null;
  }

  Future<DateTime> signedPreKeyCreated() async =>
      DateTime.fromMillisecondsSinceEpoch(await _getInt('signedPreKeyTs') ?? 0);

  /// Makes a new signed prekey. Older ones are kept a while so messages
  /// already started with them still decrypt.
  Future<SignedPreKeyRecord> newSignedPreKey(IdentityKeyPair identity) async {
    final id = ((await _getInt('signedPreKeyId')) ?? 0) % 0xFFFFFE + 1;
    final spk = generateSignedPreKey(identity, id);
    await storeSignedPreKey(id, spk);
    await _putInt('signedPreKeyId', id);
    await _putInt('signedPreKeyTs', DateTime.now().millisecondsSinceEpoch);
    // Keep the newest three.
    final all = await (db.select(db.signalSignedPreKeys)..orderBy([(t) => OrderingTerm.desc(t.id)])).get();
    for (final old in all.skip(3)) {
      await removeSignedPreKey(old.id);
    }
    return spk;
  }

  @override
  Future<SignedPreKeyRecord> loadSignedPreKey(int signedPreKeyId) async {
    final row =
        await (db.select(db.signalSignedPreKeys)..where((t) => t.id.equals(signedPreKeyId))).getSingleOrNull();
    if (row == null) throw InvalidKeyIdException('No such signed prekey: $signedPreKeyId');
    return SignedPreKeyRecord.fromSerialized(row.record);
  }

  @override
  Future<List<SignedPreKeyRecord>> loadSignedPreKeys() async => [
        for (final r in await db.select(db.signalSignedPreKeys).get()) SignedPreKeyRecord.fromSerialized(r.record),
      ];

  @override
  Future<void> storeSignedPreKey(int signedPreKeyId, SignedPreKeyRecord record) => db
      .into(db.signalSignedPreKeys)
      .insertOnConflictUpdate(SignalSignedPreKeysCompanion.insert(id: Value(signedPreKeyId), record: record.serialize()));

  @override
  Future<bool> containsSignedPreKey(int signedPreKeyId) async =>
      await (db.select(db.signalSignedPreKeys)..where((t) => t.id.equals(signedPreKeyId))).getSingleOrNull() != null;

  @override
  Future<void> removeSignedPreKey(int signedPreKeyId) =>
      (db.delete(db.signalSignedPreKeys)..where((t) => t.id.equals(signedPreKeyId))).go();

  // ---- sessions ----

  @override
  Future<SessionRecord> loadSession(SignalProtocolAddress address) async {
    final row =
        await (db.select(db.signalSessions)..where((t) => t.address.equals(address.toString()))).getSingleOrNull();
    return row == null ? SessionRecord() : SessionRecord.fromSerialized(row.record);
  }

  @override
  Future<void> storeSession(SignalProtocolAddress address, SessionRecord record) => db
      .into(db.signalSessions)
      .insertOnConflictUpdate(SignalSessionsCompanion.insert(address: address.toString(), record: record.serialize()));

  @override
  Future<bool> containsSession(SignalProtocolAddress address) async =>
      await (db.select(db.signalSessions)..where((t) => t.address.equals(address.toString()))).getSingleOrNull() != null;

  /// True when we can encrypt to [address] without fetching a new bundle.
  Future<bool> canSendTo(SignalProtocolAddress address) async =>
      await containsSession(address) && (await loadSession(address)).sessionState.hasSenderChain();

  @override
  Future<List<int>> getSubDeviceSessions(String name) async => [
        for (final r in await (db.select(db.signalSessions)..where((t) => t.address.like('$name:%'))).get())
          if (!r.address.endsWith(':1')) int.parse(r.address.substring(r.address.lastIndexOf(':') + 1)),
      ];

  @override
  Future<void> deleteSession(SignalProtocolAddress address) =>
      (db.delete(db.signalSessions)..where((t) => t.address.equals(address.toString()))).go();

  @override
  Future<void> deleteAllSessions(String name) =>
      (db.delete(db.signalSessions)..where((t) => t.address.like('$name:%'))).go();
}
