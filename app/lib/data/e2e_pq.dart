// The Signal library has no quantum-safe handshake, so the two halves of one
// are written here with its own building blocks. Its version is pinned.
// ignore_for_file: implementation_imports
import 'dart:convert';
import 'dart:typed_data';

import 'package:libsignal_protocol_dart/libsignal_protocol_dart.dart';
import 'package:libsignal_protocol_dart/src/invalid_message_exception.dart';
import 'package:libsignal_protocol_dart/src/kdf/hkdfv3.dart';
import 'package:libsignal_protocol_dart/src/ratchet/chain_key.dart';
import 'package:libsignal_protocol_dart/src/ratchet/root_key.dart';
import 'package:libsignal_protocol_dart/src/state/local_storage_protocol.pb.dart';
import 'package:optional/optional.dart';
import 'package:pqcrypto/pqcrypto.dart';

/// PQXDH, Signal's quantum-safe way to start a session: the usual four
/// Curve25519 agreements plus a secret sent with ML-KEM-768 (FIPS 203), all
/// mixed into the first keys. To read a recorded chat later, someone has to
/// break both. https://signal.org/docs/specifications/pqxdh/
///
/// Kept simple on purpose: the ML-KEM key is the signed one, replaced every
/// week with the signed prekey, and not a one-time key per chat. Like
/// WhatsApp's and Signal's first version it protects against recording now
/// and decrypting later; the identity keys themselves are still Curve25519.
class Pqxdh {
  static const _prefix = 'pq1.';
  static const publicKeyLength = 1184, cipherTextLength = 1088;
  static final _info = Uint8List.fromList(utf8.encode('Naaksu_PQXDH_CURVE25519_SHA-256_ML-KEM-768'));

  static (Uint8List public, Uint8List private) newKey() => PqcKem.kyber768.generateKeyPair();

  /// What the identity key signs. The label keeps this signature from being
  /// passed off as one over another kind of key.
  static Uint8List signed(Uint8List kemKey) => Uint8List.fromList([...utf8.encode('Naaksu ML-KEM-768 prekey'), ...kemKey]);

  // ---------------- on the wire ----------------

  /// A first message with the ML-KEM ciphertext in front.
  static String wrap(Uint8List kemCipherText, String body) => '$_prefix${base64Encode(kemCipherText)}.$body';

  /// The ML-KEM ciphertext (null in an ordinary first message) and the rest.
  static (Uint8List?, String) unwrap(String body) {
    if (!body.startsWith(_prefix)) return (null, body);
    final parts = body.split('.');
    if (parts.length != 3) throw const FormatException('bad first message');
    return (base64Decode(parts[1]), parts[2]);
  }

  // ---------------- the handshake ----------------

  static (RootKey, ChainKey) _keys(List<int> agreements, Uint8List kemSecret) {
    final kdf = HKDFv3();
    final secret = Uint8List.fromList([...List.filled(32, 0xFF), ...agreements, ...kemSecret]);
    final out = kdf.deriveSecrets(secret, _info, 64);
    return (RootKey(kdf, out.sublist(0, 32)), ChainKey(kdf, out.sublist(32), 0));
  }

  static SessionState _state(IdentityKeyPair mine, IdentityKey theirs) => SessionState()
    ..sessionVersion = CiphertextMessage.currentVersion
    ..remoteIdentityKey = theirs
    ..localIdentityKey = mine.getPublicKey();

  /// Starts a session from [b]. [kemKey] and [kemSignature] came with it.
  /// Returns the session and the ML-KEM ciphertext the other side needs.
  static (SessionState, Uint8List) start({
    required PreKeyBundle b,
    required Uint8List kemKey,
    required Uint8List kemSignature,
    required IdentityKeyPair mine,
    required int registrationId,
  }) {
    final theirs = b.getIdentityKey(), signedPreKey = b.getSignedPreKey()!;
    if (!Curve.verifySignature(theirs.publicKey, signedPreKey.serialize(), b.getSignedPreKeySignature()) ||
        !Curve.verifySignature(theirs.publicKey, signed(kemKey), kemSignature)) {
      throw InvalidKeyException('Invalid signature on device key!');
    }
    final base = Curve.generateKeyPair(), ratchet = Curve.generateKeyPair();
    final (cipherText, kemSecret) = PqcKem.kyber768.encapsulate(kemKey);
    final oneTime = b.getPreKey();
    final (root, chain) = _keys([
      ...Curve.calculateAgreement(signedPreKey, mine.getPrivateKey()),
      ...Curve.calculateAgreement(theirs.publicKey, base.privateKey),
      ...Curve.calculateAgreement(signedPreKey, base.privateKey),
      if (oneTime != null) ...Curve.calculateAgreement(oneTime, base.privateKey),
    ], kemSecret);
    final sending = root.createChain(signedPreKey, ratchet);
    final state = _state(mine, theirs)
      ..addReceiverChain(signedPreKey, chain)
      ..setSenderChain(ratchet, sending.$2)
      ..rootKey = sending.$1
      ..setUnacknowledgedPreKeyMessage(
          oneTime == null ? const Optional.empty() : Optional.ofNullable(b.getPreKeyId()), b.getSignedPreKeyId(), base.publicKey)
      ..localRegistrationId = registrationId
      ..remoteRegistrationId = b.getRegistrationId()
      ..aliceBaseKey = base.publicKey.serialize();
    return (state, cipherText);
  }

  /// The other side of [start], from the first message.
  static SessionState accept({
    required PreKeySignalMessage m,
    required Uint8List kemCipherText,
    required Uint8List kemPrivateKey,
    required IdentityKeyPair mine,
    required ECKeyPair signedPreKey,
    required ECKeyPair? oneTime,
    required int registrationId,
  }) {
    final theirBase = m.getBaseKey();
    final (root, chain) = _keys([
      ...Curve.calculateAgreement(m.getIdentityKey().publicKey, signedPreKey.privateKey),
      ...Curve.calculateAgreement(theirBase, mine.getPrivateKey()),
      ...Curve.calculateAgreement(theirBase, signedPreKey.privateKey),
      if (oneTime != null) ...Curve.calculateAgreement(theirBase, oneTime.privateKey),
    ], PqcKem.kyber768.decapsulate(kemPrivateKey, kemCipherText));
    return _state(mine, m.getIdentityKey())
      ..setSenderChain(signedPreKey, chain)
      ..rootKey = root
      ..localRegistrationId = registrationId
      ..remoteRegistrationId = m.getRegistrationId()
      ..aliceBaseKey = theirBase.serialize();
  }
}

/// Decrypts [m] with whichever session of [record] fits, newest first, and
/// returns the record to store.
///
/// The library's own loop tries them on the live record, and an attempt that
/// fails has already moved that session's keys along: after two phones start a
/// session at the same time, or move to a quantum-safe one, the session that
/// was tried first stops working. Here every attempt gets a copy.
///
/// [keepCurrent] says a session other than the current one may be read with,
/// but not become the one we send with.
Future<(Uint8List, SessionRecord)> decryptWithAny(
  SessionRecord record,
  SignalMessage m,
  SignalProtocolStore keys,
  SignalProtocolAddress address, {
  required bool Function(SessionState used, SessionState current) keepCurrent,
}) async {
  final bytes = record.serialize();
  List<SessionStructure> copies() {
    final r = RecordStructure.fromBuffer(bytes);
    return [r.currentSession, ...r.previousSessions];
  }

  final n = copies().length;
  Object? error;
  for (var i = 0; i < n; i++) {
    final one = _OneSession(SessionRecord.fromSessionState(SessionState.fromStructure(copies()[i])));
    final Uint8List plain;
    try {
      plain = await SessionCipher(one, keys, keys, keys, address).decryptFromSignal(m);
    } on InvalidMessageException catch (e) {
      error ??= e;
      continue;
    }
    final all = copies()..[i] = one.record.sessionState.structure;
    if (i > 0 && !keepCurrent(SessionState.fromStructure(all[i]), SessionState.fromStructure(all[0]))) {
      all.insert(0, all.removeAt(i));
    }
    final out = SessionRecord.fromSessionState(SessionState.fromStructure(all.first));
    out.previousSessionStates.addAll([for (final s in all.skip(1)) SessionState.fromStructure(s)]);
    return (plain, out);
  }
  throw error ?? InvalidMessageException('No valid sessions.');
}

class _OneSession implements SessionStore {
  SessionRecord record;
  _OneSession(this.record);

  @override
  Future<SessionRecord> loadSession(SignalProtocolAddress address) async => record;
  @override
  Future<void> storeSession(SignalProtocolAddress address, SessionRecord r) async => record = r;
  @override
  Future<bool> containsSession(SignalProtocolAddress address) async => true;
  @override
  Future<List<int>> getSubDeviceSessions(String name) async => const [];
  @override
  Future<void> deleteSession(SignalProtocolAddress address) async {}
  @override
  Future<void> deleteAllSessions(String name) async {}
}
