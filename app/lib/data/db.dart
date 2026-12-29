import 'package:drift/drift.dart';

import 'media.dart';
import 'rich.dart';
import 'connect_native.dart' if (dart.library.js_interop) 'connect_web.dart';

part 'db.g.dart';

/// Message status, only ever moves forward.
class MsgStatus {
  static const pending = 0; // clock icon: saved locally, waiting for network (the outbox)
  static const sent = 1; // one tick: server has it
  static const delivered = 2; // two ticks: recipient's phone has it
  static const read = 3; // two mint ticks: recipient opened the chat
}

class Contacts extends Table {
  TextColumn get id => text()();
  TextColumn get phone => text()();
  TextColumn get name => text().withDefault(const Constant(''))();
  IntColumn get lastSeen => integer().withDefault(const Constant(0))();
  TextColumn get about => text().withDefault(const Constant(''))();
  TextColumn get photo => text().withDefault(const Constant(''))(); // public profile photo blob id

  @override
  Set<Column> get primaryKey => {id};
}

class Chats extends Table {
  TextColumn get peerId => text()();
  TextColumn get lastText => text().withDefault(const Constant(''))();
  BoolColumn get lastFromMe => boolean().withDefault(const Constant(false))();
  TextColumn get lastMessageId => text().nullable()();
  IntColumn get lastTs => integer().withDefault(const Constant(0))();
  IntColumn get unread => integer().withDefault(const Constant(0))();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  BoolColumn get isGroup => boolean().withDefault(const Constant(false))();
  TextColumn get pinnedMessage => text().nullable()(); // shown above the chat, for everyone in it
  IntColumn get pinnedUntil => integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get mutedUntil => integer().withDefault(const Constant(0))();
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();
  BoolColumn get markedUnread => boolean().withDefault(const Constant(false))();
  IntColumn get timer => integer().withDefault(const Constant(0))(); // disappearing messages, seconds
  TextColumn get wallpaper => text().withDefault(const Constant(''))(); // '' = default, else '#RRGGBB'
  BoolColumn get locked => boolean().withDefault(const Constant(false))();
  TextColumn get liveKey => text().withDefault(const Constant(''))(); // my live-typing key; '' = off
  TextColumn get peerLiveKey => text().withDefault(const Constant(''))(); // theirs; '' = they are off
  // Privacy for this chat only: 0 = as in Settings, 1 = on / show, 2 = off / hide.
  IntColumn get readReceipts => integer().withDefault(const Constant(0))(); // blue ticks
  IntColumn get deliveryReceipts => integer().withDefault(const Constant(0))(); // double ticks
  IntColumn get lastSeenRule => integer().withDefault(const Constant(0))(); // my last seen and online
  // "Delete for everyone" turned off in this chat, by me or by them. Either
  // one is enough: then nobody can take back what was said here.
  BoolColumn get keepMine => boolean().withDefault(const Constant(false))();
  BoolColumn get keepTheirs => boolean().withDefault(const Constant(false))();
  // Advanced chat privacy, for everyone in the chat: no export, no saving of
  // media, and the AI agent stays out.
  BoolColumn get guarded => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {peerId};
}

class Messages extends Table {
  TextColumn get id => text()(); // client-generated UUID, same on both phones
  TextColumn get chatId => text()(); // the other user's id
  BoolColumn get fromMe => boolean()();
  TextColumn get body => text()();
  TextColumn get kind => text().withDefault(const Constant('text'))();
  IntColumn get ts => integer()(); // sort key (ms since epoch)
  IntColumn get serverTs => integer().nullable()();
  IntColumn get status => integer().withDefault(const Constant(0))();
  // Incoming only: read locally, and whether the read receipt reached the server.
  BoolColumn get readByMe => boolean().withDefault(const Constant(false))();
  BoolColumn get readReceiptSent => boolean().withDefault(const Constant(false))();
  // Outgoing only, until the server acks: the Signal ciphertext, made once so a
  // resend after a dropped connection sends the same bytes (re-encrypting
  // would advance the ratchet for nothing).
  TextColumn get wire => text().nullable()();
  TextColumn get wireKind => text().nullable()(); // 'prekey' | 'whisper'
  // Group chats: who sent it (chatId is then the group id).
  TextColumn get senderId => text().nullable()();
  // Id of the message this one replies to.
  TextColumn get replyTo => text().nullable()();

  // Phase 2 of the WhatsApp plan.
  IntColumn get editedAt => integer().withDefault(const Constant(0))(); // 0 = never edited
  BoolColumn get starred => boolean().withDefault(const Constant(false))(); // only on this phone
  BoolColumn get forwarded => boolean().withDefault(const Constant(false))();
  IntColumn get expiresAt => integer().withDefault(const Constant(0))(); // disappearing messages; 0 = kept
  TextColumn get preview => text().withDefault(const Constant(''))(); // link preview json, made by the sender
  IntColumn get deliveredAt => integer().nullable()(); // my message reached them (ms)
  IntColumn get readAt => integer().nullable()(); // they read it (ms)

  @override
  Set<Column> get primaryKey => {id};
}

// ---- Signal protocol state (private keys never leave this database) ----

/// Groups live only on members' phones: the server never learns a group
/// exists. Every group message is encrypted separately to each member.
class Groups extends Table {
  TextColumn get id => text()(); // random, starts with "g_"
  TextColumn get name => text()();
  TextColumn get createdBy => text()();
  IntColumn get createdAt => integer()();
  TextColumn get admins => text().withDefault(const Constant(''))(); // comma ids; '' = only the creator
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get photo => text().withDefault(const Constant(''))(); // encrypted MediaRef json, or ''
  TextColumn get perms => text().withDefault(const Constant(''))(); // json {edit, send, add}: "all" | "admins"
  TextColumn get invite => text().withDefault(const Constant(''))(); // invite link secret, or '' (no link)

  @override
  Set<Column> get primaryKey => {id};
}

class GroupMembers extends Table {
  TextColumn get groupId => text()();
  TextColumn get userId => text()();

  @override
  Set<Column> get primaryKey => {groupId, userId};
}

/// A member's own label in one group ("Coach", "Sara ki ammi").
class MemberTags extends Table {
  TextColumn get groupId => text()();
  TextColumn get userId => text()();
  TextColumn get tag => text()();

  @override
  Set<Column> get primaryKey => {groupId, userId};
}

/// Per-member delivery state of my group messages; the bubble shows the
/// lowest (two ticks only when everyone has it).
class GroupReceipts extends Table {
  TextColumn get messageId => text()();
  TextColumn get userId => text()();
  IntColumn get status => integer()();
  IntColumn get deliveredAt => integer().nullable()();
  IntColumn get readAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {messageId, userId};
}

/// 24-hour status updates (mine and contacts').
@DataClassName('StatusUpdate')
class Statuses extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get kind => text()(); // text | image
  TextColumn get body => text()(); // text, or media ref JSON
  IntColumn get color => integer().withDefault(const Constant(0xFFE63946))();
  IntColumn get ts => integer()();
  BoolColumn get viewed => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Who saw my status updates.
class StatusViews extends Table {
  TextColumn get statusId => text()();
  TextColumn get userId => text()();
  IntColumn get ts => integer()();

  @override
  Set<Column> get primaryKey => {statusId, userId};
}

class CallLog extends Table {
  TextColumn get id => text()();
  TextColumn get peerId => text()();
  BoolColumn get video => boolean()();
  BoolColumn get outgoing => boolean()();
  IntColumn get ts => integer()();
  IntColumn get seconds => integer().withDefault(const Constant(0))();
  TextColumn get result => text()(); // answered | missed | declined | failed

  @override
  Set<Column> get primaryKey => {id};
}

/// Encrypted control messages waiting to go out (group changes, status posts,
/// reactions, deletes). Kept until the server acks, so nothing is lost offline.
class ControlOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get toUser => text()();
  TextColumn get kind => text()();
  TextColumn get body => text()();
  TextColumn get extra => text().withDefault(const Constant('{}'))(); // JSON
  IntColumn get ts => integer()();
  TextColumn get wire => text().nullable()();
  TextColumn get wireKind => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Votes in polls: one row per voter, the chosen option numbers.
class PollVotes extends Table {
  TextColumn get messageId => text()();
  TextColumn get userId => text()();
  TextColumn get options => text()(); // comma-separated option numbers; '' = took the vote back
  IntColumn get ts => integer()();

  @override
  Set<Column> get primaryKey => {messageId, userId};
}

/// Messages to send later (kept on this phone until then).
class Scheduled extends Table {
  TextColumn get id => text()();
  TextColumn get chatId => text()();
  TextColumn get body => text()();
  IntColumn get sendAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Things the agent was asked to do later: a reminder, or a task it works on.
class AgentJobs extends Table {
  TextColumn get id => text()();
  TextColumn get what => text()();
  IntColumn get at => integer()(); // next time (ms)
  TextColumn get repeat => text().withDefault(const Constant('none'))(); // none | daily | weekly
  BoolColumn get reminder => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

class Reactions extends Table {
  TextColumn get messageId => text()();
  TextColumn get userId => text()();
  TextColumn get emoji => text()();

  @override
  Set<Column> get primaryKey => {messageId, userId};
}

/// Decrypted attachments kept on this device (voice notes, photos), keyed by
/// blob id once uploaded, or by a local id while still in the outbox.
class MediaCache extends Table {
  TextColumn get key => text()();
  TextColumn get mime => text()();
  BlobColumn get bytes => blob()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Small values: identity key pair, registration id, prekey counters.
class SignalKv extends Table {
  TextColumn get key => text()();
  BlobColumn get value => blob()();

  @override
  Set<Column> get primaryKey => {key};
}

class SignalPreKeys extends Table {
  IntColumn get id => integer()();
  BlobColumn get record => blob()();

  @override
  Set<Column> get primaryKey => {id};
}

class SignalSignedPreKeys extends Table {
  IntColumn get id => integer()();
  BlobColumn get record => blob()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One Double Ratchet session per remote address ("userId.deviceId").
class SignalSessions extends Table {
  TextColumn get address => text()();
  BlobColumn get record => blob()();

  @override
  Set<Column> get primaryKey => {address};
}

/// Identity keys of other people, remembered on first contact.
class SignalIdentities extends Table {
  TextColumn get address => text()();
  BlobColumn get identityKey => blob()();

  @override
  Set<Column> get primaryKey => {address};
}

class ChatRow {
  final Chat chat;
  final Contact? contact;
  final Group? group;
  final int? lastStatus;
  ChatRow(this.chat, this.contact, this.lastStatus, [this.group]);

  String get title {
    if (group != null) return group!.name;
    final n = contact?.name ?? '';
    return n.isNotEmpty ? n : (contact?.phone ?? 'Unknown');
  }
}

@DriftDatabase(tables: [Contacts, Chats, Messages, SignalKv, SignalPreKeys, SignalSignedPreKeys, SignalSessions, SignalIdentities, MediaCache, Groups, GroupMembers, GroupReceipts, Statuses, CallLog, Reactions, ControlOutbox, PollVotes, Scheduled, StatusViews, AgentJobs, MemberTags])
class AppDb extends _$AppDb {
  AppDb(String name) : super(openConnection(name));
  AppDb.forTesting(super.e);

  @override
  int get schemaVersion => 11;

  /// The newest [n] messages of a chat, oldest first.
  Future<List<Message>> lastMessages(String chatId, int n) async {
    final rows = await (select(messages)
          ..where((m) => m.chatId.equals(chatId))
          ..orderBy([(m) => OrderingTerm.desc(m.ts)])
          ..limit(n))
        .get();
    return rows.reversed.toList();
  }

  /// Removes every chat, message, contact and key from this device
  /// (after the account is deleted).
  Future<void> wipe() => transaction(() async {
        for (final t in allTables) {
          await delete(t).go();
        }
      });

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement('CREATE INDEX IF NOT EXISTS idx_msg_chat_ts ON messages(chat_id, ts)');
          await customStatement('CREATE INDEX IF NOT EXISTS idx_msg_outbox ON messages(from_me, status)');
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // Phase 2: end-to-end encryption.
            await m.addColumn(messages, messages.wire);
            await m.addColumn(messages, messages.wireKind);
            for (final TableInfo t in [signalKv, signalPreKeys, signalSignedPreKeys, signalSessions, signalIdentities]) {
              await m.createTable(t);
            }
          }
          if (from < 3) {
            // Phases 3-5: media, groups, status, calls, replies, reactions.
            await m.addColumn(messages, messages.senderId);
            await m.addColumn(messages, messages.replyTo);
            await m.addColumn(chats, chats.isGroup);
            await m.addColumn(contacts, contacts.about);
            await m.addColumn(contacts, contacts.photo);
            for (final TableInfo t in [mediaCache, groups, groupMembers, groupReceipts, statuses, callLog, reactions, controlOutbox]) {
              await m.createTable(t);
            }
          }
          if (from < 4) {
            // Editing, starring, forwarding and pinning messages.
            await m.addColumn(messages, messages.editedAt);
            await m.addColumn(messages, messages.starred);
            await m.addColumn(messages, messages.forwarded);
            await m.addColumn(chats, chats.pinnedMessage);
            await m.addColumn(chats, chats.pinnedUntil);
          }
          if (from < 11) {
            await m.addColumn(chats, chats.guarded);
            await m.createTable(memberTags);
          }
          if (from < 10) {
            await m.addColumn(chats, chats.keepMine);
            await m.addColumn(chats, chats.keepTheirs);
            await m.createTable(agentJobs);
          }
          if (from < 9) {
            // Per-chat ticks and last seen; when each message was delivered and read.
            for (final GeneratedColumn c in [chats.readReceipts, chats.deliveryReceipts, chats.lastSeenRule]) {
              await m.addColumn(chats, c);
            }
            await m.addColumn(messages, messages.deliveredAt);
            await m.addColumn(messages, messages.readAt);
            await m.addColumn(groupReceipts, groupReceipts.deliveredAt);
            await m.addColumn(groupReceipts, groupReceipts.readAt);
          }
          if (from < 8) {
            await m.createTable(statusViews); // who saw my status
          }
          if (from < 7) {
            // Link previews, polls, scheduled messages.
            await m.addColumn(messages, messages.preview);
            await m.createTable(pollVotes);
            await m.createTable(scheduled);
          }
          if (from < 6) {
            // Groups: admins, description, photo, permissions, invite links.
            for (final GeneratedColumn c in [groups.admins, groups.description, groups.photo, groups.perms, groups.invite]) {
              await m.addColumn(groups, c);
            }
          }
          if (from < 5) {
            // Chat list and per-chat settings.
            await m.addColumn(messages, messages.expiresAt);
            for (final GeneratedColumn c in [chats.archived, chats.mutedUntil, chats.favorite, chats.markedUnread, chats.timer, chats.wallpaper, chats.locked, chats.liveKey, chats.peerLiveKey]) {
              await m.addColumn(chats, c);
            }
          }
        },
      );

  // ---- reads ----

  Stream<List<ChatRow>> watchChats() {
    final lastMsg = alias(messages, 'last_msg');
    final q = select(chats).join([
      leftOuterJoin(contacts, contacts.id.equalsExp(chats.peerId)),
      leftOuterJoin(lastMsg, lastMsg.id.equalsExp(chats.lastMessageId)),
      leftOuterJoin(groups, groups.id.equalsExp(chats.peerId)),
    ])
      ..orderBy([OrderingTerm.desc(chats.pinned), OrderingTerm.desc(chats.lastTs)]);
    return q.watch().map((rows) => [
          for (final r in rows)
            ChatRow(r.readTable(chats), r.readTableOrNull(contacts), r.readTableOrNull(lastMsg)?.status,
                r.readTableOrNull(groups)),
        ]);
  }

  Stream<List<Message>> watchMessages(String chatId, int limit) {
    return (select(messages)
          ..where((m) => m.chatId.equals(chatId))
          ..orderBy([(m) => OrderingTerm.desc(m.ts)])
          ..limit(limit))
        .watch();
  }

  Stream<Contact?> watchContact(String id) =>
      (select(contacts)..where((c) => c.id.equals(id))).watchSingleOrNull();

  Future<Contact?> contact(String id) => (select(contacts)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<List<Contact>> allContacts() => select(contacts).get();

  Future<List<Message>> outbox() => (select(messages)
        ..where((m) => m.fromMe.equals(true) & m.status.equals(MsgStatus.pending))
        ..orderBy([(m) => OrderingTerm.asc(m.ts)]))
      .get();

  Future<List<Message>> unsentReadReceipts() => (select(messages)
        ..where((m) => m.fromMe.equals(false) & m.readByMe.equals(true) & m.readReceiptSent.equals(false)))
      .get();

  // ---- writes ----

  Future<void> upsertContact(String id, String phone, String name, {int? lastSeen, String? about, String? photo}) {
    return into(contacts).insertOnConflictUpdate(ContactsCompanion.insert(
      id: id,
      phone: phone,
      name: Value(name),
      lastSeen: lastSeen == null ? const Value.absent() : Value(lastSeen),
      about: about == null ? const Value.absent() : Value(about),
      photo: photo == null ? const Value.absent() : Value(photo),
    ));
  }

  Future<void> setLastSeen(String id, int ts) =>
      (update(contacts)..where((c) => c.id.equals(id))).write(ContactsCompanion(lastSeen: Value(ts)));

  Future<void> ensureChat(String peerId) => into(chats).insert(
        ChatsCompanion.insert(peerId: peerId),
        mode: InsertMode.insertOrIgnore,
      );

  Future<void> _touchChat(Message m, {required bool countUnread}) async {
    await ensureChat(m.chatId);
    final c = await (select(chats)..where((c) => c.peerId.equals(m.chatId))).getSingle();
    if (m.ts < c.lastTs) {
      if (countUnread) {
        await (update(chats)..where((x) => x.peerId.equals(m.chatId)))
            .write(ChatsCompanion(unread: Value(c.unread + 1)));
      }
      return;
    }
    await (update(chats)..where((x) => x.peerId.equals(m.chatId))).write(ChatsCompanion(
      lastText: Value(previewOf(m)),
      lastFromMe: Value(m.fromMe && m.kind != 'call'), // a call has no ticks
      lastMessageId: Value(m.id),
      lastTs: Value(m.ts),
      unread: Value(countUnread ? c.unread + 1 : c.unread),
    ));
  }

  static String previewOf(Message m) => switch (m.kind) {
        'voice' => '🎤 Voice message',
        'undecryptable' => '⏳ Message ka intezar hai',
        'image' => '📷 Photo',
        'video' => '🎥 Video',
        'file' => '📄 ${MediaRef.tryParse(m.body)?.name ?? 'File'}',
        'deleted' => '🚫 Ye message delete kar diya gaya',
        'call' => '${CallNote.tryParse(m.body)?.video ?? false ? '🎥' : '📞'} ${CallNote.tryParse(m.body)?.title(m.fromMe) ?? 'Call'}',
        'location' => '📍 ${Place.tryParse(m.body)?.name.isNotEmpty ?? false ? Place.tryParse(m.body)!.name : 'Location'}',
        'contact' => '👤 ${SharedContact.tryParse(m.body)?.name ?? 'Contact'}',
        'poll' => '📊 ${Poll.tryParse(m.body)?.question ?? 'Poll'}',
        'event' => '📅 ${ChatEvent.tryParse(m.body)?.name ?? 'Event'}',
        'once' => switch (MediaRef.tryParse(m.body)?.mime.split('/').first) {
            'video' => '① Video',
            'audio' => '① Voice message',
            _ => '① Photo',
          },
        'sticker' when Sticker.tryParse(m.body)?.text != null => '💬 ${Sticker.tryParse(m.body)!.text}',
        'sticker' => '${Sticker.tryParse(m.body)?.emoji ?? '🖼️'} Sticker',
        _ => m.body,
      };

  /// Saves a new outgoing message into the outbox.
  /// For a group, [groupMembers] (everyone but me) each get a pending receipt.
  Future<Message> addOutgoing({
    required String id,
    required String chatId,
    required String body,
    String kind = 'text',
    String? replyTo,
    bool forwarded = false,
    String preview = '',
    List<String> groupMembers = const [],
  }) {
    return transaction(() async {
      // Disappearing messages: the chat's timer applies to what is sent now.
      final timer = (await (select(chats)..where((c) => c.peerId.equals(chatId))).getSingleOrNull())?.timer ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      final m = Message(
        id: id,
        chatId: chatId,
        fromMe: true,
        body: body,
        kind: kind,
        replyTo: replyTo,
        forwarded: forwarded,
        ts: now,
        expiresAt: timer > 0 ? now + timer * 1000 : 0,
        preview: preview,
        serverTs: null,
        status: MsgStatus.pending,
        readByMe: true,
        readReceiptSent: true,
        editedAt: 0,
        starred: false,
      );
      await into(messages).insert(m);
      for (final u in groupMembers) {
        await into(groupReceipts).insert(
            GroupReceiptsCompanion.insert(messageId: id, userId: u, status: MsgStatus.pending));
      }
      await _touchChat(m, countUnread: false);
      return m;
    });
  }

  /// Stores an incoming message once. Returns false for a duplicate
  /// (the server may redeliver if our delivered-receipt was lost).
  Future<bool> addIncoming(Message m, {required bool chatOpen}) {
    return transaction(() async {
      final exists = await (select(messages)..where((x) => x.id.equals(m.id))).getSingleOrNull();
      if (exists != null) return false;
      await into(messages).insert(m.copyWith(readByMe: chatOpen));
      await _touchChat(m, countUnread: !chatOpen);
      return true;
    });
  }

  /// A message that could not be opened has now arrived again: put the real
  /// one in the placeholder's place, keeping its position in the chat.
  Future<void> fillPlaceholder(Message m) => transaction(() async {
        await (update(messages)..where((x) => x.id.equals(m.id) & x.kind.equals('undecryptable')))
            .write(MessagesCompanion(body: Value(m.body), kind: Value(m.kind), replyTo: Value(m.replyTo)));
        await (update(chats)..where((c) => c.lastMessageId.equals(m.id)))
            .write(ChatsCompanion(lastText: Value(previewOf(m))));
      });

  /// The sender has nothing to send again (it was not a chat message).
  Future<void> dropPlaceholder(String id, String from) => transaction(() async {
        final m = await messageById(id);
        if (m == null || m.kind != 'undecryptable' || m.chatId != from) return;
        await (delete(messages)..where((x) => x.id.equals(id))).go();
        final chat = await (select(chats)..where((c) => c.peerId.equals(from))).getSingleOrNull();
        if (chat == null) return;
        final last = chat.lastMessageId == id
            ? await (select(messages)
                  ..where((x) => x.chatId.equals(from) & x.kind.equals('system').not())
                  ..orderBy([(x) => OrderingTerm.desc(x.ts)])
                  ..limit(1))
                .getSingleOrNull()
            : null;
        await (update(chats)..where((c) => c.peerId.equals(from))).write(ChatsCompanion(
          unread: Value(m.readByMe || chat.unread == 0 ? chat.unread : chat.unread - 1),
          lastText: chat.lastMessageId == id ? Value(last == null ? '' : previewOf(last)) : const Value.absent(),
          lastFromMe: chat.lastMessageId == id ? Value(last?.fromMe ?? false) : const Value.absent(),
          lastMessageId: chat.lastMessageId == id ? Value(last?.id) : const Value.absent(),
          lastTs: chat.lastMessageId == id ? Value(last?.ts ?? chat.lastTs) : const Value.absent(),
        ));
      });

  /// Puts one of my messages back in the outbox, to be encrypted afresh.
  /// For a group, only [member]'s copy goes again.
  Future<void> resendLater(String id, {String? member}) => transaction(() async {
        if (member != null) {
          await (update(groupReceipts)..where((r) => r.messageId.equals(id) & r.userId.equals(member)))
              .write(const GroupReceiptsCompanion(status: Value(MsgStatus.pending)));
        }
        await (update(messages)..where((m) => m.id.equals(id) & m.fromMe.equals(true))).write(
            const MessagesCompanion(status: Value(MsgStatus.pending), wire: Value(null), wireKind: Value(null)));
      });

  Future<void> markSent(String id, int serverTs) =>
      (update(messages)..where((m) => m.id.equals(id) & m.status.isSmallerThanValue(MsgStatus.sent)))
          .write(MessagesCompanion(
            status: const Value(MsgStatus.sent),
            serverTs: Value(serverTs),
            // The server has the ciphertext now; no reason to keep it.
            wire: const Value(null),
            wireKind: const Value(null),
          ));

  /// Remembers the ciphertext made for an outbox message.
  Future<void> setWire(String id, String wire, String kind) => (update(messages)..where((m) => m.id.equals(id)))
      .write(MessagesCompanion(wire: Value(wire), wireKind: Value(kind)));

  Future<Message?> messageById(String id) => (select(messages)..where((m) => m.id.equals(id))).getSingleOrNull();

  Future<void> updateBody(String id, String body) =>
      (update(messages)..where((m) => m.id.equals(id))).write(MessagesCompanion(body: Value(body)));

  Future<void> cacheMedia(String key, String mime, Uint8List bytes) =>
      into(mediaCache).insertOnConflictUpdate(MediaCacheCompanion.insert(key: key, mime: mime, bytes: bytes));

  Future<MediaCacheData?> cachedMedia(String key) =>
      (select(mediaCache)..where((t) => t.key.equals(key))).getSingleOrNull();

  Future<bool> hasMessage(String id) async =>
      await (select(messages)..where((m) => m.id.equals(id))).getSingleOrNull() != null;

  /// A centred notice in the chat (e.g. "security code changed"). It does not
  /// change the chat preview or the unread count.
  /// [ts] places it in time; events from others use the server's time, so a
  /// notice read late still sits before the messages that followed it.
  Future<void> addSystem(String chatId, String text, {String? id, int? ts}) async {
    await ensureChat(chatId);
    final now = ts ?? DateTime.now().millisecondsSinceEpoch;
    await into(messages).insert(
      MessagesCompanion.insert(
        id: id ?? 'sys-$chatId-$now',
        chatId: chatId,
        fromMe: false,
        body: text,
        kind: const Value('system'),
        ts: now,
        status: const Value(MsgStatus.read),
        readByMe: const Value(true),
        readReceiptSent: const Value(true),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  /// A call that is over, in the history and as a line in the chat. It lives
  /// only on this phone: each side writes its own.
  Future<void> addCall(CallLogData c) => transaction(() async {
        await into(callLog).insertOnConflictUpdate(c);
        final body = CallNote(video: c.video, result: c.result, seconds: c.seconds).encode();
        final id = 'call-${c.id}';
        if (await messageById(id) != null) return updateBody(id, body);
        await ensureChat(c.peerId);
        await into(messages).insert(MessagesCompanion.insert(
          id: id,
          chatId: c.peerId,
          fromMe: c.outgoing,
          body: body,
          kind: const Value('call'),
          ts: c.ts,
          status: const Value(MsgStatus.read),
          readByMe: const Value(true),
          readReceiptSent: const Value(true),
        ));
        await _touchChat((await messageById(id))!, countUnread: false);
      });

  /// A receipt for my message: [status] is delivered or read, [at] when.
  Future<void> advanceStatus(String id, int status, [int? at]) => transaction(() async {
        await (update(messages)..where((m) => m.id.equals(id) & m.fromMe.equals(true) & m.status.isSmallerThanValue(status)))
            .write(MessagesCompanion(status: Value(status)));
        if (at == null || status < MsgStatus.delivered) return;
        // Read implies delivered: fill that in too if its receipt never came.
        await (update(messages)..where((m) => m.id.equals(id) & m.fromMe.equals(true) & m.deliveredAt.isNull()))
            .write(MessagesCompanion(deliveredAt: Value(at)));
        if (status == MsgStatus.read) {
          await (update(messages)..where((m) => m.id.equals(id) & m.fromMe.equals(true) & m.readAt.isNull()))
              .write(MessagesCompanion(readAt: Value(at)));
        }
      });

  /// Marks every incoming message in the chat as read and clears the badge.
  /// Returns the messages whose read receipt still has to be sent.
  Future<List<Message>> markChatRead(String chatId) {
    return transaction(() async {
      await (update(chats)..where((c) => c.peerId.equals(chatId))).write(const ChatsCompanion(unread: Value(0), markedUnread: Value(false)));
      await (update(messages)..where((m) => m.chatId.equals(chatId) & m.fromMe.equals(false) & m.readByMe.equals(false)))
          .write(const MessagesCompanion(readByMe: Value(true)));
      final rows = await (select(messages)
            ..where((m) =>
                m.chatId.equals(chatId) &
                m.fromMe.equals(false) &
                m.readReceiptSent.equals(false) &
                m.kind.equals('system').not()))
          .get();
      return rows;
    });
  }

  Future<void> markReadReceiptsSent(List<String> ids) =>
      (update(messages)..where((m) => m.id.isIn(ids))).write(const MessagesCompanion(readReceiptSent: Value(true)));

  Future<void> deleteMessage(String id) => (delete(messages)..where((m) => m.id.equals(id))).go();

  Future<void> togglePin(String peerId, bool pinned) =>
      (update(chats)..where((c) => c.peerId.equals(peerId))).write(ChatsCompanion(pinned: Value(pinned)));
}
