import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show StringExpressionOperators, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/e2e.dart';
import 'package:crypto/crypto.dart';
import 'package:naaksu/data/e2e_pq.dart';
import 'package:pqcrypto/pqcrypto.dart' show PqcKem;

/// Behaves like the Go server's key directory.
class FakeKeyServer {
  final keys = <String, Map<String, dynamic>>{};
  final preKeys = <String, List<Map<String, dynamic>>>{};
  int bundlesServed = 0;

  /// Like a server or an app from before the quantum-safe keys.
  final withoutKem = <String>{};

  KeyServer forUser(String id) => _Client(this, id);
}

class _Client implements KeyServer {
  final FakeKeyServer s;
  final String me;
  _Client(this.s, this.me);

  @override
  Future<void> uploadKeys(Map<String, dynamic> k) async {
    if (s.keys[me]?['identityKey'] != k['identityKey']) s.preKeys[me] = [];
    s.keys[me] = k;
    s.preKeys[me]!.addAll((k['preKeys'] as List).cast<Map<String, dynamic>>());
  }

  @override
  Future<KeyStatus> keyStatus() async =>
      KeyStatus(s.keys[me]?['identityKey'] as String?, s.preKeys[me]?.length ?? 0);

  @override
  Future<Map<String, dynamic>> fetchBundle(String userId) async {
    final k = s.keys[userId]!;
    s.bundlesServed++;
    final list = s.preKeys[userId]!;
    return {
      'deviceId': 1,
      'registrationId': k['registrationId'],
      'identityKey': k['identityKey'],
      'signedPreKey': {...(k['signedPreKey'] as Map<String, dynamic>)}..removeWhere((key, _) => key.startsWith('kem') && s.withoutKem.contains(userId)),
      if (list.isNotEmpty) 'preKey': list.removeAt(0),
    };
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeKeyServer server;
  late AppDb aliceDb, bobDb;
  late E2E alice, bob;

  setUp(() async {
    server = FakeKeyServer();
    aliceDb = AppDb.forTesting(NativeDatabase.memory());
    bobDb = AppDb.forTesting(NativeDatabase.memory());
    alice = E2E(aliceDb, server.forUser('alice'));
    bob = E2E(bobDb, server.forUser('bob'));
    await alice.ensureKeys();
    await bob.ensureKeys();
  });
  tearDown(() async {
    await aliceDb.close();
    await bobDb.close();
  });

  test('keys are uploaded once and topped up when low', () async {
    expect(server.preKeys['bob']!.length, E2E.preKeyBatch);
    await bob.ensureKeys(); // nothing to do
    expect(server.preKeys['bob']!.length, E2E.preKeyBatch);
    server.preKeys['bob']!.removeRange(0, E2E.preKeyBatch - 10);
    await bob.ensureKeys();
    expect(server.preKeys['bob']!.length, 10 + E2E.preKeyBatch);
  });

  test('first message starts a session, replies use the ratchet', () async {
    final (k1, c1) = await alice.encrypt('bob', Plain('text', 'Salam Bob'));
    expect(k1, 'prekey');
    expect(utf8.decode(base64Decode(Pqxdh.unwrap(c1).$2), allowMalformed: true), isNot(contains('Salam')));
    expect(server.bundlesServed, 1);

    final p1 = await bob.decrypt('alice', k1, c1);
    expect((p1.kind, p1.body), ('text', 'Salam Bob'));

    final (k2, c2) = await bob.encrypt('alice', Plain('text', 'Walaikum salam'));
    expect(k2, 'whisper');
    expect((await alice.decrypt('bob', k2, c2)).body, 'Walaikum salam');

    // Session now confirmed both ways: no more prekey messages, no more bundles.
    final (k3, c3) = await alice.encrypt('bob', Plain('voice', 'note-ref'));
    expect(k3, 'whisper');
    expect(server.bundlesServed, 1);
    final p3 = await bob.decrypt('alice', k3, c3);
    expect((p3.kind, p3.body), ('voice', 'note-ref'));
  });

  test('messages can arrive out of order, but never twice', () async {
    final (k0, c0) = await alice.encrypt('bob', Plain('text', 'zero'));
    await bob.decrypt('alice', k0, c0);
    final (kr, cr) = await bob.encrypt('alice', Plain('text', 'ok'));
    await alice.decrypt('bob', kr, cr);

    final sent = [for (var i = 1; i <= 3; i++) await alice.encrypt('bob', Plain('text', 'm$i'))];
    expect((await bob.decrypt('alice', sent[2].$1, sent[2].$2)).body, 'm3');
    expect((await bob.decrypt('alice', sent[0].$1, sent[0].$2)).body, 'm1');
    expect((await bob.decrypt('alice', sent[1].$1, sent[1].$2)).body, 'm2');
    await expectLater(bob.decrypt('alice', sent[1].$1, sent[1].$2), throwsA(anything));
  });

  test('tampered ciphertext is rejected', () async {
    final (k, c) = await alice.encrypt('bob', Plain('text', 'secret'));
    final (kem, rest) = Pqxdh.unwrap(c);
    final bytes = base64Decode(rest);
    bytes[bytes.length - 12] ^= 1;
    await expectLater(bob.decrypt('alice', k, Pqxdh.wrap(kem!, base64Encode(bytes))), throwsA(anything));
  });

  test('padding hides exact length', () async {
    final (_, a) = await alice.encrypt('bob', Plain('text', 'hi'));
    final (_, b) = await alice.encrypt('bob', Plain('text', 'hello there, how are you'));
    expect(a.length, b.length);
  });

  test('safety numbers match on both sides', () async {
    expect(await alice.safetyNumber('alice', 'bob'), isNull);
    final (k, c) = await alice.encrypt('bob', Plain('text', 'x'));
    await bob.decrypt('alice', k, c);
    final a = await alice.safetyNumber('alice', 'bob');
    final b = await bob.safetyNumber('bob', 'alice');
    expect(a, hasLength(60));
    expect(a, b);
  });

  Future<void> say(E2E from, String fromId, E2E to, String toId, String text) async {
    final (k, c) = await from.encrypt(toId, Plain('text', text));
    expect((await to.decrypt(fromId, k, c)).body, text);
  }

  test('ML-KEM-768 gives the same bytes as Go, both ways', () {
    final cases = jsonDecode(File('test/fixtures/mlkem768_go.json').readAsStringSync()) as List;
    final kem = PqcKem.kyber768;
    String sha(Uint8List b) => base64Encode(sha256.convert(b).bytes);
    for (final c in cases) {
      final (ek, dk) = kem.generateKeyPair(base64Decode(c['seed'] as String));
      expect(sha(ek), c['ekSha']);
      final (ct, ss) = kem.encapsulate(ek, base64Decode(c['m'] as String));
      expect(sha(ct), c['ctSha']);
      expect(base64Encode(ss), c['ss']);
      expect(base64Encode(kem.decapsulate(dk, ct)), c['ss']);
      ct[int.parse(c['flip'] as String)] ^= 1;
      expect(base64Encode(kem.decapsulate(dk, ct)), c['rejected']);
    }
    expect(cases.length, 12);
  });

  test('new chats start quantum-safe, on both sides', () async {
    expect(await alice.quantumSafe('bob'), isNull);
    final (k, c) = await alice.encrypt('bob', Plain('text', 'one'));
    expect((k, c.startsWith('pq1.')), ('prekey', true));
    final (k2, c2) = await alice.encrypt('bob', Plain('text', 'two')); // still not answered
    expect(c2.startsWith('pq1.'), isTrue);
    expect((await bob.decrypt('alice', k2, c2)).body, 'two'); // whichever comes first
    expect((await bob.decrypt('alice', k, c)).body, 'one');
    expect(E2E.isDuplicate(await bob.decrypt('alice', k, c).then<Object>((_) => 'opened twice', onError: (Object e) => e)), isTrue);
    await say(bob, 'bob', alice, 'alice', 'salam');
    await say(alice, 'alice', bob, 'bob', 'walaikum');
    expect(await alice.quantumSafe('bob'), isTrue);
    expect(await bob.quantumSafe('alice'), isTrue);
  });

  test('the ML-KEM part is really used: change it and nothing opens', () async {
    final (k, c) = await alice.encrypt('bob', Plain('text', 'secret'));
    final p = c.split('.');
    final kem = base64Decode(p[1]);
    kem[5] ^= 1;
    await expectLater(bob.decrypt('alice', k, 'pq1.${base64Encode(kem)}.${p[2]}'), throwsA(anything));
    await expectLater(bob.decrypt('alice', k, p[2]), throwsA(anything)); // or without it
    expect((await bob.decrypt('alice', k, c)).body, 'secret'); // and a bad try breaks nothing
  });

  test('a quantum-safe key the other person did not sign is refused', () async {
    final spk = server.keys['bob']!['signedPreKey'] as Map<String, dynamic>;
    spk['kemKey'] = base64Encode(Pqxdh.newKey().$1);
    await expectLater(alice.encrypt('bob', Plain('text', 'x')), throwsA(anything));
  });

  test('an older app still works, and the chat moves over once it is updated', () async {
    server.withoutKem.addAll(['alice', 'bob']);
    await say(alice, 'alice', bob, 'bob', 'old');
    await say(bob, 'bob', alice, 'alice', 'old too');
    expect(await alice.quantumSafe('bob'), isFalse);
    final (lateKind, late) = await bob.encrypt('alice', Plain('text', 'late'));

    server.withoutKem.clear();
    await (aliceDb.delete(aliceDb.signalKv)..where((t) => t.key.like('kemAsk:%'))).go(); // a day later
    await say(alice, 'alice', bob, 'bob', 'new');
    expect(await alice.quantumSafe('bob'), isTrue);
    expect(await bob.quantumSafe('alice'), isTrue);

    // One that was still on its way opens, and does not take us back.
    expect((await alice.decrypt('bob', lateKind, late)).body, 'late');
    expect(await alice.quantumSafe('bob'), isTrue);
    for (var i = 0; i < 4; i++) {
      await say(bob, 'bob', alice, 'alice', 'b$i');
      await say(alice, 'alice', bob, 'bob', 'a$i');
    }
  });

  test('both start at the same moment: every message opens, then and later', () async {
    final a = [for (var i = 0; i < 3; i++) await alice.encrypt('bob', Plain('text', 'a$i'))];
    final b = [for (var i = 0; i < 3; i++) await bob.encrypt('alice', Plain('text', 'b$i'))];
    for (var i = 0; i < 3; i++) {
      expect((await bob.decrypt('alice', a[i].$1, a[i].$2)).body, 'a$i');
      expect((await alice.decrypt('bob', b[i].$1, b[i].$2)).body, 'b$i');
    }
    for (var round = 0; round < 4; round++) {
      final x = await alice.encrypt('bob', Plain('text', 'x$round')), y = await bob.encrypt('alice', Plain('text', 'y$round'));
      expect((await alice.decrypt('bob', y.$1, y.$2)).body, 'y$round');
      expect((await bob.decrypt('alice', x.$1, x.$2)).body, 'x$round');
    }
    expect(await alice.quantumSafe('bob'), isTrue);
  });

  test('a reinstall is noticed and the chat keeps working', () async {
    final (k, c) = await alice.encrypt('bob', Plain('text', 'before'));
    await bob.decrypt('alice', k, c);

    // Bob reinstalls: fresh database, new identity.
    await bobDb.close();
    bobDb = AppDb.forTesting(NativeDatabase.memory());
    bob = E2E(bobDb, server.forUser('bob'));
    await bob.ensureKeys();

    final changed = <String>[];
    alice.onIdentityChanged = changed.add;
    final (k2, c2) = await bob.encrypt('alice', Plain('text', 'new phone'));
    expect(k2, 'prekey');
    expect((await alice.decrypt('bob', k2, c2)).body, 'new phone');
    expect(changed, ['bob']);

    final (k3, c3) = await alice.encrypt('bob', Plain('text', 'got it'));
    expect((await bob.decrypt('alice', k3, c3)).body, 'got it');
  });
}
