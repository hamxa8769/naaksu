import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/db.dart';

Message incoming(String id, String chat, int ts) => Message(
      id: id,
      chatId: chat,
      fromMe: false,
      body: 'hi $id',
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
    );

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDb db;
  setUp(() => db = AppDb.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('outgoing message sits in outbox until sent, status only moves forward', () async {
    await db.upsertContact('bob', '+923000000002', 'Bob');
    await db.ensureChat('bob');
    await db.addOutgoing(id: 'm1', chatId: 'bob', body: 'salam');

    expect((await db.outbox()).map((m) => m.id), ['m1']);

    await db.markSent('m1', 1000);
    expect(await db.outbox(), isEmpty);

    await db.advanceStatus('m1', MsgStatus.read);
    await db.advanceStatus('m1', MsgStatus.delivered); // late receipt must not go backwards
    final chats = await db.watchChats().first;
    expect(chats.single.lastStatus, MsgStatus.read);
    expect(chats.single.chat.lastText, 'salam');
  });

  test('incoming duplicates are ignored and unread counts up', () async {
    await db.upsertContact('alice', '+923000000001', 'Alice');
    await db.ensureChat('alice');

    expect(await db.addIncoming(incoming('a1', 'alice', 1), chatOpen: false), isTrue);
    expect(await db.addIncoming(incoming('a1', 'alice', 1), chatOpen: false), isFalse);
    expect(await db.addIncoming(incoming('a2', 'alice', 2), chatOpen: false), isTrue);

    var chat = (await db.watchChats().first).single.chat;
    expect(chat.unread, 2);

    final needReceipt = [for (final m in await db.markChatRead('alice')) m.id];
    expect(needReceipt.toSet(), {'a1', 'a2'});
    chat = (await db.watchChats().first).single.chat;
    expect(chat.unread, 0);

    expect((await db.unsentReadReceipts()).length, 2);
    await db.markReadReceiptsSent(needReceipt);
    expect(await db.unsentReadReceipts(), isEmpty);
  });

  test('message opened while chat is open does not raise unread', () async {
    await db.ensureChat('alice');
    await db.addIncoming(incoming('a1', 'alice', 1), chatOpen: true);
    expect((await db.watchChats().first).single.chat.unread, 0);
  });

  test('pinned chats sort first', () async {
    await db.ensureChat('a');
    await db.ensureChat('b');
    await db.addIncoming(incoming('x1', 'a', 1), chatOpen: false);
    await db.addIncoming(incoming('x2', 'b', 2), chatOpen: false);
    expect((await db.watchChats().first).map((r) => r.chat.peerId), ['b', 'a']);
    await db.togglePin('a', true);
    expect((await db.watchChats().first).map((r) => r.chat.peerId), ['a', 'b']);
  });
}
