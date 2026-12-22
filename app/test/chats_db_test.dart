import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/db_chats.dart';
import 'package:naaksu/data/db_social.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDb db;
  setUp(() async {
    db = AppDb.forTesting(NativeDatabase.memory());
    await db.upsertContact('bob', '+92', 'Bob');
    await db.ensureChat('bob');
  });
  tearDown(() => db.close());

  test('with a timer on, sent messages disappear when their time is up', () async {
    await db.addOutgoing(id: 'kept', chatId: 'bob', body: 'pehle');
    await db.setTimer('bob', 60);
    final m = await db.addOutgoing(id: 'goes', chatId: 'bob', body: 'gayab');
    expect(m.expiresAt, m.ts + 60000);
    expect((await db.messageById('kept'))!.expiresAt, 0);
    expect(await db.expireMessages(now: m.ts + 59000), 0);
    expect(await db.expireMessages(now: m.ts + 61000), 1);
    expect(await db.messageById('goes'), isNull);
    final chat = (await db.watchChats().first).single.chat;
    expect((chat.lastMessageId, chat.lastText), ('kept', 'pehle'), reason: 'the list shows what is left');
  });

  test('clear keeps the chat, delete removes it; marked unread clears on reading', () async {
    await db.addOutgoing(id: 'm1', chatId: 'bob', body: 'x');
    await db.setStarred(['m1'], true);
    await db.setMarkedUnread(['bob'], true);
    expect((await db.chat('bob'))!.markedUnread, isTrue);
    await db.markChatRead('bob');
    expect((await db.chat('bob'))!.markedUnread, isFalse);
    await db.clearChat('bob');
    expect(await db.messageById('m1'), isNull);
    expect((await db.chat('bob'))!.lastText, '');
    await db.deleteChat('bob');
    expect(await db.chat('bob'), isNull);
  });

  test('archive, mute, favourite and lock are remembered', () async {
    await db.setArchived(['bob'], true);
    await db.setMuted(['bob'], ChatsDb.mutedAlways);
    await db.setFavorite(['bob'], true);
    await db.setLocked(['bob'], true);
    final c = (await db.chat('bob'))!;
    expect((c.archived, c.mutedUntil, c.favorite, c.locked), (true, ChatsDb.mutedAlways, true, true));
  });

  test('search finds words in messages and captions, not in others\' chats', () async {
    await db.addOutgoing(id: 'm1', chatId: 'bob', body: 'Kal bazaar chalein?');
    await db.upsertContact('eve', '+93', 'Eve');
    await db.ensureChat('eve');
    await db.addOutgoing(id: 'm2', chatId: 'eve', body: 'bazaar band hai');
    expect((await db.searchMessages('BAZAAR')).map((m) => m.id).toSet(), {'m1', 'm2'});
    expect((await db.searchMessages('bazaar', chatId: 'bob')).map((m) => m.id), ['m1']);
    expect(await db.searchMessages('100%'), isEmpty);
  });

  test('common groups and links', () async {
    await db.saveGroup('g_1', 'Dost', 'me', 1, ['me', 'bob']);
    await db.saveGroup('g_2', 'Office', 'me', 1, ['me', 'eve']);
    expect((await db.commonGroups('bob')).map((g) => g.name), ['Dost']);
    await db.addOutgoing(id: 'l1', chatId: 'bob', body: 'dekho https://naaksu.app');
    await db.addOutgoing(id: 'l2', chatId: 'bob', body: 'koi link nahi');
    expect((await db.chatLinks('bob')).map((m) => m.id), ['l1']);
  });
}
