import 'package:drift/drift.dart';

import 'db.dart';
import 'media.dart';

/// Groups, status, calls, reactions, deletes and the control outbox.
extension SocialDb on AppDb {
  static const statusLifetime = Duration(hours: 24);

  // ---------------- groups ----------------

  Future<void> saveGroup(String id, String name, String createdBy, int createdAt, List<String> members) {
    return transaction(() async {
      await into(groups).insertOnConflictUpdate(
          GroupsCompanion.insert(id: id, name: name, createdBy: createdBy, createdAt: createdAt));
      await (delete(groupMembers)..where((m) => m.groupId.equals(id))).go();
      for (final u in members.toSet()) {
        await into(groupMembers).insert(GroupMembersCompanion.insert(groupId: id, userId: u));
      }
      await into(chats).insert(
        ChatsCompanion.insert(peerId: id, isGroup: const Value(true), lastTs: Value(createdAt)),
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  /// Admins, description, photo, permissions and invite secret of a group.
  Future<void> saveGroupMeta(String id, {String? admins, String? description, String? photo, String? perms, String? invite}) =>
      (update(groups)..where((g) => g.id.equals(id))).write(GroupsCompanion(
        admins: admins == null ? const Value.absent() : Value(admins),
        description: description == null ? const Value.absent() : Value(description),
        photo: photo == null ? const Value.absent() : Value(photo),
        perms: perms == null ? const Value.absent() : Value(perms),
        invite: invite == null ? const Value.absent() : Value(invite),
      ));

  Future<Group?> group(String id) => (select(groups)..where((g) => g.id.equals(id))).getSingleOrNull();

  Stream<Group?> watchGroup(String id) => (select(groups)..where((g) => g.id.equals(id))).watchSingleOrNull();

  Future<List<String>> groupMemberIds(String groupId) async =>
      [for (final m in await (select(groupMembers)..where((m) => m.groupId.equals(groupId))).get()) m.userId];

  Stream<List<String>> watchGroupMemberIds(String groupId) => (select(groupMembers)
        ..where((m) => m.groupId.equals(groupId)))
      .watch()
      .map((rows) => [for (final r in rows) r.userId]);

  static bool isGroupId(String id) => id.startsWith('g_');

  /// Copies of my group message still to deliver to the server.
  Future<List<String>> pendingCopies(String messageId) async => [
        for (final r in await (select(groupReceipts)
              ..where((r) => r.messageId.equals(messageId) & r.status.equals(MsgStatus.pending)))
            .get())
          r.userId,
      ];

  /// Records one member's state and moves the bubble to the lowest of all.
  Future<void> setGroupReceipt(String messageId, String userId, int status, [int? at]) {
    return transaction(() async {
      await (update(groupReceipts)
            ..where((r) => r.messageId.equals(messageId) & r.userId.equals(userId) & r.status.isSmallerThanValue(status)))
          .write(GroupReceiptsCompanion(status: Value(status)));
      if (at != null && status >= MsgStatus.delivered) {
        await (update(groupReceipts)..where((r) => r.messageId.equals(messageId) & r.userId.equals(userId) & r.deliveredAt.isNull()))
            .write(GroupReceiptsCompanion(deliveredAt: Value(at)));
        if (status == MsgStatus.read) {
          await (update(groupReceipts)..where((r) => r.messageId.equals(messageId) & r.userId.equals(userId) & r.readAt.isNull()))
              .write(GroupReceiptsCompanion(readAt: Value(at)));
        }
      }
      final all = await (select(groupReceipts)..where((r) => r.messageId.equals(messageId))).get();
      if (all.isEmpty) return;
      final lowest = all.map((r) => r.status).reduce((a, b) => a < b ? a : b);
      await (update(messages)
            ..where((m) => m.id.equals(messageId) & m.status.isSmallerThanValue(lowest)))
          .write(MessagesCompanion(status: Value(lowest)));
    });
  }

  /// Who has received / read one of my group messages (for "message info").
  Future<List<GroupReceipt>> groupReceiptsFor(String messageId) =>
      (select(groupReceipts)..where((r) => r.messageId.equals(messageId))).get();

  // ---------------- status ----------------

  Future<void> saveStatus(StatusUpdate s) => into(statuses).insertOnConflictUpdate(s);

  /// Live statuses (last 24 hours), newest first.
  Stream<List<StatusUpdate>> watchStatuses() {
    final since = DateTime.now().subtract(statusLifetime).millisecondsSinceEpoch;
    return (select(statuses)
          ..where((s) => s.ts.isBiggerThanValue(since))
          ..orderBy([(s) => OrderingTerm.desc(s.ts)]))
        .watch();
  }

  Future<void> markStatusViewed(String id) =>
      (update(statuses)..where((s) => s.id.equals(id))).write(const StatusesCompanion(viewed: Value(true)));

  /// [onlyBy]: a contact may only delete their own status.
  Future<void> deleteStatus(String id, {String? onlyBy}) => (delete(statuses)
        ..where((s) => s.id.equals(id) & (onlyBy == null ? const Constant(true) : s.userId.equals(onlyBy))))
      .go();

  Future<int> purgeOldStatuses() {
    final before = DateTime.now().subtract(statusLifetime).millisecondsSinceEpoch;
    return (delete(statuses)..where((s) => s.ts.isSmallerThanValue(before))).go();
  }

  // ---------------- calls ----------------

  Future<void> saveCall(CallLogData c) => into(callLog).insertOnConflictUpdate(c);

  Stream<List<CallLogData>> watchCalls() =>
      (select(callLog)..orderBy([(c) => OrderingTerm.desc(c.ts)])..limit(200)).watch();

  // ---------------- reactions ----------------

  /// An empty [emoji] removes the reaction.
  Future<void> setReaction(String messageId, String userId, String emoji) async {
    if (emoji.isEmpty) {
      await (delete(reactions)..where((r) => r.messageId.equals(messageId) & r.userId.equals(userId))).go();
    } else {
      await into(reactions)
          .insertOnConflictUpdate(ReactionsCompanion.insert(messageId: messageId, userId: userId, emoji: emoji));
    }
  }

  /// messageId -> emojis, for the messages of one chat.
  Stream<Map<String, List<Reaction>>> watchReactions(String chatId) {
    final q = select(reactions).join([innerJoin(messages, messages.id.equalsExp(reactions.messageId))])
      ..where(messages.chatId.equals(chatId));
    return q.watch().map((rows) {
      final out = <String, List<Reaction>>{};
      for (final r in rows) {
        final x = r.readTable(reactions);
        out.putIfAbsent(x.messageId, () => []).add(x);
      }
      return out;
    });
  }

  // ---------------- delete for everyone ----------------

  /// Wipes the content of a message but keeps a "deleted" placeholder.
  /// Only the original sender may do it ([by] must match).
  Future<bool> deleteForEveryone(String messageId, {required String by, required String myId}) {
    return transaction(() async {
      final m = await messageById(messageId);
      if (m == null) return false;
      final sender = m.fromMe ? myId : (m.senderId ?? m.chatId);
      if (sender != by) return false;
      await (update(messages)..where((x) => x.id.equals(messageId)))
          .write(const MessagesCompanion(kind: Value('deleted'), body: Value('')));
      await (delete(reactions)..where((r) => r.messageId.equals(messageId))).go();
      final c = await (select(chats)..where((c) => c.lastMessageId.equals(messageId))).getSingleOrNull();
      if (c != null) {
        await (update(chats)..where((x) => x.peerId.equals(c.peerId)))
            .write(const ChatsCompanion(lastText: Value('🚫 Ye message delete kar diya gaya')));
      }
      return true;
    });
  }

  // ---------------- edit, star, pin ----------------

  /// How long after sending a message may still be edited.
  static const editWindow = Duration(minutes: 15);

  /// Changes a text message (or a photo's caption). Only its sender may, and
  /// only within [editWindow] (a little longer for edits arriving late).
  Future<bool> editMessage(String id, String text, {required String by, required String myId, int? now}) {
    return transaction(() async {
      final m = await messageById(id);
      final t = text.trim();
      if (m == null || t.isEmpty) return false;
      final sender = m.fromMe ? myId : (m.senderId ?? m.chatId);
      final age = (now ?? DateTime.now().millisecondsSinceEpoch) - m.ts;
      final slack = by == myId ? Duration.zero : const Duration(minutes: 5);
      if (sender != by || age > (editWindow + slack).inMilliseconds) return false;
      final String body;
      if (m.kind == 'text') {
        body = t;
      } else if (m.kind == 'image' || m.kind == 'video') {
        final ref = MediaRefs.withCaption(m.body, t);
        if (ref == null) return false;
        body = ref;
      } else {
        return false;
      }
      if (body == m.body) return true;
      await (update(messages)..where((x) => x.id.equals(id)))
          .write(MessagesCompanion(body: Value(body), editedAt: Value(DateTime.now().millisecondsSinceEpoch)));
      final edited = m.copyWith(body: body);
      await (update(chats)..where((c) => c.lastMessageId.equals(id))).write(ChatsCompanion(lastText: Value(AppDb.previewOf(edited))));
      return true;
    });
  }

  Future<void> setStarred(Iterable<String> ids, bool on) =>
      (update(messages)..where((m) => m.id.isIn(ids))).write(MessagesCompanion(starred: Value(on)));

  /// Starred messages from all chats, newest first.
  Stream<List<Message>> watchStarred() => (select(messages)
        ..where((m) => m.starred.equals(true) & m.kind.isNotIn(const ['deleted', 'system']))
        ..orderBy([(m) => OrderingTerm.desc(m.ts)]))
      .watch();

  /// Pins [messageId] above the chat until [until] (ms); null unpins. The
  /// message must belong to the chat.
  Future<bool> pinMessage(String chatId, String? messageId, int until) => transaction(() async {
        if (messageId != null) {
          final m = await messageById(messageId);
          if (m == null || m.chatId != chatId || m.kind == 'deleted') return false;
        }
        await (update(chats)..where((c) => c.peerId.equals(chatId))).write(
            ChatsCompanion(pinnedMessage: Value(messageId), pinnedUntil: Value(messageId == null ? 0 : until)));
        return true;
      });

  /// The message pinned in a chat, while its pin lasts.
  Stream<Message?> watchPinned(String chatId) {
    final q = select(chats).join([leftOuterJoin(messages, messages.id.equalsExp(chats.pinnedMessage))])
      ..where(chats.peerId.equals(chatId));
    return q.watchSingleOrNull().map((row) {
      final c = row?.readTable(chats);
      final m = row?.readTableOrNull(messages);
      if (c == null || m == null || m.kind == 'deleted') return null;
      return c.pinnedUntil > DateTime.now().millisecondsSinceEpoch ? m : null;
    });
  }

  // ---------------- control outbox ----------------

  Future<void> queueControl(String id, String to, String kind, String body, String extraJson) =>
      into(controlOutbox).insert(ControlOutboxCompanion.insert(
        id: id,
        toUser: to,
        kind: kind,
        body: body,
        extra: Value(extraJson),
        ts: DateTime.now().millisecondsSinceEpoch,
      ));

  Future<List<ControlOutboxData>> pendingControls() =>
      (select(controlOutbox)..orderBy([(c) => OrderingTerm.asc(c.ts)])).get();

  Future<ControlOutboxData?> control(String id) =>
      (select(controlOutbox)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<void> setControlWire(String id, String wire, String kind) => (update(controlOutbox)
        ..where((c) => c.id.equals(id)))
      .write(ControlOutboxCompanion(wire: Value(wire), wireKind: Value(kind)));

  /// True when [id] was a control message (now acknowledged and removed).
  Future<bool> ackControl(String id) async => await (delete(controlOutbox)..where((c) => c.id.equals(id))).go() > 0;
}
