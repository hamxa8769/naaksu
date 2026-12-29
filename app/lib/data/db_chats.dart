import 'package:drift/drift.dart';

import 'db.dart';
import 'db_social.dart';
import 'group_rules.dart';
import 'media.dart';

/// How each chat is kept: archived, muted, favourite, locked, its wallpaper,
/// disappearing-message timer and live typing. All of this stays on this
/// phone, except the timer and live typing, which the other side is told.
extension ChatsDb on AppDb {
  Future<void> _set(Iterable<String> ids, ChatsCompanion c) => (update(chats)..where((x) => x.peerId.isIn(ids))).write(c);

  Future<Chat?> chat(String id) => (select(chats)..where((c) => c.peerId.equals(id))).getSingleOrNull();
  Stream<Chat?> watchChat(String id) => (select(chats)..where((c) => c.peerId.equals(id))).watchSingleOrNull();

  Future<void> setArchived(Iterable<String> ids, bool on) => _set(ids, ChatsCompanion(archived: Value(on), pinned: on ? const Value(false) : const Value.absent()));
  Future<void> setFavorite(Iterable<String> ids, bool on) => _set(ids, ChatsCompanion(favorite: Value(on)));
  Future<void> setLocked(Iterable<String> ids, bool on) => _set(ids, ChatsCompanion(locked: Value(on)));

  /// [until] in ms; 0 unmutes, a far future value mutes "always".
  Future<void> setMuted(Iterable<String> ids, int until) => _set(ids, ChatsCompanion(mutedUntil: Value(until)));
  static const mutedAlways = 32503680000000; // year 3000

  Future<void> setMarkedUnread(Iterable<String> ids, bool on) => _set(ids, ChatsCompanion(markedUnread: Value(on)));
  Future<void> setWallpaper(String id, String wallpaper) => _set([id], ChatsCompanion(wallpaper: Value(wallpaper)));

  /// Disappearing messages: seconds, 0 off.
  Future<void> setTimer(String id, int seconds) => _set([id], ChatsCompanion(timer: Value(seconds)));
  Future<void> setReadReceipts(String id, int v) => _set([id], ChatsCompanion(readReceipts: Value(v)));
  Future<void> setDeliveryReceipts(String id, int v) => _set([id], ChatsCompanion(deliveryReceipts: Value(v)));
  Future<void> setGuarded(String id, bool on) => _set([id], ChatsCompanion(guarded: Value(on)));
  Future<bool> isGuarded(String id) async => (await chat(id))?.guarded ?? false;
  Future<void> setKeep(String id, bool keep) => _set([id], ChatsCompanion(keepMine: Value(keep)));

  /// May [userId] delete a message for everyone here? In a group its rules
  /// decide; whether a phone follows it is up to that phone ([keepsDeleted]).
  Future<bool> mayDeleteForAll(String chatId, String userId) async =>
      !chatId.startsWith('g_') || ((await group(chatId))?.canDeleteForAll(userId) ?? true);

  /// I turned "delete for everyone" off for this chat: what others delete
  /// stays on this phone.
  Future<bool> keepsDeleted(String chatId) async => (await chat(chatId))?.keepMine ?? false;

  // ---- the agent's tasks ----
  Stream<List<AgentJob>> watchJobs() => (select(agentJobs)..orderBy([(j) => OrderingTerm.asc(j.at)])).watch();
  Future<List<AgentJob>> jobs() => (select(agentJobs)..orderBy([(j) => OrderingTerm.asc(j.at)])).get();
  Future<void> saveJob(AgentJob j) => into(agentJobs).insertOnConflictUpdate(j);
  Future<void> removeJob(String id) => (delete(agentJobs)..where((j) => j.id.equals(id))).go();

  Future<void> setLastSeenRule(String id, int v) => _set([id], ChatsCompanion(lastSeenRule: Value(v)));

  /// Live typing: my key ('' = off) and the other person's ('' = they are off).
  Future<void> setLiveKey(String id, String key) => _set([id], ChatsCompanion(liveKey: Value(key)));
  Future<void> setPeerLiveKey(String id, String key) => _set([id], ChatsCompanion(peerLiveKey: Value(key)));

  /// Removes every message of the chat on this phone; the chat stays.
  Future<void> clearChat(String id) => transaction(() async {
        final ids = await (selectOnly(messages)..addColumns([messages.id])..where(messages.chatId.equals(id))).map((r) => r.read(messages.id)!).get();
        await _forget(ids);
        await _set([id], const ChatsCompanion(lastText: Value(''), lastMessageId: Value(null), unread: Value(0), pinnedMessage: Value(null), pinnedUntil: Value(0)));
      });

  /// Removes the chat and its messages from this phone.
  Future<void> deleteChat(String id) => transaction(() async {
        await clearChat(id);
        await (delete(chats)..where((c) => c.peerId.equals(id))).go();
      });

  Future<void> _forget(List<String> ids) async {
    if (ids.isEmpty) return;
    final media = await (select(messages)..where((m) => m.id.isIn(ids) & m.kind.isIn(const ['image', 'video', 'voice', 'file', 'sticker']))).get();
    final keys = [
      for (final m in media) ...[MediaRef.tryParse(m.body)?.blob, MediaRef.tryParse(m.body)?.local],
    ].whereType<String>().toList();
    if (keys.isNotEmpty) await (delete(mediaCache)..where((c) => c.key.isIn(keys))).go();
    await (delete(reactions)..where((r) => r.messageId.isIn(ids))).go();
    await (delete(groupReceipts)..where((r) => r.messageId.isIn(ids))).go();
    await (delete(messages)..where((m) => m.id.isIn(ids))).go();
  }

  /// Deletes messages whose time is up (disappearing messages). Returns how many.
  Future<int> expireMessages({int? now}) => transaction(() async {
        final t = now ?? DateTime.now().millisecondsSinceEpoch;
        final gone = await (select(messages)..where((m) => m.expiresAt.isBiggerThanValue(0) & m.expiresAt.isSmallerOrEqualValue(t))).get();
        if (gone.isEmpty) return 0;
        await _forget([for (final m in gone) m.id]);
        // Chats whose last message went: show the one before it.
        for (final chatId in {for (final m in gone) m.chatId}) {
          final last = await (select(messages)
                ..where((m) => m.chatId.equals(chatId) & m.kind.equals('system').not())
                ..orderBy([(m) => OrderingTerm.desc(m.ts)])
                ..limit(1))
              .getSingleOrNull();
          final c = await chat(chatId);
          if (c != null && gone.any((m) => m.id == c.lastMessageId)) {
            await _set([chatId], ChatsCompanion(lastMessageId: Value(last?.id), lastText: Value(last == null ? '' : AppDb.previewOf(last)), lastFromMe: Value(last?.fromMe ?? false)));
          }
        }
        return gone.length;
      });

  /// Text messages (and captions) containing [q], newest first.
  Future<List<Message>> searchMessages(String q, {String? chatId, int limit = 60}) {
    final like = '%${q.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    return (select(messages)
          ..where((m) =>
              m.kind.isIn(const ['text', 'image', 'video', 'file']) &
              m.body.like(like) &
              (chatId == null ? const Constant(true) : m.chatId.equals(chatId)))
          ..orderBy([(m) => OrderingTerm.desc(m.ts)])
          ..limit(limit))
        .get();
  }

  /// Photos and videos, documents, and text with links, for a chat's gallery.
  Future<List<Message>> chatMedia(String chatId, List<String> kinds) => (select(messages)
        ..where((m) => m.chatId.equals(chatId) & m.kind.isIn(kinds))
        ..orderBy([(m) => OrderingTerm.desc(m.ts)]))
      .get();

  Future<List<Message>> chatLinks(String chatId) => (select(messages)
        ..where((m) => m.chatId.equals(chatId) & m.kind.equals('text') & (m.body.like('%http://%') | m.body.like('%https://%') | m.body.like('%www.%')))
        ..orderBy([(m) => OrderingTerm.desc(m.ts)]))
      .get();

  /// How many messages in the chat are newer than [ts] (where a message sits in the list).
  Future<int> countNewer(String chatId, int ts) async {
    final n = messages.id.count();
    return (await (selectOnly(messages)..addColumns([n])..where(messages.chatId.equals(chatId) & messages.ts.isBiggerThanValue(ts))).map((r) => r.read(n)!).getSingle());
  }

  /// What a chat's notification lists: unread messages from others, oldest first.
  Future<List<Message>> unreadForNotification(String chatId, {int max = 7}) async {
    final rows = await (select(messages)
          ..where((m) =>
              m.chatId.equals(chatId) &
              m.fromMe.equals(false) &
              m.readByMe.equals(false) &
              m.kind.isIn(const ['text', 'image', 'video', 'voice', 'file', 'location', 'contact', 'poll', 'sticker', 'event', 'once']))
          ..orderBy([(m) => OrderingTerm.desc(m.ts)])
          ..limit(max))
        .get();
    return rows.reversed.toList();
  }

  /// Everyone I have written to or called: the others are "unknown" to me.
  Future<List<String>> knownIds() async => [
        for (final id in await (selectOnly(messages, distinct: true)..addColumns([messages.chatId])..where(messages.fromMe.equals(true))).map((r) => r.read(messages.chatId)!).get())
          if (!id.startsWith('g_')) id,
      ];

  // ---------------- member tags ----------------

  Future<void> setTag(String groupId, String userId, String tag) => tag.isEmpty
      ? (delete(memberTags)..where((t) => t.groupId.equals(groupId) & t.userId.equals(userId))).go()
      : into(memberTags).insertOnConflictUpdate(MemberTagsCompanion.insert(groupId: groupId, userId: userId, tag: tag));

  Future<String> tagOf(String groupId, String userId) async =>
      (await (select(memberTags)..where((t) => t.groupId.equals(groupId) & t.userId.equals(userId))).getSingleOrNull())?.tag ?? '';

  /// userId -> tag, for one group.
  Stream<Map<String, String>> watchTags(String groupId) =>
      (select(memberTags)..where((t) => t.groupId.equals(groupId))).watch().map((rows) => {for (final r in rows) r.userId: r.tag});

  /// Someone I have chatted with one-to-one (a "contact" for privacy).
  Future<bool> isContact(String userId) async {
    final c = await chat(userId);
    return c != null && c.lastMessageId != null;
  }

  /// Everyone I have a one-to-one chat with, sorted.
  Future<List<String>> contactIds() async {
    final rows = await (select(chats)..where((c) => c.isGroup.equals(false) & c.lastMessageId.isNotNull())).get();
    return [for (final c in rows) if (!c.peerId.startsWith('g_') && c.peerId != 'agent') c.peerId]..sort();
  }

  /// Whether this media is already on this device (without loading it).
  Future<bool> hasMedia(String key) async {
    if (key.isEmpty) return false;
    final n = mediaCache.key.count();
    return (await (selectOnly(mediaCache)..addColumns([n])..where(mediaCache.key.equals(key))).map((r) => r.read(n)!).getSingle()) > 0;
  }

  /// Storage: how much downloaded media each chat keeps on this device.
  Future<List<(String chatId, int bytes, int count)>> mediaUsage() async {
    final rows = await customSelect(
      'SELECT m.chat_id AS chat, SUM(length(c.bytes)) AS size, COUNT(*) AS n FROM messages m '
      "JOIN media_cache c ON c.key = coalesce(json_extract(m.body, '\$.blob'), json_extract(m.body, '\$.local')) "
      "WHERE m.kind IN ('image', 'video', 'voice', 'file') GROUP BY m.chat_id ORDER BY size DESC",
      readsFrom: {messages, mediaCache},
    ).get();
    return [for (final r in rows) (r.read<String>('chat'), r.read<int>('size'), r.read<int>('n'))];
  }

  /// Frees a chat's downloaded media (the messages stay; it downloads again when opened).
  Future<void> freeMedia(String chatId) async {
    final media = await (select(messages)..where((m) => m.chatId.equals(chatId) & m.kind.isIn(const ['image', 'video', 'voice', 'file', 'sticker']))).get();
    final keys = [for (final m in media) MediaRef.tryParse(m.body)?.blob].whereType<String>().toList();
    if (keys.isNotEmpty) await (delete(mediaCache)..where((c) => c.key.isIn(keys))).go();
  }

  // ---------------- polls ----------------

  Future<void> saveVote(String pollId, String userId, List<int> options, int ts) =>
      into(pollVotes).insertOnConflictUpdate(PollVotesCompanion.insert(messageId: pollId, userId: userId, options: options.join(','), ts: ts));

  /// Who chose what in a poll: userId -> option numbers.
  Stream<Map<String, List<int>>> watchVotes(String pollId) => (select(pollVotes)..where((v) => v.messageId.equals(pollId))).watch().map((rows) => {
        for (final r in rows)
          if (r.options.isNotEmpty) r.userId: [for (final o in r.options.split(',')) int.parse(o)],
      });

  // ---------------- scheduled messages ----------------

  Future<void> addScheduled(String id, String chatId, String body, int at) =>
      into(scheduled).insert(ScheduledCompanion.insert(id: id, chatId: chatId, body: body, sendAt: at));
  Future<List<ScheduledData>> dueScheduled(int now) => (select(scheduled)..where((s) => s.sendAt.isSmallerOrEqualValue(now))).get();
  Stream<List<ScheduledData>> watchScheduled(String chatId) =>
      (select(scheduled)..where((s) => s.chatId.equals(chatId))..orderBy([(s) => OrderingTerm.asc(s.sendAt)])).watch();
  Future<void> removeScheduled(String id) => (delete(scheduled)..where((s) => s.id.equals(id))).go();

  /// Groups both of us are in.
  Future<List<Group>> commonGroups(String userId) async {
    final ids = await (selectOnly(groupMembers)..addColumns([groupMembers.groupId])..where(groupMembers.userId.equals(userId)))
        .map((r) => r.read(groupMembers.groupId)!)
        .get();
    if (ids.isEmpty) return const [];
    return (select(groups)..where((g) => g.id.isIn(ids))).get();
  }
}
