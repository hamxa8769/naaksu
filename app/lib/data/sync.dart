import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config.dart';
import 'api.dart';
import 'db.dart';
import 'db_chats.dart';
import 'db_social.dart';
import 'e2e.dart';
import 'media.dart';
import 'notify.dart';
import 'group_rules.dart';
import 'prefs.dart';
import 'rich.dart';
import '../l10n.dart';

enum ConnState { offline, connecting, online }

class Presence {
  final bool online;
  final int lastSeen;
  const Presence(this.online, this.lastSeen);
}

/// A WebRTC signalling message from another user (offer, answer, ICE...).
class CallSignal {
  final String from;
  final Map<String, dynamic> data;
  final int serverTs;
  CallSignal(this.from, this.data, this.serverTs);
}

/// Kinds that are shown as chat messages. Everything else is control traffic.
const _chatKinds = {'text', 'voice', 'image', 'video', 'file', 'location', 'contact', 'poll', 'sticker', 'event', 'once'};

/// Opens the WebSocket, keeps it alive with backoff, and keeps the local
/// database and the server in step. The app always writes to the local
/// database first; this class drains the outbox whenever a connection exists,
/// so sending works the same offline and online.
///
/// Everything that leaves the phone is end-to-end encrypted with [e2e]:
/// messages, group changes, status posts, reactions and call set-up. Groups
/// exist only on members' phones; a group message is encrypted once per
/// member ("client-side fan-out"), so the server never learns about groups.
class SyncEngine {
  final AppDb db;
  final Api api;
  final E2E e2e;
  final MediaStore media;
  final String myId;
  final String token;
  final WebSocketChannel Function(Uri) _connect;

  SyncEngine({
    required this.db,
    required this.api,
    required this.e2e,
    required this.myId,
    required this.token,
    MediaStore? media,
    WebSocketChannel Function(Uri)? connect,
    this.quiet = false,
  })  : media = media ?? MediaStore(db, api),
        _connect = connect ?? WebSocketChannel.connect {
    e2e.onIdentityChanged = (userId) {
      db.addSystem(
        userId,
          'Security code badal gaya. Shayad naya phone ya app dobara install hui. '
          'Tasdeeq ke liye naam par tap karein.',
      );
      _reintroduce(userId);
    };
  }

  final state = ValueNotifier(ConnState.offline);
  final presence = ValueNotifier<Map<String, Presence>>({});
  final typing = ValueNotifier<Map<String, String>>({}); // userId -> typing | recording

  /// Woken up in the background to fetch messages: not shown as online.
  final bool quiet;

  /// Counts the times the server said "everything waiting has been sent".
  final synced = ValueNotifier<int>(0);

  /// New messages from others, in chats that are not open right now (for
  /// notifications). Called once per batch with their chat ids.
  void Function(Set<String> chatIds)? onIncoming;

  /// Messages arrived in the chat the user is looking at.
  void Function(String chatId)? onSeen;

  /// I sent a message.
  VoidCallback? onSent;

  /// Live typing: what each contact is writing right now (both turned it on).
  final live = ValueNotifier<Map<String, String>>({});
  final _liveTimers = <String, Timer>{};
  Timer? _sweep;
  final _calls = StreamController<CallSignal>.broadcast();
  Stream<CallSignal> get callSignals => _calls.stream;

  /// True once the server refuses our login: the account was opened on another
  /// phone, or deleted.
  final revoked = ValueNotifier(false);

  /// The chat currently on screen: incoming messages there are read at once.
  String? activeChat;

  /// Whether the user can see the app. With the phone locked, another app in
  /// front or the window in the background, an open chat is not being read:
  /// its new messages stay unread and are notified like any other.
  bool _looking = true;
  void setLooking(bool on) {
    if (_looking == on) return;
    _looking = on;
    final chat = activeChat;
    if (!on || chat == null) return;
    unawaited(Notify.cancelChat(chat));
    unawaited(_sendReadReceipts(chat));
  }

  String? get _seen => _looking ? activeChat : null;

  WebSocketChannel? _ch;
  StreamSubscription? _sub;
  Timer? _retry;
  int _attempt = 0;
  bool _stopped = false;
  final _typingTimers = <String, Timer>{};
  final _uuid = const Uuid();
  final _rand = Random();

  bool get isOnline => state.value == ConnState.online;

  void start() {
    _stopped = false;
    _open();
    db.purgeOldStatuses();
    // Disappearing messages go when their time is up, even while the app runs.
    db.expireMessages();
    _sweep?.cancel();
    _sweep = Timer.periodic(const Duration(seconds: 30), (_) {
      db.expireMessages();
      if (!quiet) sendDue();
    });
  }

  /// The app is not on screen. The connection stays, for messages and calls,
  /// but others see "last seen", not "online".
  bool _away = false;
  void setAway(bool away) {
    if (_away == away) return;
    _away = away;
    if (!quiet) _write({'type': 'active', 'online': !away});
  }

  /// Make sure we are connected (app resumed, a push arrived): reconnect right
  /// away, or check that the connection is not a dead one.
  void kick() {
    if (_stopped) return;
    if (state.value == ConnState.online) return _probe();
    if (state.value != ConnState.offline) return;
    _retry?.cancel();
    _attempt = 0;
    _open();
  }

  /// Android can freeze the app for minutes; the connection then dies without
  /// us being told. If the server does not answer a ping, start over.
  void _probe() {
    final ch = _ch;
    final asked = DateTime.now();
    _write({'type': 'ping'});
    Timer(const Duration(seconds: 4), () {
      if (_stopped || !identical(ch, _ch) || _lastFrame.isAfter(asked)) return;
      ch?.sink.close();
      _onClosed();
      _retry?.cancel();
      _attempt = 0;
      _open();
    });
  }

  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);
  int _skew = 0; // server clock minus this phone's clock

  /// The time by the server's clock: phones are often minutes off.
  int serverNow() => _now() + _skew;

  Future<void> stop() async {
    _stopped = true;
    _sweep?.cancel();
    _retry?.cancel();
    _outboxRetry?.cancel();
    await _sub?.cancel();
    await _ch?.sink.close();
    _ch = null;
    state.value = ConnState.offline;
  }

  Future<void> _open() async {
    if (_stopped) return;
    state.value = ConnState.connecting;
    // Keys first: the moment we show as online, others may start an
    // encrypted chat with us, and they need our key bundle for that.
    try {
      await e2e.ensureKeys();
    } on ApiException catch (e) {
      if (e.status == 401) {
        _stopped = true;
        state.value = ConnState.offline;
        revoked.value = true;
        return;
      }
      debugPrint('sync: key upload failed: $e');
    } catch (e) {
      debugPrint('sync: key upload failed: $e');
    }
    if (_stopped) return;
    try {
      final ch = _connect(Config.ws(token, quiet: quiet || _away));
      await ch.ready.timeout(const Duration(seconds: 10));
      _ch = ch;
      _sub = ch.stream.listen(_onData, onDone: _onClosed, onError: (_) => _onClosed(), cancelOnError: true);
    } catch (_) {
      _onClosed();
    }
  }

  void _onClosed() {
    _sub?.cancel();
    _sub = null;
    _ch = null;
    if (presence.value.isNotEmpty) presence.value = {};
    if (typing.value.isNotEmpty) typing.value = {};
    state.value = ConnState.offline;
    if (_stopped) return;
    // Exponential backoff with jitter: 1s, 2s, 4s ... capped at 30s.
    final base = min(30, 1 << min(_attempt, 5));
    _attempt++;
    _retry?.cancel();
    _retry = Timer(Duration(milliseconds: base * 1000 + _rand.nextInt(800)), _open);
  }

  void _write(Map<String, dynamic> frame) {
    final ch = _ch;
    if (ch == null) return;
    try {
      ch.sink.add(jsonEncode(frame));
    } catch (_) {}
  }

  // =====================================================================
  // outgoing
  // =====================================================================

  bool isGroup(String chatId) => SocialDb.isGroupId(chatId);

  Future<List<String>> _othersIn(String groupId) async =>
      [for (final u in await db.groupMemberIds(groupId)) if (u != myId) u];

  /// Text message to a person or a group.
  Future<void> sendText(String chatId, String text, {String? replyTo, bool withPreview = true}) async {
    final body = text.trim();
    if (body.isEmpty) return;
    // A link: the preview is made here, before it goes (3 seconds at most).
    final preview = withPreview && LinkPreview.urlRe.hasMatch(body) ? await LinkPreview.fetch(body) : null;
    await _addAndSend(chatId, 'text', body, replyTo: replyTo, preview: preview?.encode() ?? '');
  }

  Future<void> sendLocation(String chatId, Place place) => _addAndSend(chatId, 'location', place.encode());
  Future<void> sendContact(String chatId, SharedContact c) => _addAndSend(chatId, 'contact', c.encode());
  Future<void> sendPoll(String chatId, Poll poll) => _addAndSend(chatId, 'poll', poll.encode());
  Future<void> sendSticker(String chatId, Sticker s) => _addAndSend(chatId, 'sticker', s.encode());

  Future<void> sendEvent(String chatId, ChatEvent e) => _addAndSend(chatId, 'event', e.encode());

  /// My vote in a poll (option numbers; empty takes it back). Everyone in
  /// the chat is told, encrypted.
  Future<void> vote(String chatId, String pollId, List<int> options) async {
    await db.saveVote(pollId, myId, options, DateTime.now().millisecondsSinceEpoch);
    await _controlToChat(chatId, 'vote', {'m': pollId, 'o': options});
  }

  // ---------------- scheduled messages ----------------

  Future<void> schedule(String chatId, String text, DateTime at) => db.addScheduled(_uuid.v4(), chatId, text.trim(), at.millisecondsSinceEpoch);

  /// Sends what is due. Runs every 30 seconds while the app is open.
  Future<void> sendDue() async {
    for (final s in await db.dueScheduled(DateTime.now().millisecondsSinceEpoch)) {
      await db.removeScheduled(s.id);
      await sendText(s.chatId, s.body);
    }
  }

  /// I have seen a view-once message: it is gone from this phone, and the
  /// sender is told.
  Future<void> onceOpened(Message m) async {
    final ref = MediaRef.tryParse(m.body);
    if (m.kind != 'once' || m.fromMe || ref == null || ref.gone) return;
    await db.updateBody(m.id, ref.seen.encode());
    await _control(m.senderId ?? m.chatId, 'once_open', {'m': m.id});
  }

  /// My label in a group, for everyone in it; '' takes it away.
  static const maxTag = 30;
  Future<void> setMyTag(String groupId, String tag) async {
    final t = tag.trim();
    final clipped = t.length > maxTag ? t.substring(0, maxTag) : t;
    await db.setTag(groupId, myId, clipped);
    await _controlToChat(groupId, 'tag', {'t': clipped});
  }

  /// New members have not seen my tag yet.
  Future<void> _tellTag(String groupId, Iterable<String> to) async {
    final tag = await db.tagOf(groupId, myId);
    if (tag.isEmpty) return;
    for (final u in to) {
      if (u != myId) await _control(u, 'tag', {'t': tag}, {'g': groupId});
    }
  }

  static String guardNotice(String who, bool on) => on ? '$who ne advanced chat privacy on ki' : '$who ne advanced chat privacy band ki';

  /// Advanced chat privacy, on or off for everyone in the chat.
  Future<void> setGuarded(String chatId, bool on) async {
    if (isGroup(chatId) && !((await db.group(chatId))?.canEdit(myId) ?? false)) return;
    await db.ensureChat(chatId);
    await db.setGuarded(chatId, on);
    await db.addSystem(chatId, guardNotice('Aap', on));
    await _controlToChat(chatId, 'guard', {'on': on});
  }

  /// Voice note or photo. The bytes stay on this phone until the upload.
  Future<void> sendMedia(String chatId, String kind, Uint8List bytes, String mime,
      {int durationMs = 0, String caption = '', String name = '', String thumb = '', String wave = '', String? replyTo, bool once = false}) async {
    final local = await media.keepLocal(bytes, mime);
    final ref = MediaRef(
        local: local, mime: mime, size: bytes.length, durationMs: durationMs, caption: caption, name: name, thumb: thumb, wave: wave);
    await _addAndSend(chatId, once ? 'once' : kind, ref.encode(), replyTo: replyTo);
  }

  Future<void> _addAndSend(String chatId, String kind, String body, {String? replyTo, String preview = ''}) async {
    final m = await db.addOutgoing(
      id: _uuid.v4(),
      chatId: chatId,
      kind: kind,
      body: body,
      replyTo: replyTo,
      preview: preview,
      groupMembers: isGroup(chatId) ? await _othersIn(chatId) : const [],
    );
    _queueMessage(m.id);
    if (!isGroup(chatId)) unawaited(Prefs.addKnown(chatId));
    onSent?.call();
  }

  // Sends go one at a time and in order, because encrypting advances the
  // ratchet: two messages must not be encrypted at once.
  Future<void> _sendChain = Future.value();
  void _queue(Future<void> Function() job) {
    _sendChain = _sendChain.then((_) => job()).catchError((Object e) {
      // Stays in the outbox (clock icon) and is retried later.
      debugPrint('sync: send failed: $e');
      _scheduleOutboxRetry();
    });
  }

  /// Photos, videos and files upload on a line of their own: texts and calls
  /// must not wait for a large video to finish.
  Future<void> _uploads = Future.value();
  final _uploading = <String>{};
  void _queueMessage(String id) {
    if (!_uploading.add(id)) return;
    _uploads = _uploads.then((_) async {
      final m = await db.messageById(id);
      if (m != null && m.status == MsgStatus.pending && isOnline) await _ensureUploaded(m);
      _uploading.remove(id);
      _queue(() => _sendMessage(id));
    }).catchError((Object e) {
      _uploading.remove(id);
      debugPrint('sync: upload failed: $e');
      _scheduleOutboxRetry();
    });
  }

  Timer? _outboxRetry;
  void _scheduleOutboxRetry() {
    if (_outboxRetry?.isActive ?? false) return;
    _outboxRetry = Timer(const Duration(seconds: 20), () {
      if (isOnline) _drainOutbox(); // reconnecting drains the outbox anyway
    });
  }

  Future<void> _drainOutbox() async {
    // Control messages first: a new group must exist before its messages.
    for (final c in await db.pendingControls()) {
      _queue(() => _sendControl(c.id));
    }
    for (final m in await db.outbox()) {
      _queueMessage(m.id);
    }
  }

  /// Photos, videos, voice notes, files, and stickers made from a photo.
  static bool _hasFile(Message m) =>
      const {'voice', 'image', 'video', 'file', 'once'}.contains(m.kind) || (m.kind == 'sticker' && Sticker.tryParse(m.body)?.photo != null);

  /// Media must be uploaded before the message can be encrypted.
  Future<Message> _ensureUploaded(Message m) async {
    if (!_hasFile(m)) return m;
    final ref = MediaRef.tryParse(m.body);
    if (ref == null || ref.uploaded || ref.gone) return m;
    final up = await media.upload(ref);
    await db.updateBody(m.id, up.encode());
    if (m.kind == 'once') await media.forget(up); // I cannot open it again either
    return m.copyWith(body: up.encode());
  }

  Future<void> _sendMessage(String id) async {
    if (!isOnline) return;
    var m = await db.messageById(id);
    if (m == null || m.status != MsgStatus.pending) return;
    m = await _ensureUploaded(m);
    final body = _hasFile(m) ? (MediaRef.tryParse(m.body)?.encode(forWire: true) ?? m.body) : m.body;

    if (isGroup(m.chatId)) {
      // One encrypted copy per member still waiting. Copy ids are
      // "<message id>~<member id>" so acks and receipts find their way back.
      final extra = {'g': m.chatId, 'id': m.id, if (m.replyTo != null) 'r': m.replyTo, if (m.forwarded) 'fw': true, ..._exp(m), ..._lp(m)};
      for (final member in await db.pendingCopies(m.id)) {
        final (kind, wire) = await e2e.encrypt(member, Plain(m.kind, body, extra));
        _write({'type': 'send', 'id': '${m.id}~$member', 'to': member, 'body': wire, 'kind': kind, 'ts': m.ts});
      }
      return;
    }

    var wire = m.wire, kind = m.wireKind;
    if (wire == null || kind == null) {
      // Encrypt once and keep the result, so a resend after a dropped
      // connection sends the same ciphertext.
      final extra = {if (m.replyTo != null) 'r': m.replyTo, if (m.forwarded) 'fw': true, ..._exp(m), ..._lp(m)};
      (kind, wire) = await e2e.encrypt(m.chatId, Plain(m.kind, body, extra));
      await db.setWire(m.id, wire, kind);
    }
    _write({'type': 'send', 'id': m.id, 'to': m.chatId, 'body': wire, 'kind': kind, 'ts': m.ts});
  }

  static Map<String, Object> _lp(Message m) {
    final p = LinkPreview.tryParse(m.preview);
    return p == null ? const {} : {'lp': p.toWire()};
  }

  /// Disappearing messages: how long the other phone keeps it, in seconds.
  static Map<String, Object> _exp(Message m) => m.expiresAt > 0 ? {'exp': ((m.expiresAt - m.ts) / 1000).round()} : const {};

  /// Queues an encrypted control message to [to] (kept until acked).
  Future<void> _control(String to, String kind, Object body, [Map<String, dynamic> extra = const {}]) async {
    if (to == myId) return;
    final id = _uuid.v4();
    await db.queueControl(id, to, kind, body is String ? body : jsonEncode(body), jsonEncode(extra));
    _queue(() => _sendControl(id));
  }

  Future<void> _sendControl(String id) async {
    if (!isOnline) return;
    final c = await db.control(id);
    if (c == null) return;
    var wire = c.wire, kind = c.wireKind;
    if (wire == null || kind == null) {
      final extra = (jsonDecode(c.extra) as Map).cast<String, dynamic>();
      (kind, wire) = await e2e.encrypt(c.toUser, Plain(c.kind, c.body, extra));
      await db.setControlWire(id, wire, kind);
    }
    _write({'type': 'send', 'id': id, 'to': c.toUser, 'body': wire, 'kind': kind, 'ts': c.ts, 'push': 'none'});
  }

  /// Sends to everyone in a chat (one person, or each group member).
  Future<void> _controlToChat(String chatId, String kind, Object body, [Map<String, dynamic> extra = const {}]) async {
    if (!isGroup(chatId)) return _control(chatId, kind, body, extra);
    for (final u in await _othersIn(chatId)) {
      await _control(u, kind, body, {...extra, 'g': chatId});
    }
  }

  // ---------------- groups ----------------

  /// Creates a group and tells every member (encrypted, one by one).
  Future<String> createGroup(String name, List<String> memberIds) async {
    final id = 'g_${_uuid.v4().replaceAll('-', '').substring(0, 20)}';
    final members = {myId, ...memberIds}.toList();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.saveGroup(id, name.trim(), myId, now, members);
    await _announceGroup(id);
    await db.addSystem(id, 'Aap ne group "${name.trim()}" banaya', id: 'sys-$id-created');
    return id;
  }

  Future<void> renameGroup(String groupId, String name) async {
    final g = await db.group(groupId);
    if (g == null || !g.canEdit(myId)) return;
    await db.saveGroup(groupId, name.trim(), g.createdBy, g.createdAt, await db.groupMemberIds(groupId));
    await db.addSystem(groupId, 'Aap ne group ka naam "${name.trim()}" rakha');
    await _announceGroup(groupId);
  }

  Future<void> addGroupMembers(String groupId, List<String> userIds) async {
    final g = await db.group(groupId);
    if (g == null || !g.canAdd(myId)) return;
    final before = await db.groupMemberIds(groupId);
    final members = {...before, ...userIds}.toList();
    await db.saveGroup(groupId, g.name, g.createdBy, g.createdAt, members);
    final added = [for (final u in userIds) if (!before.contains(u)) u];
    if (added.isNotEmpty) await db.addSystem(groupId, 'Aap ne ${await _names(added)} ko add kiya');
    await _announceGroup(groupId);
    await _tellTag(groupId, added);
  }

  /// An admin removes someone. They are told, and stop getting messages.
  Future<void> removeGroupMember(String groupId, String userId) async {
    final g = await db.group(groupId);
    if (g == null || !g.isAdmin(myId) || userId == myId) return;
    final rest = [for (final u in await db.groupMemberIds(groupId)) if (u != userId) u];
    await db.saveGroup(groupId, g.name, g.createdBy, g.createdAt, rest);
    await db.saveGroupMeta(groupId, admins: (g.adminIds..remove(userId)).join(','));
    await db.addSystem(groupId, 'Aap ne ${await _names([userId])} ko nikal diya');
    await _announceGroup(groupId, alsoTell: [userId]);
  }

  Future<void> setGroupAdmin(String groupId, String userId, bool admin) async {
    final g = await db.group(groupId);
    if (g == null || !g.isAdmin(myId)) return;
    final admins = g.adminIds;
    admin ? admins.add(userId) : admins.remove(userId);
    if (admins.isEmpty) return; // a group always keeps an admin
    await db.saveGroupMeta(groupId, admins: admins.join(','));
    await db.addSystem(groupId, admin ? 'Aap ne ${await _names([userId])} ko admin banaya' : '${await _names([userId])} ab admin nahi');
    await _announceGroup(groupId);
  }

  Future<void> setGroupDescription(String groupId, String text) async {
    final g = await db.group(groupId);
    if (g == null || !g.canEdit(myId)) return;
    await db.saveGroupMeta(groupId, description: text.trim());
    await db.addSystem(groupId, 'Aap ne group ki tafseel badli');
    await _announceGroup(groupId);
  }

  /// The group photo is encrypted like any attachment; members get its key.
  Future<void> setGroupPhoto(String groupId, Uint8List? jpeg) async {
    final g = await db.group(groupId);
    if (g == null || !g.canEdit(myId)) return;
    var photo = '';
    if (jpeg != null) {
      final local = await media.keepLocal(jpeg, 'image/jpeg');
      final ref = await media.upload(MediaRef(local: local, mime: 'image/jpeg', size: jpeg.length));
      photo = ref.encode(forWire: true);
    }
    await db.saveGroupMeta(groupId, photo: photo);
    await db.addSystem(groupId, jpeg == null ? 'Aap ne group ki photo hata di' : 'Aap ne group ki photo badli');
    await _announceGroup(groupId);
  }

  Future<void> setGroupPerms(String groupId, GroupPerms perms) async {
    final g = await db.group(groupId);
    if (g == null || !g.isAdmin(myId)) return;
    await db.saveGroupMeta(groupId, perms: perms.encode());
    await db.addSystem(groupId, perms.send == 'admins' ? 'Ab sirf admins message bhej sakte hain' : 'Group settings badli gayin');
    await _announceGroup(groupId);
  }

  /// The group's invite link (made on first use). Resetting makes old links useless.
  Future<String?> groupInviteLink(String groupId, {bool reset = false}) async {
    final g = await db.group(groupId);
    if (g == null || !g.canAdd(myId)) return null;
    var secret = g.invite;
    if (secret.isEmpty || reset) {
      secret = base64Url.encode(MediaCrypto.randomBytes(18));
      await db.saveGroupMeta(groupId, invite: secret);
      await _announceGroup(groupId);
    }
    return GroupInvite(groupId, myId, secret, g.name).link(Config.server);
  }

  /// Asks the admin in the link to add me. Returns the group's name.
  Future<String?> joinByLink(String text) async {
    final inv = GroupInvite.parse(text);
    if (inv == null || inv.adminId == myId) return null;
    Prefs.declinedGroups.value = {...Prefs.declinedGroups.value}..remove(inv.groupId);
    await Prefs.setJoining(inv.groupId, true);
    await _ensureContact(inv.adminId);
    await _control(inv.adminId, 'group_join', {'g': inv.groupId, 's': inv.secret});
    return inv.name;
  }

  /// A group I do not know yet: the sender must be in it, and be its
  /// creator, an admin, or allowed to add people.
  bool _mayAddMe(Map<String, dynamic> g, String from) {
    final members = (g['members'] as List).cast<String>();
    if (!members.contains(from)) return false;
    if (g['by'] == from) return true;
    final admins = (g['admins'] as List?)?.cast<String>() ?? [g['by'] as String];
    final perms = g['perms'] is Map ? GroupPerms.parse(jsonEncode(g['perms'])) : const GroupPerms();
    return admins.contains(from) || perms.add == 'all';
  }

  /// Checks an update from [from] against the group's rules: only admins
  /// may remove members, change admins, settings or the link; editing and
  /// adding follow the group's permissions.
  Future<bool> _groupChangeAllowed(Group known, List<String> before, String from, Map<String, dynamic> g) async {
    if (known.isAdmin(from)) return true;
    final members = (g['members'] as List).cast<String>();
    final removed = before.any((u) => !members.contains(u) && u != from);
    final added = members.any((u) => !before.contains(u));
    final admins = (g['admins'] as List?)?.cast<String>().toSet();
    if (removed) return false;
    if (admins != null && (admins.length != known.adminIds.length || !admins.containsAll(known.adminIds))) return false;
    if (g['perms'] is Map && GroupPerms.parse(jsonEncode(g['perms'])).encode() != known.rules.encode()) return false;
    if (g['invite'] is String && g['invite'] != known.invite && !known.canAdd(from)) return false;
    if (added && !known.canAdd(from)) return false;
    final edits = g['name'] != known.name || (g['desc'] is String && g['desc'] != known.description) || (g['photo'] is String && g['photo'] != known.photo);
    if (edits && !known.canEdit(from)) return false;
    return true;
  }

  Future<String> _names(List<String> ids) async {
    final out = <String>[];
    for (final id in ids) {
      if (id == myId) {
        out.add('Aap');
        continue;
      }
      final c = await db.contact(id);
      out.add((c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? 'Koi'));
    }
    return out.join(', ');
  }

  Future<void> leaveGroup(String groupId) async {
    final g = await db.group(groupId);
    if (g == null) return;
    final rest = [for (final u in await db.groupMemberIds(groupId)) if (u != myId) u];
    for (final u in rest) {
      await _control(u, 'group_leave', {'id': groupId});
    }
    await db.saveGroup(groupId, g.name, g.createdBy, g.createdAt, rest);
    await db.addSystem(groupId, 'Aap ne group chhor diya');
  }

  Future<Map<String, Object>> _groupInfo(String groupId) async {
    final g = (await db.group(groupId))!;
    final members = await db.groupMemberIds(groupId);
    return {
      'id': g.id,
      'name': g.name,
      'by': g.createdBy,
      'at': g.createdAt,
      'members': members,
      'admins': g.adminIds.toList(),
      'desc': g.description,
      'photo': g.photo,
      'perms': g.rules.toJson(),
      'invite': g.invite,
    };
  }

  /// Sends the group's state to every member ([alsoTell]: someone just removed).
  Future<void> _announceGroup(String groupId, {List<String> alsoTell = const []}) async {
    final info = await _groupInfo(groupId);
    for (final u in {...info['members'] as List<String>, ...alsoTell}) {
      if (u != myId) await _control(u, 'group', info);
    }
  }

  // ---------------- status ----------------

  /// Posts a 24-hour status to every contact.
  Future<void> postStatus({String text = '', int color = 0xFFE63946, Uint8List? image, String mime = ''}) async {
    var kind = 'text';
    var body = text.trim();
    if (image != null) {
      kind = 'image';
      final local = await media.keepLocal(image, mime);
      final up = await media.upload(MediaRef(local: local, mime: mime, size: image.length, caption: body));
      body = up.encode(forWire: true);
    }
    final s = StatusUpdate(
      id: _uuid.v4(),
      userId: myId,
      kind: kind,
      body: body,
      color: color,
      ts: DateTime.now().millisecondsSinceEpoch,
      viewed: true,
    );
    await db.saveStatus(s);
    final payload = _statusPayload(s);
    for (final id in await statusAudience()) {
      await _control(id, 'status', payload);
    }
  }

  /// Who gets my status updates (Settings → Privacy → Status).
  Future<List<String>> statusAudience() async {
    final contacts = await db.contactIds();
    final list = Prefs.statusList.value;
    return switch (Prefs.statusAudience.value) {
      'except' => [for (final c in contacts) if (!list.contains(c)) c],
      'only' => [for (final c in list) if (c != myId) c],
      _ => contacts,
    };
  }

  /// I opened someone's status: they see me among the viewers (only with
  /// read receipts on, as on WhatsApp).
  Future<void> statusSeen(StatusUpdate s) async {
    if (s.userId == myId || !Prefs.readReceipts.value) return;
    await _control(s.userId, 'status_seen', {'id': s.id});
  }

  /// A reply to someone's status goes to their chat, quoting it.
  Future<void> replyToStatus(StatusUpdate s, String text) async {
    final quote = s.kind == 'image' ? '📷 Photo' : (s.body.length > 60 ? '${s.body.substring(0, 60)}…' : s.body);
    await sendText(s.userId, '↩️ Status: $quote\n${text.trim()}', withPreview: false);
  }

  static Map<String, Object> _statusPayload(StatusUpdate s) =>
      {'id': s.id, 'kind': s.kind, 'body': s.body, 'color': s.color, 'ts': s.ts};

  Future<void> deleteStatus(String id) async {
    await db.deleteStatus(id);
    for (final c in await db.allContacts()) {
      await _control(c.id, 'status_delete', {'id': id});
    }
    await (db.delete(db.statusViews)..where((v) => v.statusId.equals(id))).go();
  }

  // ---------------- reactions, delete ----------------

  Future<void> react(String chatId, String messageId, String emoji) async {
    await db.setReaction(messageId, myId, emoji);
    await _controlToChat(chatId, 'reaction', {
      'm': messageId,
      // Older apps know only plain emoji: they get the closest one.
      'e': Sticker.naaksuPack[Sticker.naaksuId(emoji)] ?? emoji,
      'n': ?Sticker.naaksuId(emoji),
    });
  }

  /// Changes my text message (or a caption) for everyone, within 15 minutes.
  Future<bool> editText(String chatId, String messageId, String text) async {
    if (!await db.editMessage(messageId, text, by: myId, myId: myId)) return false;
    await _controlToChat(chatId, 'edit', {'m': messageId, 't': text.trim()});
    return true;
  }

  /// Pins a message above the chat for everyone in it; null unpins.
  Future<void> pin(String chatId, String? messageId, {Duration lasts = const Duration(days: 7)}) async {
    final until = DateTime.now().add(lasts).millisecondsSinceEpoch;
    if (!await db.pinMessage(chatId, messageId, until)) return;
    await _controlToChat(chatId, 'pin', {'m': messageId, 'u': messageId == null ? 0 : until});
  }

  Future<void> setStarred(Iterable<String> ids, bool on) => db.setStarred(ids, on);

  /// Sends copies of [msgs] to each of [chatIds], marked as forwarded.
  /// Attachments are not uploaded again: the copy points at the same
  /// encrypted file, with the same key.
  Future<void> forward(List<Message> msgs, List<String> chatIds) async {
    for (final chatId in chatIds) {
      for (final m in msgs) {
        if (!_chatKinds.contains(m.kind) || m.kind == 'once') continue;
        final saved = await db.addOutgoing(
          id: _uuid.v4(),
          chatId: chatId,
          kind: m.kind,
          body: m.body,
          forwarded: true,
          groupMembers: isGroup(chatId) ? await _othersIn(chatId) : const [],
        );
        _queueMessage(saved.id);
      }
    }
  }

  Future<void> deleteForEveryone(String chatId, String messageId) async {
    if (!await db.mayDeleteForAll(chatId, myId)) return;
    if (await db.deleteForEveryone(messageId, by: myId, myId: myId)) {
      await _controlToChat(chatId, 'delete', {'m': messageId});
    }
  }

  // ---------------- calls ----------------

  /// Call set-up messages are encrypted like everything else but never
  /// stored: a call is only worth setting up now. [push] tells the server, which
  /// cannot read them, whether to ring the other phone (see server/calls.go).
  ///
  /// A signal lost on the way would leave the call hanging, so without a
  /// connection it waits for one, and it is sent again until the server
  /// confirms it. False if no connection came in time.
  Future<bool> sendCallSignal(String to, Map<String, dynamic> data, {String push = 'none'}) async {
    if (!isOnline && !await _waitOnline(const Duration(seconds: 15))) return false;
    final done = Completer<bool>();
    _queue(() async {
      try {
        final (kind, wire) = await e2e.encrypt(to, Plain('call', jsonEncode(data)));
        final id = _uuid.v4();
        final frame = {
          'type': 'send', 'id': id, 'to': to, 'body': wire, 'kind': kind, 'ts': _now(), //
          'push': push, 'call': data['call'],
        };
        _unconfirmed[id] = (DateTime.now(), frame);
        _write(frame);
        // No word from the server: the connection may be dead without saying so.
        Timer(const Duration(seconds: 3), () {
          if (_unconfirmed.containsKey(id) && isOnline && !_stopped) kick();
        });
        done.complete(true);
      } catch (e) {
        done.complete(false);
      }
    });
    return done.future;
  }

  /// Call signals the server has not confirmed yet, oldest first.
  final _unconfirmed = <String, (DateTime, Map<String, dynamic>)>{};
  Completer<void>? _onlineAgain;

  Future<bool> _waitOnline(Duration most) async {
    if (_stopped) return false;
    kick();
    try {
      await (_onlineAgain ??= Completer<void>()).future.timeout(most);
      return isOnline;
    } on TimeoutException {
      return false;
    }
  }

  /// After a reconnect. The other phone ignores one it already has.
  void _resendCallSignals() {
    _unconfirmed.removeWhere((_, v) => DateTime.now().difference(v.$1) > const Duration(seconds: 45));
    for (final (_, frame) in _unconfirmed.values) {
      _write(frame);
    }
  }

  static int _now() => DateTime.now().millisecondsSinceEpoch;

  // ---------------- typing, open/close ----------------

  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  // ---------------- disappearing messages ----------------

  static String timerLabel(int secs) => switch (secs) {
        86400 => '24 ghante',
        604800 => '7 din',
        7776000 => '90 din',
        _ => '${(secs / 86400).round()} din',
      };

  /// The notice in the chat (stored in Roman Urdu; L10n.known translates it).
  static String timerNotice(String who, int secs) =>
      secs == 0 ? '$who ne disappearing messages band kar diye' : '$who ne disappearing messages ${timerLabel(secs)} ke liye on kiye';

  static String liveNotice(String who, bool on) => on ? '$who ne live typing on ki' : '$who ne live typing band ki';

  /// "Delete for everyone" off (or back on) for this chat, on this phone only:
  /// messages others delete stay here. Nobody else is told.
  Future<void> setKeep(String chatId, bool keep) async {
    await db.ensureChat(chatId);
    await db.setKeep(chatId, keep);
  }

  /// Turns disappearing messages on (seconds) or off (0) for everyone in the chat.
  Future<void> setTimer(String chatId, int secs) async {
    await db.ensureChat(chatId);
    await db.setTimer(chatId, secs);
    await db.addSystem(chatId, timerNotice('Aap', secs));
    await _controlToChat(chatId, 'timer', {'s': secs});
  }

  // ---------------- live typing ----------------
  //
  // Both people turn it on for their chat. Each side then sends what it is
  // writing as it writes, encrypted with a key it gave the other phone over
  // the end-to-end encrypted channel. The server only passes it along to a
  // phone that is online, and keeps nothing.

  Future<void> setLive(String chatId, bool on) async {
    if (isGroup(chatId)) return;
    final key = on ? base64Encode(MediaCrypto.randomBytes(32)) : '';
    await db.ensureChat(chatId); // a chat with no messages yet has no row to keep the key in
    await db.setLiveKey(chatId, key);
    await _control(chatId, 'live', {'on': on, if (on) 'k': key});
    await db.addSystem(chatId, liveNotice('Aap', on));
    if (!on) sendLive(chatId, '');
  }

  final _askedLive = <String>{};

  /// On for me but not, as far as I know, for them: they may have turned it on
  /// while this phone could not note it (an older version lost the key then).
  /// Sends mine again, and theirs comes back if it is on. Once per start.
  Future<void> checkLive(String chatId) async {
    if (isGroup(chatId) || _askedLive.contains(chatId)) return;
    final c = await db.chat(chatId);
    if (c == null || c.liveKey.isEmpty || c.peerLiveKey.isNotEmpty || !_askedLive.add(chatId)) return;
    await _control(chatId, 'live', {'on': true, 'k': c.liveKey});
  }

  DateTime _lastLive = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _liveLater;

  /// What I am writing in [chatId], at most a few times a second.
  void sendLive(String chatId, String text) {
    _liveLater?.cancel();
    final wait = const Duration(milliseconds: 250) - DateTime.now().difference(_lastLive);
    if (wait > Duration.zero && text.isNotEmpty) {
      _liveLater = Timer(wait, () => sendLive(chatId, text));
      return;
    }
    _lastLive = DateTime.now();
    () async {
      final c = await db.chat(chatId);
      if (c == null || c.liveKey.isEmpty || c.peerLiveKey.isEmpty || !isOnline) return;
      final clipped = text.length > 1000 ? text.substring(text.length - 1000) : text;
      final (blob, _) = MediaCrypto.encrypt(Uint8List.fromList(utf8.encode(clipped)), key: base64Decode(c.liveKey));
      _write({'type': 'live', 'to': chatId, 'body': base64Encode(blob)});
    }();
  }

  Future<void> _onLive(String from, String body) async {
    final c = await db.chat(from);
    // Only shown when I turned it on too.
    if (c == null || c.liveKey.isEmpty || c.peerLiveKey.isEmpty) return;
    try {
      final text = utf8.decode(MediaCrypto.decrypt(base64Decode(body), base64Decode(c.peerLiveKey)));
      if (text.isEmpty) return _clearLive(from);
      live.value = {...live.value, from: text};
      _liveTimers[from]?.cancel();
      _liveTimers[from] = Timer(const Duration(seconds: 30), () => _clearLive(from));
    } catch (_) {} // an old key, or not meant for us
  }

  void _clearLive(String from) {
    _liveTimers.remove(from)?.cancel();
    if (!live.value.containsKey(from)) return;
    live.value = Map.of(live.value)..remove(from);
  }

  void notifyTyping(String chatId, {String status = 'typing'}) {
    if (isGroup(chatId)) return; // typing is only shown in one-to-one chats
    final now = DateTime.now();
    if (now.difference(_lastTypingSent) < const Duration(seconds: 3)) return;
    _lastTypingSent = now;
    _write({'type': 'typing', 'to': chatId, 'status': status});
  }

  Future<void> openChat(String chatId) async {
    activeChat = chatId;
    unawaited(Notify.cancelChat(chatId));
    await db.ensureChat(chatId);
    await _sendReadReceipts(chatId);
    if (!isGroup(chatId)) _write({'type': 'presence_sub', 'users': [chatId]});
    if (!isGroup(chatId)) unawaited(refreshContact(chatId));
    unawaited(checkLive(chatId));
  }

  /// Picks up a contact's new name, about line or photo.
  Future<void> refreshContact(String id) async {
    try {
      final u = await api.user(id);
      await db.upsertContact(u.id, await _handleOf(u), u.name, about: u.about, photo: u.photo);
    } catch (_) {}
  }

  /// The number or email I know someone by stays, even after they took a
  /// username and the server no longer shows it.
  Future<String> _handleOf(RemoteUser u) async {
    final had = (await db.contact(u.id))?.phone ?? '';
    return (u.handle.isEmpty || u.handle.startsWith('@')) && had.isNotEmpty && !had.startsWith('@') ? had : u.handle;
  }

  String _contactsSent = '';

  /// The server learns the ids of the people I chat with, so that "My
  /// contacts" in the privacy settings means them. Only when it changed.
  Future<void> _uploadContacts() async {
    try {
      await Prefs.setKnown(await db.knownIds());
      final ids = await db.contactIds();
      final key = ids.join(',');
      if (key == _contactsSent) return;
      await api.setContacts(ids);
      _contactsSent = key;
    } catch (e) {
      debugPrint('sync: contacts: $e');
    }
  }

  /// "Mark as read" from a notification, without opening the chat.
  Future<void> markRead(String chatId) => _sendReadReceipts(chatId);

  void closeChat(String chatId) {
    if (activeChat == chatId) activeChat = null;
    if (!isGroup(chatId)) sendLive(chatId, ''); // no longer writing
  }

  Future<void> _sendReadReceipts(String chatId) async {
    final rows = await db.markChatRead(chatId);
    if (rows.isEmpty || !isOnline) return;
    await _receiptsFor(rows, 'read');
    await db.markReadReceiptsSent([for (final m in rows) m.id]);
  }

  /// My privacy for one chat: does the sender get my (delivered, read)
  /// receipts? The chat's own setting beats Settings; groups get both unless
  /// the chat says otherwise. No double ticks means no blue ticks either.
  Future<(bool, bool)> receiptsAllowed(String chatId) async {
    final c = await db.chat(chatId);
    final group = isGroup(chatId);
    final d = c?.deliveryReceipts ?? 0;
    final delivery = d == 0 ? (group || Prefs.deliveryReceipts.value) : d == 1;
    final r = c?.readReceipts ?? 0;
    final read = delivery && (r == 0 ? (group || Prefs.readReceipts.value) : r == 1);
    return (delivery, read);
  }

  /// Read receipts go to each message's sender, using the id the sender
  /// knows (a group copy id for group messages).
  Future<void> _receiptsFor(List<Message> rows, String status) async {
    final bySender = <String, List<String>>{};
    final allowed = <String, bool>{};
    for (final m in rows) {
      final group = isGroup(m.chatId);
      // Blue ticks turned off for this chat (or in Settings): none go.
      if (status == 'read' && !(allowed[m.chatId] ??= (await receiptsAllowed(m.chatId)).$2)) continue;
      final sender = group ? m.senderId : m.chatId;
      if (sender == null) continue;
      bySender.putIfAbsent(sender, () => []).add(group ? '${m.id}~$myId' : m.id);
    }
    for (final e in bySender.entries) {
      _write({'type': 'receipt', 'status': status, 'ids': e.value, 'to': e.key});
    }
  }

  // =====================================================================
  // incoming
  // =====================================================================

  // Frames are handled strictly one after another, in arrival order.
  Future<void> _chain = Future.value();
  void _onData(dynamic raw) {
    _lastFrame = DateTime.now();
    _chain = _chain.then((_) => _handle(raw)).catchError((Object e, StackTrace st) {
      debugPrint('sync: frame failed: $e\n$st');
    });
  }

  Future<void> _handle(dynamic raw) async {
    final Map<String, dynamic> f;
    try {
      f = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (f['type']) {
      case 'hello':
        _attempt = 0;
        if (f['serverTs'] case final int ts) _skew = ts - _now();
        state.value = ConnState.online;
        _resendCallSignals();
        _onlineAgain?.complete();
        _onlineAgain = null;
        await _afterConnect();
      case 'synced':
        synced.value++;
      case 'message':
      case 'messages':
        await _receive((f['messages'] as List).cast<Map<String, dynamic>>());
      case 'ack':
        await _onAck(f['id'] as String, f['serverTs'] as int);
      case 'receipts':
        for (final r in (f['receipts'] as List).cast<Map<String, dynamic>>()) {
          final s = r['status'] == 'read' ? MsgStatus.read : MsgStatus.delivered;
          await _onStatus(r['id'] as String, s, (r['ts'] as int?) ?? DateTime.now().millisecondsSinceEpoch);
        }
      case 'presence':
        final uid = f['user'] as String;
        final p = Presence(f['online'] == true, (f['lastSeen'] ?? 0) as int);
        final wasOnline = presence.value[uid]?.online ?? false;
        presence.value = {...presence.value, uid: p};
        // Offline with no time: they hide it from me now, so forget the old one too.
        if (!p.online) await db.setLastSeen(uid, p.lastSeen);
        // Messages to them may be waiting because they had no keys yet (they
        // upload keys when they connect): try those again now.
        if (p.online && !wasOnline) _drainOutbox();
      case 'call':
        // They declined from the notification, without opening the app.
        // Or their phone, woken by a push, has started to ring.
        final t = switch (f['status']) { 'declined' => 'decline', 'ringing' => 'ringing', _ => null };
        if (t != null) _calls.add(CallSignal(f['from'] as String, {'t': t, 'call': f['id']}, serverNow()));
      case 'live':
        await _onLive(f['from'] as String, (f['body'] ?? '') as String);
      case 'typing':
        _onTyping(f['from'] as String, (f['status'] ?? 'typing') as String);
    }
  }

  Future<void> _onAck(String id, int serverTs) async {
    if (_unconfirmed.remove(id) != null) return;
    final tilde = id.indexOf('~');
    if (tilde > 0) {
      await db.setGroupReceipt(id.substring(0, tilde), id.substring(tilde + 1), MsgStatus.sent);
    } else if (!await db.ackControl(id)) {
      await db.markSent(id, serverTs);
    }
  }

  Future<void> _onStatus(String id, int status, int at) async {
    final tilde = id.indexOf('~');
    if (tilde > 0) {
      await db.setGroupReceipt(id.substring(0, tilde), id.substring(tilde + 1), status, at);
    } else {
      // With my blue ticks off in this chat I do not see theirs either.
      if (status == MsgStatus.read) {
        final m = await db.messageById(id);
        if (m != null && !(await receiptsAllowed(m.chatId)).$2) status = MsgStatus.delivered;
      }
      await db.advanceStatus(id, status, at);
    }
  }

  Future<void> _afterConnect() async {
    await _drainOutbox();
    unawaited(_uploadContacts());
    // Read receipts made while offline.
    final unsent = await db.unsentReadReceipts();
    if (unsent.isNotEmpty) {
      await _receiptsFor(unsent, 'read');
      await db.markReadReceiptsSent([for (final m in unsent) m.id]);
    }
    // Presence for everyone we know.
    final contacts = await db.allContacts();
    if (contacts.isNotEmpty) {
      _write({'type': 'presence_sub', 'users': [for (final c in contacts) c.id]});
    }
  }

  Future<void> _receive(List<Map<String, dynamic>> list) async {
    final delivered = <String>[];
    final silent = <String>[]; // delivered, but the sender is not told (double ticks off)
    final readNow = <Message>[];
    final fresh = <String>{}; // chats with something new to notify about
    var usedPreKey = false;
    for (final e in list) {
      final envId = e['id'] as String;
      final from = e['from'] as String;
      final serverTs = e['serverTs'] as int;
      final wireKind = (e['kind'] ?? '') as String;
      usedPreKey |= wireKind == 'prekey';

      // Group copies arrive as "<id>~<me>"; the message itself is <id>.
      final localId = envId.contains('~') ? envId.substring(0, envId.indexOf('~')) : envId;
      // Already stored (our delivered receipt got lost): never decrypt twice,
      // the ratchet has moved on. Just confirm again. A placeholder is not the
      // message yet: this may be the copy we asked for.
      final waiting = await db.messageById(localId);
      if (waiting != null && waiting.kind != 'undecryptable') {
        ((await receiptsAllowed(waiting.chatId)).$1 ? delivered : silent).add(envId);
        continue;
      }
      await _ensureContact(from);

      Plain p;
      try {
        p = await e2e.decrypt(from, wireKind, e['body'] as String);
      } catch (err) {
        delivered.add(envId);
        if (E2E.isDuplicate(err)) continue; // a control message we already handled
        debugPrint('sync: decrypt $envId failed: $err');
        if (waiting == null && !envId.contains('~')) {
          await db.addIncoming(
            Message(
              id: localId,
              chatId: from,
              fromMe: false,
              body: 'Message ka intezar hai. Thori der mein khud aa jayega.',
              kind: 'undecryptable',
              ts: serverTs,
              serverTs: serverTs,
              status: MsgStatus.delivered,
              readByMe: _seen == from,
              readReceiptSent: false,
              editedAt: 0,
              starred: false,
              forwarded: false,
              expiresAt: 0,
              preview: '',
            ),
            chatOpen: _seen == from,
          );
        }
        await _askAgain(from, envId);
        continue;
      }
      delivered.add(envId);

      if (!_chatKinds.contains(p.kind)) {
        await _onControl(from, p, serverTs);
        continue;
      }

      final groupId = p.extra['g'] as String?;
      if (groupId != null && Prefs.declinedGroups.value.contains(groupId)) {
        delivered.add(envId); // a group I did not agree to join
        continue;
      }
      if (groupId != null && await db.group(groupId) == null) {
        // Message for a group we have not heard of yet: make a placeholder.
        await db.saveGroup(groupId, 'Group', from, serverTs, [myId, from]);
      }
      final chatId = groupId ?? from;
      if (!(await receiptsAllowed(chatId)).$1) {
        delivered.remove(envId);
        silent.add(envId);
      }
      if (groupId != null) {
        final g = await db.group(groupId);
        if (g != null && !g.canSend(from)) {
          delivered.add(envId); // only admins may send here
          continue;
        }
      }
      final open = _seen == chatId;
      final m = Message(
        id: localId,
        chatId: chatId,
        fromMe: false,
        body: p.body,
        kind: p.kind,
        ts: serverTs,
        serverTs: serverTs,
        status: MsgStatus.delivered,
        readByMe: open,
        readReceiptSent: false,
        editedAt: 0,
        starred: false,
        senderId: groupId != null ? from : null,
        replyTo: p.extra['r'] as String?,
        forwarded: p.extra['fw'] == true,
        expiresAt: switch (p.extra['exp']) { final int s when s > 0 => serverTs + s * 1000, _ => 0 },
        preview: p.kind == 'text' ? (LinkPreview.fromWire(p.extra['lp'])?.encode() ?? '') : '',
      );
      if (waiting != null) {
        await db.fillPlaceholder(m);
      } else {
        await db.addIncoming(m, chatOpen: open);
      }
      if (open) readNow.add(m);
      if (!open && m.kind != 'undecryptable') fresh.add(chatId);
      _clearTyping(from);
      _clearLive(from);
    }
    // Someone used one of our one-time prekeys: top up if we are running low.
    if (usedPreKey) unawaited(e2e.ensureKeys().catchError((Object e) => debugPrint('sync: key top-up failed: $e')));
    if (delivered.isNotEmpty) _write({'type': 'receipt', 'status': 'delivered', 'ids': delivered});
    if (silent.isNotEmpty) _write({'type': 'receipt', 'status': 'delivered', 'ids': silent, 'silent': true});
    if (fresh.isNotEmpty) onIncoming?.call(fresh);
    if (readNow.isNotEmpty) {
      onSeen?.call(readNow.last.chatId);
      await _receiptsFor(readNow, 'read');
      await db.markReadReceiptsSent([for (final m in readNow) m.id]);
    }
  }

  // ---------------- messages that could not be opened ----------------
  //
  // After a reinstall or a new phone, messages encrypted for the old keys
  // cannot be opened. We start a new session and ask the sender for them
  // again; the sender then encrypts them for the new keys.

  final _asked = <String, List<DateTime>>{};
  final _resent = <String, int>{};

  Future<void> _askAgain(String from, String envId) async {
    final now = DateTime.now();
    final recent = _asked.putIfAbsent(from, () => [])..removeWhere((t) => now.difference(t) > const Duration(minutes: 10));
    if (recent.length >= 30) return; // something is badly wrong; do not loop
    // One fresh session is enough for a run of failures.
    if (recent.isEmpty || now.difference(recent.last) > const Duration(minutes: 1)) await e2e.resetSession(from);
    recent.add(now);
    await _control(from, 'retry', {'m': envId});
  }

  Future<void> _resend(String to, String envId) async {
    final tilde = envId.indexOf('~');
    final id = tilde > 0 ? envId.substring(0, tilde) : envId;
    final m = await db.messageById(id);
    final group = m != null && isGroup(m.chatId);
    final forThem = m != null &&
        m.fromMe &&
        _chatKinds.contains(m.kind) &&
        (group ? envId == '$id~$to' && (await _othersIn(m.chatId)).contains(to) : m.chatId == to);
    // Never repeat something they already read, or very old messages: a
    // request like this must not become a way to collect past messages.
    final fresh = forThem && _now() - m.ts < const Duration(days: 30).inMilliseconds && (group || m.status != MsgStatus.read);
    final times = _resent[envId] = (_resent[envId] ?? 0) + 1;
    if (!fresh || times > 3) return _control(to, 'retry_none', {'m': envId});
    await db.resendLater(id, member: group ? to : null);
    _queueMessage(id);
  }

  /// A contact has a new phone: tell it about the groups I made with them and
  /// my current status, which only the old phone knew.
  Future<void> _reintroduce(String userId) async {
    for (final g in await (db.select(db.groups)..where((g) => g.createdBy.equals(myId))).get()) {
      if ((await db.groupMemberIds(g.id)).contains(userId)) await _control(userId, 'group', await _groupInfo(g.id));
    }
    for (final s in await db.watchStatuses().first) {
      if (s.userId == myId) await _control(userId, 'status', _statusPayload(s));
    }
  }

  Future<void> _onControl(String from, Plain p, int serverTs) async {
    Map<String, dynamic> j() => (jsonDecode(p.body) as Map).cast<String, dynamic>();
    switch (p.kind) {
      case 'group':
        final g = j();
        final id = g['id'] as String;
        final members = (g['members'] as List).cast<String>();
        final known = await db.group(id);
        final before = known == null ? const <String>[] : await db.groupMemberIds(id);
        // Only an existing member (or the creator of a new group) may change it.
        if (known != null && !before.contains(from)) return;
        if (known == null && !_mayAddMe(g, from)) return;
        if (known != null && !await _groupChangeAllowed(known, before, from, g)) return;
        if (!members.contains(myId)) {
          // Removed by an admin.
          if (known != null && before.contains(myId) && known.isAdmin(from)) {
            await db.saveGroup(id, known.name, known.createdBy, known.createdAt, members);
            await db.addSystem(id, '${await _names([from])} ne aap ko group se nikal diya', ts: serverTs);
          }
          return;
        }
        if (Prefs.declinedGroups.value.contains(id)) return;
        // "Who can add me to groups: My contacts": someone I have never
        // chatted with cannot put me in a group.
        final askedToJoin = Prefs.joiningGroups.value.contains(id);
        if (askedToJoin) await Prefs.setJoining(id, false);
        if (known == null && !askedToJoin && Prefs.groupAdd.value == 'contacts' && !await db.isContact(from)) {
          await Prefs.declineGroup(id);
          for (final u in members) {
            if (u != myId) await _control(u, 'group_leave', {'id': id});
          }
          final who = (await db.contact(from))?.name ?? 'Kisi';
          await db.ensureChat(from);
          await db.addSystem(from, '$who ne aap ko group "${g['name']}" mein add karna chaha. Aap ki privacy setting ki wajah se aap shamil nahi hue.', ts: serverTs);
          return;
        }
        for (final u in members) {
          if (u != myId) await _ensureContact(u);
        }
        await db.saveGroup(id, g['name'] as String, g['by'] as String, (g['at'] ?? serverTs) as int, members);
        final admins = (g['admins'] as List?)?.cast<String>();
        final perms = g['perms'] is Map ? GroupPerms.parse(jsonEncode(g['perms'])) : null;
        await db.saveGroupMeta(id,
            admins: admins?.join(','), description: g['desc'] as String?, photo: g['photo'] as String?, perms: perms?.encode(), invite: g['invite'] as String?);
        final who = await _names([from]);
        if (known == null) {
          await db.addSystem(id, '$who ne aap ko group "${g['name']}" mein shamil kiya', id: 'sys-$id-joined', ts: serverTs);
        } else {
          if (known.name != g['name']) await db.addSystem(id, 'Group ka naam "${g['name']}" ho gaya', ts: serverTs);
          final added = [for (final u in members) if (!before.contains(u)) u];
          final gone = [for (final u in before) if (!members.contains(u) && u != from) u];
          if (added.isNotEmpty) await db.addSystem(id, '$who ne ${await _names(added)} ko add kiya', ts: serverTs);
          await _tellTag(id, added);
          if (gone.isNotEmpty) await db.addSystem(id, '$who ne ${await _names(gone)} ko nikal diya', ts: serverTs);
          if (admins != null) {
            if (admins.contains(myId) && !known.isAdmin(myId)) await db.addSystem(id, '$who ne aap ko admin banaya', ts: serverTs);
            if (!admins.contains(myId) && known.isAdmin(myId)) await db.addSystem(id, 'Aap ab admin nahi', ts: serverTs);
          }
          if (g['desc'] is String && g['desc'] != known.description) await db.addSystem(id, '$who ne group ki tafseel badli', ts: serverTs);
          if (g['photo'] is String && g['photo'] != known.photo) {
            await db.addSystem(id, (g['photo'] as String).isEmpty ? '$who ne group ki photo hata di' : '$who ne group ki photo badli', ts: serverTs);
          }
          if (perms != null && perms.send != known.rules.send) {
            await db.addSystem(id, perms.send == 'admins' ? 'Ab sirf admins message bhej sakte hain' : 'Ab sab members message bhej sakte hain', ts: serverTs);
          }
        }
      case 'group_join':
        // Someone opened an invite link that names me as the admin to ask.
        final r = j();
        final gid = r['g'] as String;
        final g = await db.group(gid);
        if (g == null || g.invite.isEmpty || r['s'] != g.invite || !g.canAdd(myId)) return;
        final members = await db.groupMemberIds(gid);
        if (!members.contains(myId) || members.contains(from)) return;
        await db.saveGroup(gid, g.name, g.createdBy, g.createdAt, [...members, from]);
        await db.addSystem(gid, '${await _names([from])} link se group mein aaye', ts: serverTs);
        await _announceGroup(gid);
        await _tellTag(gid, [from]);
      case 'group_leave':
        final id = j()['id'] as String;
        final g = await db.group(id);
        if (g == null) return;
        final rest = [for (final u in await db.groupMemberIds(id)) if (u != from) u];
        await db.saveGroup(id, g.name, g.createdBy, g.createdAt, rest);
        final who = (await db.contact(from))?.name ?? 'Koi';
        await db.addSystem(id, '$who ne group chhor diya', ts: serverTs);
      case 'status':
        final s = j();
        await db.saveStatus(StatusUpdate(
          id: s['id'] as String,
          userId: from,
          kind: s['kind'] as String,
          body: s['body'] as String,
          color: (s['color'] ?? 0xFFE63946) as int,
          ts: (s['ts'] ?? serverTs) as int,
          viewed: false,
        ));
      case 'status_seen':
        final id = j()['id'] as String;
        final mine = await (db.select(db.statuses)..where((x) => x.id.equals(id) & x.userId.equals(myId))).getSingleOrNull();
        if (mine != null) await db.into(db.statusViews).insertOnConflictUpdate(StatusViewsCompanion.insert(statusId: id, userId: from, ts: serverTs));
      case 'status_delete':
        final id = j()['id'] as String;
        await db.deleteStatus(id, onlyBy: from);
      case 'reaction':
        final r = j();
        await db.setReaction(r['m'] as String, from, Sticker.naaksuPack.containsKey(r['n']) ? 'n:${r['n']}' : (r['e'] ?? '') as String);
      case 'delete':
        final gone = await db.messageById(j()['m'] as String);
        if (gone == null || !await db.mayDeleteForAll(gone.chatId, from)) return;
        if (Prefs.keepDeleted.value || await db.keepsDeleted(gone.chatId)) return; // stays on this phone
        await db.deleteForEveryone(gone.id, by: from, myId: myId);
      case 'keep': // from versions before 1.0.7, which told the other side
        break;
      case 'timer':
        final chatId = (p.extra['g'] as String?) ?? from;
        if (isGroup(chatId) && !(await db.groupMemberIds(chatId)).contains(from)) return;
        final secs = (j()['s'] ?? 0) as int;
        await db.ensureChat(chatId);
        await db.setTimer(chatId, secs);
        final who = (await db.contact(from))?.name ?? 'Kisi';
        await db.addSystem(chatId, timerNotice(who, secs), ts: serverTs);
      case 'vote':
        final v = j();
        final pollId = v['m'] as String;
        final chatId = (p.extra['g'] as String?) ?? from;
        final poll = await db.messageById(pollId);
        final count = poll == null ? null : answersOf(poll.kind, poll.body);
        if (count == null || poll!.chatId != chatId) return;
        if (poll.kind == 'poll' && Poll.tryParse(poll.body)!.over(serverTs)) return; // too late
        if (isGroup(chatId) && !(await db.groupMemberIds(chatId)).contains(from)) return;
        final opts = {for (final o in (v['o'] as List? ?? const [])) if (o is int && o >= 0 && o < count) o}.toList();
        await db.saveVote(pollId, from, opts, serverTs);
      case 'live':
        // They turned live typing on (with the key for their text) or off.
        final e = j();
        await db.ensureChat(from); // without a row the key would be lost
        final had = await db.chat(from);
        final theirs = e['on'] == true ? (e['k'] ?? '') as String : '';
        await db.setPeerLiveKey(from, theirs);
        if ((had?.peerLiveKey.isNotEmpty ?? false) != theirs.isNotEmpty) {
          final whoLive = (await db.contact(from))?.name ?? 'Kisi';
          await db.addSystem(from, liveNotice(whoLive, theirs.isNotEmpty), ts: serverTs);
        }
        if (theirs.isEmpty) {
          _clearLive(from);
        } else if (e['r'] != true && (had?.liveKey.isNotEmpty ?? false)) {
          // On for me too: make sure they have my key. "r": no answer needed.
          await _control(from, 'live', {'on': true, 'k': had!.liveKey, 'r': true});
        }
      case 'once_open':
        // They have seen my view-once message.
        final m = await db.messageById(j()['m'] as String);
        final ref = m == null ? null : MediaRef.tryParse(m.body);
        if (m == null || ref == null || m.kind != 'once' || !m.fromMe || m.chatId != from) return; // in a group others may not have yet
        await db.updateBody(m.id, ref.seen.encode());
      case 'tag':
        final gid = p.extra['g'] as String?;
        if (gid == null || !isGroup(gid)) return;
        // A group I am only now being added to may not be here yet.
        if (await db.group(gid) != null && !(await db.groupMemberIds(gid)).contains(from)) return;
        final t = ((j()['t'] ?? '') as String).trim();
        await db.setTag(gid, from, t.length > maxTag ? t.substring(0, maxTag) : t);
      case 'guard':
        final chatId = (p.extra['g'] as String?) ?? from;
        if (isGroup(chatId) && (!(await db.groupMemberIds(chatId)).contains(from) || !((await db.group(chatId))?.canEdit(from) ?? false))) return;
        final on = j()['on'] == true;
        await db.ensureChat(chatId);
        if (await db.isGuarded(chatId) == on) return;
        await db.setGuarded(chatId, on);
        await db.addSystem(chatId, guardNotice((await db.contact(from))?.name ?? 'Kisi', on), ts: serverTs);
      case 'edit':
        final e = j();
        await db.editMessage(e['m'] as String, (e['t'] ?? '') as String, by: from, myId: myId);
      case 'pin':
        final e = j();
        final chatId = (p.extra['g'] as String?) ?? from;
        // Only someone in that group may pin in it.
        if (isGroup(chatId) && !(await db.groupMemberIds(chatId)).contains(from)) return;
        await db.pinMessage(chatId, e['m'] as String?, (e['u'] ?? 0) as int);
      case 'retry':
        await _resend(from, j()['m'] as String);
      case 'retry_none':
        await db.dropPlaceholder(j()['m'] as String, from);
      case 'call':
        _calls.add(CallSignal(from, j(), serverTs));
    }
  }

  Future<void> _ensureContact(String id) async {
    if (id == myId || await db.contact(id) != null) return;
    try {
      final u = await api.user(id);
      await db.upsertContact(u.id, u.handle, u.name, lastSeen: u.lastSeen, about: u.about, photo: u.photo);
    } catch (_) {
      await db.upsertContact(id, '', 'Unknown');
    }
    _write({'type': 'presence_sub', 'users': [id]});
  }

  void _onTyping(String from, String status) {
    _typingTimers[from]?.cancel();
    if (status == 'stop') {
      _clearTyping(from);
      return;
    }
    typing.value = {...typing.value, from: status};
    _typingTimers[from] = Timer(const Duration(seconds: 4), () => _clearTyping(from));
  }

  void _clearTyping(String from) {
    _typingTimers.remove(from)?.cancel();
    if (!typing.value.containsKey(from)) return;
    typing.value = Map.of(typing.value)..remove(from);
  }

  /// Finds a user by phone number or email and adds them as a contact.
  /// Or by username, with its [key] if it has one.
  Future<String> startChatWithPhone(String handle, {String key = ''}) async {
    final u = await api.lookup(handle, key: key);
    if (u.id == myId) throw ApiException(400, tr('Ye aap ka apna account hai', 'That is your own account'));
    await db.upsertContact(u.id, await _handleOf(u), u.name, lastSeen: u.lastSeen, about: u.about, photo: u.photo);
    await db.ensureChat(u.id);
    _write({'type': 'presence_sub', 'users': [u.id]});
    return u.id;
  }
}
