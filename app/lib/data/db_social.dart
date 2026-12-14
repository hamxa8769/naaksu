import 'package:drift/drift.dart';

import 'db.dart';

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
  Future<void> setGroupReceipt(String messageId, String userId, int status) {
    return transaction(() async {
      await (update(groupReceipts)
            ..where((r) => r.messageId.equals(messageId) & r.userId.equals(userId) & r.status.isSmallerThanValue(status)))
          .write(GroupReceiptsCompanion(status: Value(status)));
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
