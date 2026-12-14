import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/e2e.dart';

/// Behaves like the Go server's key directory.
class FakeKeyServer {
  final keys = <String, Map<String, dynamic>>{};
  final preKeys = <String, List<Map<String, dynamic>>>{};
  int bundlesServed = 0;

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
      'signedPreKey': k['signedPreKey'],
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
    expect(utf8.decode(base64Decode(c1), allowMalformed: true), isNot(contains('Salam')));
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
    final bytes = base64Decode(c);
    bytes[bytes.length - 12] ^= 1;
    await expectLater(bob.decrypt('alice', k, base64Encode(bytes)), throwsA(anything));
  });

  test('padding hides exact length', () async {
    final (_, a) = await alice.encrypt('bob', Plain('text', 'hi'));
    final (_, b) = await alice.encrypt('bob', Plain('text', 'hello there, how are you'));
    expect(base64Decode(a).length, base64Decode(b).length);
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
