import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/backup.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/db_social.dart';

void main() {
  late AppDb old, fresh;
  setUp(() {
    old = AppDb.forTesting(NativeDatabase.memory());
    fresh = AppDb.forTesting(NativeDatabase.memory());
  });
  tearDown(() async {
    await old.close();
    await fresh.close();
  });

  Future<void> msg(AppDb db, String id, String body, {bool mine = false, int status = MsgStatus.read, int ts = 1}) =>
      db.into(db.messages).insert(MessagesCompanion.insert(
          id: id, chatId: 'bob', fromMe: mine, body: body, ts: ts, status: Value(status), wire: const Value('SECRET-WIRE')));

  test('backup restores chats on a new phone, encrypted, without keys', () async {
    await old.upsertContact('bob', '+923002222222', 'Bob');
    await old.ensureChat('bob');
    await msg(old, 'm1', 'salam "Bob" \u{1F44B}');
    await msg(old, 'm2', 'wa salam', mine: true, ts: 2);
    await msg(old, 'm3', 'never sent', mine: true, status: MsgStatus.pending, ts: 3);
    await old.saveGroup('g_1', 'Dost', 'alice', 5, ['alice', 'bob']);
    await old.into(old.signalKv).insert(SignalKvCompanion.insert(key: 'identity', value: Uint8List.fromList([1, 2, 3])));

    final key = await BackupKey.derive('mera lamba password');
    final file = await BackupFile.create(old, 'alice', key);
    expect(latin1.decode(file), isNot(contains('salam')));

    // The new phone only has the file and the password.
    final again = await BackupKey.derive('mera lamba password', BackupFile.saltOf(file));
    await msg(fresh, 'm1', 'already here');
    await BackupFile.restore(fresh, 'alice', file, again);
    await BackupFile.restore(fresh, 'alice', file, again); // twice is harmless

    final msgs = {for (final m in await fresh.select(fresh.messages).get()) m.id: m};
    expect(msgs.keys, unorderedEquals(['m1', 'm2'])); // the unsent one is not resent
    expect(msgs['m1']!.body, 'already here'); // what is on the phone wins
    expect(msgs['m2']!.body, 'wa salam');
    expect(msgs['m2']!.fromMe, isTrue);
    expect(msgs['m2']!.wire, isNull);
    expect((await fresh.contact('bob'))!.name, 'Bob');
    expect((await fresh.group('g_1'))!.name, 'Dost');
    expect(await fresh.groupMemberIds('g_1'), unorderedEquals(['alice', 'bob']));
    expect(await fresh.select(fresh.signalKv).get(), isEmpty);
  });

  test('wrong password, damage and other accounts are refused', () async {
    await msg(old, 'm1', 'x');
    final key = await BackupKey.derive('sahi password');
    final file = await BackupFile.create(old, 'alice', key);
    final wrong = await BackupKey.derive('ghalat password', key.salt);
    await expectLater(BackupFile.restore(fresh, 'alice', file, wrong), throwsA(isA<BackupPasswordException>()));
    final damaged = Uint8List.fromList(file)..[file.length ~/ 2] ^= 1;
    await expectLater(BackupFile.restore(fresh, 'alice', damaged, key), throwsA(isA<BackupPasswordException>()));
    await expectLater(BackupFile.restore(fresh, 'mallory', file, key), throwsFormatException);
    await expectLater(BackupFile.restore(fresh, 'alice', Uint8List(100), key), throwsFormatException);
    expect(await fresh.select(fresh.messages).get(), isEmpty);
  });

  test('a notice from the server sits before the messages that followed it', () async {
    await msg(fresh, 'm1', 'hello group', ts: 200);
    await fresh.addSystem('bob', 'joined', ts: 100);
    expect([for (final m in await fresh.lastMessages('bob', 5)) m.body], ['joined', 'hello group']);
  });
}
