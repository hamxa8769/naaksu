import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/db_social.dart';
import 'package:naaksu/data/media.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDb db;
  setUp(() async {
    db = AppDb.forTesting(NativeDatabase.memory());
    await db.upsertContact('bob', '+92', 'Bob');
    await db.ensureChat('bob');
  });
  tearDown(() => db.close());

  Future<Message> mine(String id, {String kind = 'text', String body = 'salam'}) =>
      db.addOutgoing(id: id, chatId: 'bob', body: body, kind: kind);
  Future<void> theirs(String id, int ts) => db.addIncoming(
        Message(
          id: id,
          chatId: 'bob',
          fromMe: false,
          body: 'kal milte hain',
          kind: 'text',
          ts: ts,
          serverTs: ts,
          status: MsgStatus.delivered,
          readByMe: false,
          readReceiptSent: false,
          editedAt: 0,
          starred: false,
          forwarded: false,
          expiresAt: 0,
          preview: '',
        ),
        chatOpen: false,
      );

  test('only the sender edits, only for 15 minutes, and the chat list follows', () async {
    final m = await mine('m1');
    expect(await db.editMessage('m1', 'Walaikum salam', by: 'me', myId: 'me'), isTrue);
    final e = (await db.messageById('m1'))!;
    expect(e.body, 'Walaikum salam');
    expect(e.editedAt, greaterThan(0));
    expect((await db.watchChats().first).single.chat.lastText, 'Walaikum salam');
    // Someone else cannot change my message.
    expect(await db.editMessage('m1', 'hacked', by: 'bob', myId: 'me'), isFalse);
    // Too late.
    final later = m.ts + const Duration(minutes: 16).inMilliseconds;
    expect(await db.editMessage('m1', 'late', by: 'me', myId: 'me', now: later), isFalse);
    // An edit from the other phone may arrive a few minutes late.
    final now = DateTime.now().millisecondsSinceEpoch;
    await theirs('t1', now - const Duration(minutes: 17).inMilliseconds);
    expect(await db.editMessage('t1', 'kal 5 baje', by: 'bob', myId: 'me'), isTrue);
    await theirs('t2', now - const Duration(minutes: 21).inMilliseconds);
    expect(await db.editMessage('t2', 'x', by: 'bob', myId: 'me'), isFalse);
    expect(await db.editMessage('t1', '   ', by: 'bob', myId: 'me'), isFalse, reason: 'never to empty');
  });

  test('a photo edit changes only its caption; voice notes cannot be edited', () async {
    const ref = MediaRef(blob: 'b1', key: 'k', mime: 'image/jpeg', size: 10, caption: 'old');
    await mine('p1', kind: 'image', body: ref.encode());
    expect(await db.editMessage('p1', 'naya caption', by: 'me', myId: 'me'), isTrue);
    final r = MediaRef.tryParse((await db.messageById('p1'))!.body)!;
    expect((r.blob, r.caption), ('b1', 'naya caption'));
    await mine('v1', kind: 'voice', body: ref.encode());
    expect(await db.editMessage('v1', 'x', by: 'me', myId: 'me'), isFalse);
  });

  test('stars stay on this phone and survive until deleted for everyone', () async {
    await mine('m1');
    await theirs('t1', DateTime.now().millisecondsSinceEpoch);
    await db.setStarred(['m1', 't1'], true);
    expect((await db.watchStarred().first).map((m) => m.id).toSet(), {'m1', 't1'});
    await db.deleteForEveryone('t1', by: 'bob', myId: 'me');
    expect((await db.watchStarred().first).map((m) => m.id), ['m1']);
  });

  test('a pin shows until it runs out, and only for a message of that chat', () async {
    await mine('m1');
    await db.upsertContact('eve', '+93', 'Eve');
    await db.ensureChat('eve');
    final soon = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch;
    expect(await db.pinMessage('eve', 'm1', soon), isFalse, reason: 'not a message of that chat');
    expect(await db.pinMessage('bob', 'm1', soon), isTrue);
    expect((await db.watchPinned('bob').first)?.id, 'm1');
    await db.pinMessage('bob', 'm1', DateTime.now().millisecondsSinceEpoch - 1);
    expect(await db.watchPinned('bob').first, isNull, reason: 'expired');
    await db.pinMessage('bob', 'm1', soon);
    await db.pinMessage('bob', null, 0);
    expect(await db.watchPinned('bob').first, isNull);
  });

  test('forwarded copies are marked', () async {
    await db.addOutgoing(id: 'f1', chatId: 'bob', body: 'x', forwarded: true);
    expect((await db.messageById('f1'))!.forwarded, isTrue);
  });
}
