import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/media.dart';
import '../data/session.dart';
import '../data/sync.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/media_widgets.dart';
import '../widgets/read_path_io.dart' if (dart.library.js_interop) '../widgets/read_path_web.dart';
import 'group.dart';
import 'security.dart';
import '../l10n.dart';

const quickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

class ChatScreen extends StatefulWidget {
  final String peerId; // a user id, or a group id ("g_...")
  const ChatScreen({super.key, required this.peerId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _pageSize = 60;

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  late AppServices _s;
  late Stream<List<Message>> _messages;
  late Stream<Map<String, List<Reaction>>> _reactions;
  late Stream<Map<String, Contact>> _contacts;
  int _limit = _pageSize;
  bool _hasText = false;
  bool _showJump = false;
  bool _ready = false;
  Message? _replyTo;

  // Voice recording.
  final _recorder = AudioRecorder();
  DateTime? _recStart;
  Timer? _recTick;

  bool get _group => SocialDb.isGroupId(widget.peerId);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _s = Services.of(context);
    _messages = _s.db.watchMessages(widget.peerId, _limit);
    _reactions = _s.db.watchReactions(widget.peerId);
    _contacts = _s.db.select(_s.db.contacts).watch().map((l) => {for (final c in l) c.id: c});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _s.sync.openChat(widget.peerId));
    _input.addListener(() {
      final has = _input.text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
    });
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    // The list is reversed: maxScrollExtent is the oldest message.
    final p = _scroll.position;
    if (p.pixels > p.maxScrollExtent - 600) _loadOlder();
    final jump = p.pixels > 400;
    if (jump != _showJump) setState(() => _showJump = jump);
  }

  int _loadedCount = 0;
  void _loadOlder() {
    if (_loadedCount < _limit) return; // nothing older left
    setState(() {
      _limit += _pageSize;
      _messages = _s.db.watchMessages(widget.peerId, _limit);
    });
  }

  @override
  void dispose() {
    _s.sync.closeChat(widget.peerId);
    _recTick?.cancel();
    _recorder.dispose();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toBottom() {
    if (_scroll.hasClients && _scroll.offset > 0) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
    }
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    _s.sync.sendText(widget.peerId, text, replyTo: _replyTo?.id);
    setState(() => _replyTo = null);
    _toBottom();
    _focus.requestFocus();
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  // ---------------- photo ----------------

  Future<void> _pickPhoto() async {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (bytes.length > 15 * 1024 * 1024) return _toast(tr('Photo 15 MB se bari hai', 'The photo is larger than 15 MB'));
    if (!mounted) return;
    final caption = await showDialog<String>(context: context, builder: (_) => _PhotoPreview(bytes: bytes));
    if (caption == null) return;
    final ext = (f.extension ?? 'jpg').toLowerCase();
    final mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : (ext == 'gif' ? 'image/gif' : 'image/jpeg'));
    await _s.sync.sendMedia(widget.peerId, 'image', bytes, mime, caption: caption, replyTo: _replyTo?.id);
    setState(() => _replyTo = null);
    _toBottom();
  }

  // ---------------- voice ----------------

  Future<void> _startRecording() async {
    try {
      if (!await _recorder.hasPermission()) return _toast(tr('Mic ki ijazat nahi mili', 'No microphone permission'));
      final encoder = kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc;
      final path = await newRecordingPath();
      await _recorder.start(RecordConfig(encoder: encoder, numChannels: 1, bitRate: 32000), path: path);
      setState(() => _recStart = DateTime.now());
      _recTick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
        _s.sync.notifyTyping(widget.peerId, status: 'recording');
      });
    } catch (e) {
      _toast(tr('Recording shuru nahi ho saki (mic nahi mila?)', 'Could not start recording (no microphone?)'));
    }
  }

  Future<void> _stopRecording({required bool send}) async {
    final started = _recStart;
    _recTick?.cancel();
    setState(() => _recStart = null);
    if (started == null) return;
    if (!send) {
      await _recorder.cancel();
      return;
    }
    final path = await _recorder.stop();
    final ms = DateTime.now().difference(started).inMilliseconds;
    if (path == null || ms < 700) return _toast(tr('Bohat chhota tha, bheja nahi', 'Too short, not sent'));
    final bytes = await readRecording(path);
    await _s.sync.sendMedia(
      widget.peerId,
      'voice',
      bytes,
      kIsWeb ? 'audio/webm' : 'audio/mp4',
      durationMs: ms,
      replyTo: _replyTo?.id,
    );
    setState(() => _replyTo = null);
    _toBottom();
  }

  // ---------------- build ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _ChatAppBar(peerId: widget.peerId),
      body: ChatWallpaper(
        child: StreamBuilder<Map<String, Contact>>(
          stream: _contacts,
          builder: (context, contactsSnap) {
            final contacts = contactsSnap.data ?? const {};
            return Column(children: [
              Expanded(
                child: Stack(children: [
                  StreamBuilder<List<Message>>(
                    stream: _messages,
                    builder: (context, snap) {
                      final msgs = snap.data ?? const <Message>[];
                      _loadedCount = msgs.length;
                      if (snap.hasData && msgs.isEmpty) return const _EmptyChat();
                      final byId = {for (final m in msgs) m.id: m};
                      return StreamBuilder<Map<String, List<Reaction>>>(
                        stream: _reactions,
                        builder: (context, rs) => ListView.builder(
                          controller: _scroll,
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                          itemCount: msgs.length,
                          itemBuilder: (context, i) => _buildItem(msgs, i, byId, rs.data ?? const {}, contacts),
                        ),
                      );
                    },
                  ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: AnimatedScale(
                      scale: _showJump ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: FloatingActionButton.small(
                        heroTag: null,
                        onPressed: () =>
                            _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic),
                        child: const Icon(Icons.keyboard_double_arrow_down_rounded),
                      ),
                    ),
                  ),
                ]),
              ),
              if (_replyTo != null)
                _ReplyPreview(
                  m: _replyTo!,
                  author: _authorName(_replyTo!, contacts),
                  onClose: () => setState(() => _replyTo = null),
                ),
              if (_recStart != null)
                _RecordingBar(
                  elapsed: DateTime.now().difference(_recStart!),
                  onCancel: () => _stopRecording(send: false),
                  onSend: () => _stopRecording(send: true),
                )
              else
                _InputBar(
                  controller: _input,
                  focus: _focus,
                  hasText: _hasText,
                  onSend: _send,
                  onMic: _startRecording,
                  onPhoto: _pickPhoto,
                  onTyping: () => _s.sync.notifyTyping(widget.peerId),
                ),
            ]);
          },
        ),
      ),
    );
  }

  String _authorName(Message m, Map<String, Contact> contacts) {
    if (m.fromMe) return tr('Aap', 'You');
    final id = m.senderId ?? m.chatId;
    final c = contacts[id];
    return (c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? '');
  }

  /// msgs is newest-first. A bubble gets a tail when it starts a run of
  /// messages from the same side; a date chip appears above each new day.
  Widget _buildItem(
    List<Message> msgs,
    int i,
    Map<String, Message> byId,
    Map<String, List<Reaction>> reactions,
    Map<String, Contact> contacts,
  ) {
    final m = msgs[i];
    final older = i + 1 < msgs.length ? msgs[i + 1] : null;
    final d = DateTime.fromMillisecondsSinceEpoch(m.ts);
    final newDay = older == null || !_sameDay(d, DateTime.fromMillisecondsSinceEpoch(older.ts));
    final notice = m.kind == 'system' || m.kind == 'undecryptable';
    final firstInRun = newDay ||
        older.fromMe != m.fromMe ||
        older.kind == 'system' ||
        (m.senderId != null && older.senderId != m.senderId);
    final Widget item;
    if (notice) {
      item = _Notice(
        key: ValueKey(m.id),
        m: m,
        onTap: _group ? null : () => openSecurity(context, widget.peerId),
      );
    } else {
      final quoted = m.replyTo == null ? null : byId[m.replyTo];
      item = _SwipeToReply(
        key: ValueKey(m.id),
        onReply: m.kind == 'deleted' ? null : () => setState(() => _replyTo = m),
        child: _Bubble(
          m: m,
          tail: firstInRun,
          group: _group,
          sender: _group && !m.fromMe && firstInRun ? _authorName(m, contacts) : null,
          quoted: quoted,
          quotedAuthor: quoted == null ? null : _authorName(quoted, contacts),
          reactions: reactions[m.id] ?? const [],
          onLongPress: () => _actions(m),
        ),
      );
    }
    if (!newDay) return Padding(padding: EdgeInsets.only(top: firstInRun ? 8 : 2), child: item);
    return Column(children: [
      // The very top of the conversation says it is encrypted, as a reminder.
      if (older == null) _E2EBanner(onTap: _group ? null : () => openSecurity(context, widget.peerId)),
      _DayChip(label: dayLabel(d)),
      item,
    ]);
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  // ---------------- long-press menu ----------------

  void _actions(Message m) {
    if (m.kind == 'deleted') return;
    HapticFeedback.selectionClick();
    final canUnsend = m.fromMe && DateTime.now().millisecondsSinceEpoch - m.ts < const Duration(hours: 48).inMilliseconds;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final e in quickReactions)
                InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () {
                    _s.sync.react(widget.peerId, m.id, e);
                    Navigator.pop(ctx);
                  },
                  child: Padding(padding: const EdgeInsets.all(8), child: Text(e, style: const TextStyle(fontSize: 28))),
                ),
            ]),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.reply_rounded),
            title: Text(tr('Jawab dein', 'Reply')),
            onTap: () {
              Navigator.pop(ctx);
              setState(() => _replyTo = m);
              _focus.requestFocus();
            },
          ),
          if (m.kind == 'text')
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Copy'),
              onTap: () {
                Clipboard.setData(ClipboardData(text: m.body));
                Navigator.pop(ctx);
              },
            ),
          if (_group && m.fromMe)
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('Message info'),
              onTap: () {
                Navigator.pop(ctx);
                showModalBottomSheet(context: context, builder: (_) => GroupReceiptsSheet(messageId: m.id));
              },
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded),
            title: Text(tr('Sirf mere liye delete', 'Delete for me')),
            onTap: () {
              _s.db.deleteMessage(m.id);
              Navigator.pop(ctx);
            },
          ),
          if (canUnsend)
            ListTile(
              leading: const Icon(Icons.delete_forever_rounded, color: Brand.crimson),
              title: Text(tr('Sab ke liye delete', 'Delete for everyone'), style: TextStyle(color: Brand.crimson)),
              onTap: () {
                _s.sync.deleteForEveryone(widget.peerId, m.id);
                Navigator.pop(ctx);
              },
            ),
        ]),
      ),
    );
  }
}

// =====================================================================
// app bar
// =====================================================================

class _ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String peerId;
  const _ChatAppBar({required this.peerId});

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final group = SocialDb.isGroupId(peerId);
    return AppBar(
      toolbarHeight: 64,
      titleSpacing: 0,
      title: group ? _GroupTitle(groupId: peerId) : _PersonTitle(peerId: peerId),
      actions: [
        IconButton(
          tooltip: 'Video call',
          icon: const Icon(Icons.videocam_outlined),
          onPressed: () => group ? _groupCallsSoon(context) : s.calls.start(peerId, video: true),
        ),
        IconButton(
          tooltip: 'Voice call',
          icon: const Icon(Icons.call_outlined),
          onPressed: () => group ? _groupCallsSoon(context) : s.calls.start(peerId, video: false),
        ),
      ],
    );
  }

  static void _groupCallsSoon(BuildContext context) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(tr('Group calls abhi nahi: pehle 1-to-1 calls. Kisi member ko seedha call karein.', 'No group calls yet. Call a member directly.')),
      behavior: SnackBarBehavior.floating,
    ));
}

class _PersonTitle extends StatelessWidget {
  final String peerId;
  const _PersonTitle({required this.peerId});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final hint = Theme.of(context).hintColor;
    return StreamBuilder<Contact?>(
      stream: s.db.watchContact(peerId),
      builder: (context, snap) {
        final c = snap.data;
        final name = (c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? '');
        return _TitleRow(
          avatar: Hero(tag: 'avatar-$peerId', child: Avatar(name: name, seed: peerId, size: 40, photo: c?.photo ?? '')),
          name: name,
          onTap: () => openSecurity(context, peerId),
          subtitle: AnimatedBuilder(
            animation: Listenable.merge([s.sync.presence, s.sync.typing, s.sync.state]),
            builder: (context, _) {
              final typing = s.sync.typing.value[peerId];
              final p = s.sync.presence.value[peerId];
              String text;
              Color color = hint;
              if (s.sync.state.value != ConnState.online) {
                text = tr('internet ka intezar…', 'waiting for network…');
              } else if (typing != null) {
                text = typing == 'recording' ? tr('voice note record ho raha hai…', 'recording audio…') : tr('likh rahe hain…', 'typing…');
                color = Brand.mint;
              } else if (p?.online ?? false) {
                text = 'online';
                color = Brand.mint;
              } else {
                text = lastSeenLabel(p?.lastSeen ?? c?.lastSeen ?? 0);
              }
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: Text(text, key: ValueKey(text), style: TextStyle(fontSize: 12.5, color: color, fontWeight: FontWeight.w500)),
              );
            },
          ),
        );
      },
    );
  }
}

class _GroupTitle extends StatelessWidget {
  final String groupId;
  const _GroupTitle({required this.groupId});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final hint = Theme.of(context).hintColor;
    return StreamBuilder<Group?>(
      stream: s.db.watchGroup(groupId),
      builder: (context, g) => StreamBuilder<List<String>>(
        stream: s.db.watchGroupMemberIds(groupId),
        builder: (context, members) => FutureBuilder<List<String>>(
          future: _names(s, members.data ?? const []),
          builder: (context, names) {
            final name = g.data?.name ?? 'Group';
            return _TitleRow(
              avatar: Hero(tag: 'avatar-$groupId', child: Avatar(name: name, seed: groupId, size: 40, group: true)),
              name: name,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GroupInfoScreen(groupId: groupId))),
              subtitle: Text(
                (names.data ?? const []).join(', '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: hint),
              ),
            );
          },
        ),
      ),
    );
  }

  static Future<List<String>> _names(AppServices s, List<String> ids) async {
    final out = <String>[];
    for (final id in ids) {
      if (id == s.myId) {
        out.add(tr('Aap', 'You'));
        continue;
      }
      final c = await s.db.contact(id);
      out.add((c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? '…'));
    }
    return out;
  }
}

class _TitleRow extends StatelessWidget {
  final Widget avatar;
  final String name;
  final Widget subtitle;
  final VoidCallback onTap;
  const _TitleRow({required this.avatar, required this.name, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            avatar,
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                subtitle,
              ]),
            ),
          ]),
        ),
      );
}

// =====================================================================
// bubbles
// =====================================================================

/// Drag a bubble sideways to reply to it.
class _SwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback? onReply;
  const _SwipeToReply({super.key, required this.child, this.onReply});

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  double _dx = 0;
  static const _trigger = 64.0;

  @override
  Widget build(BuildContext context) {
    if (widget.onReply == null) return widget.child;
    return GestureDetector(
      onHorizontalDragUpdate: (d) => setState(() => _dx = (_dx + d.delta.dx).clamp(0, 90)),
      onHorizontalDragEnd: (_) {
        if (_dx >= _trigger) {
          HapticFeedback.lightImpact();
          widget.onReply!();
        }
        setState(() => _dx = 0);
      },
      child: Stack(alignment: Alignment.centerLeft, children: [
        Opacity(
          opacity: (_dx / _trigger).clamp(0, 1),
          child: const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.reply_rounded, size: 22)),
        ),
        AnimatedContainer(
          duration: Duration(milliseconds: _dx == 0 ? 180 : 0),
          transform: Matrix4.translationValues(_dx, 0, 0),
          child: widget.child,
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  final Message m;
  final bool tail;
  final bool group;
  final String? sender;
  final Message? quoted;
  final String? quotedAuthor;
  final List<Reaction> reactions;
  final VoidCallback onLongPress;
  const _Bubble({
    required this.m,
    required this.tail,
    required this.group,
    required this.sender,
    required this.quoted,
    required this.quotedAuthor,
    required this.reactions,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    final me = m.fromMe;
    final bg = me ? c.outgoing : c.incoming;
    final fg = me ? c.outgoingText : c.incomingText;
    const r = Radius.circular(18);
    const small = Radius.circular(5);
    final radius = BorderRadius.only(
      topLeft: !me && tail ? small : r,
      topRight: me && tail ? small : r,
      bottomLeft: r,
      bottomRight: r,
    );
    final maxW = MediaQuery.sizeOf(context).width * 0.78;

    final meta = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(bubbleTime(m.ts), style: TextStyle(fontSize: 11, color: c.meta)),
      if (me) ...[const SizedBox(width: 3), StatusTicks(status: m.status, color: c.meta, size: 15)],
    ]);
    // Measured, not spaces: spaces at a line end collapse and would let the
    // text run under the time.
    final timePainter = TextPainter(
      text: TextSpan(text: bubbleTime(m.ts), style: const TextStyle(fontSize: 11)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final metaWidth = timePainter.width + (me ? 18 : 0) + 8;
    timePainter.dispose();

    Widget textWithMeta(String text, {FontStyle? style, Color? color}) => Stack(children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: text),
              WidgetSpan(child: SizedBox(width: metaWidth, height: 10)),
            ]),
            style: TextStyle(fontSize: 15.5, height: 1.3, color: color ?? fg, fontStyle: style),
          ),
          Positioned(right: 0, bottom: 0, child: meta),
        ]);

    final media = (m.kind == 'voice' || m.kind == 'image') ? MediaRef.tryParse(m.body) : null;
    Widget content;
    var pad = const EdgeInsets.fromLTRB(12, 7, 10, 6);
    switch (m.kind) {
      case 'deleted':
        content = Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.block_rounded, size: 16, color: c.meta),
          const SizedBox(width: 6),
          Flexible(child: textWithMeta(me ? tr('Aap ne ye message delete kar diya', 'You deleted this message') : tr('Ye message delete kar diya gaya', 'This message was deleted'), style: FontStyle.italic, color: c.meta)),
        ]);
      case 'voice' when media != null:
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          VoiceNote(media: media, color: me ? Brand.crimson : Brand.charcoal.withValues(alpha: 0.8), meta: c.meta),
          meta,
        ]);
        pad = const EdgeInsets.fromLTRB(6, 6, 10, 6);
      case 'image' when media != null:
        pad = const EdgeInsets.all(4);
        content = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Stack(children: [
            EncryptedImage(media: media, radius: BorderRadius.circular(14)),
            if (media.caption.isEmpty)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(10)),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: Colors.white),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(bubbleTime(m.ts), style: const TextStyle(fontSize: 11, color: Colors.white)),
                      if (me) ...[const SizedBox(width: 3), StatusTicks(status: m.status, color: Colors.white, size: 15)],
                    ]),
                  ),
                ),
              ),
          ]),
          if (media.caption.isNotEmpty)
            Padding(padding: const EdgeInsets.fromLTRB(8, 6, 6, 2), child: textWithMeta(media.caption)),
        ]);
      default:
        content = textWithMeta(m.body);
    }

    final bubble = DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Padding(
        padding: pad,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (sender != null)
            Padding(
              padding: EdgeInsets.only(bottom: 2, left: pad.left < 8 ? 8 : 0, top: pad.top < 6 ? 4 : 0),
              child: Text(sender!,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: senderColor(m.senderId ?? ''))),
            ),
          if (quoted != null) _Quote(m: quoted!, author: quotedAuthor ?? '', me: me),
          content,
        ]),
      ),
    );

    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        onSecondaryTap: onLongPress, // right-click on desktop and web
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: Column(
            crossAxisAlignment: me ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              bubble,
              if (reactions.isNotEmpty) _ReactionChips(reactions: reactions),
            ],
          ),
        ),
      ),
    );
  }
}

/// A stable colour per group member, for their name above their messages.
Color senderColor(String id) {
  const palette = [Color(0xFFD9480F), Color(0xFF1971C2), Color(0xFF2F9E44), Color(0xFF9C36B5), Color(0xFFC2255C), Color(0xFF0C8599)];
  return palette[id.hashCode.abs() % palette.length];
}

class _Quote extends StatelessWidget {
  final Message m;
  final String author;
  final bool me;
  const _Quote({required this.m, required this.author, required this.me});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    final accent = m.fromMe ? Brand.crimson : senderColor(m.senderId ?? m.chatId);
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: accent, width: 3.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(author, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: accent)),
        Text(AppDb.previewOf(m), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.meta)),
      ]),
    );
  }
}

class _ReactionChips extends StatelessWidget {
  final List<Reaction> reactions;
  const _ReactionChips({required this.reactions});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    final counts = <String, int>{};
    for (final r in reactions) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
    }
    return Transform.translate(
      offset: const Offset(0, -4),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: c.incoming,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 1.5),
        ),
        child: Text(
          counts.entries.map((e) => e.value > 1 ? '${e.key}${e.value}' : e.key).join(' '),
          style: const TextStyle(fontSize: 13),
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final String label;
  const _DayChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(color: c.incoming, borderRadius: BorderRadius.circular(10)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.meta)),
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    return Center(
      child: Container(
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: c.incoming, borderRadius: BorderRadius.circular(16)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_rounded, size: 18, color: Brand.mint),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              tr('Messages end-to-end encrypted hain.\nSalam bhej kar baat shuru karein 👋', 'Messages are end-to-end encrypted.\nSay salam to start 👋'),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.meta, height: 1.4),
            ),
          ),
        ]),
      ),
    );
  }
}

void openSecurity(BuildContext context, String peerId) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => SecurityScreen(peerId: peerId)));
}

/// Shown once at the top of every conversation.
class _E2EBanner extends StatelessWidget {
  final VoidCallback? onTap;
  const _E2EBanner({this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    final warm = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2A2418) : const Color(0xFFFFF4D6);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 4),
      child: Material(
        color: warm,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text.rich(
              TextSpan(children: [
                const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.lock_rounded, size: 14)),
                ),
                TextSpan(
                  text: tr('Messages end-to-end encrypted hain. Is chat ke bahar koi, Naaksu bhi, inhein parh ya sun '
                      'nahi sakta. ', 'Messages are end-to-end encrypted. Nobody outside this chat, not even Naaksu, can read or listen to them. '),
                ),
                if (onTap != null) TextSpan(text: tr('Tap karein', 'Tap to learn more'), style: TextStyle(fontWeight: FontWeight.w600, color: c.meta)),
              ]),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.35, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A centred notice: security code changed, group events, or a message that
/// failed to decrypt.
class _Notice extends StatelessWidget {
  final Message m;
  final VoidCallback? onTap;
  const _Notice({super.key, required this.m, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    final failed = m.kind == 'undecryptable';
    final security = m.body.startsWith('Security code');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 32),
      child: Center(
        child: Material(
          color: c.incoming,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: security || failed ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(failed ? Icons.lock_clock_rounded : (security ? Icons.security_rounded : Icons.info_outline_rounded),
                    size: 15, color: c.meta),
                const SizedBox(width: 6),
                Flexible(child: Text(L10n.known(m.body), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: c.meta))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// input
// =====================================================================

class _ReplyPreview extends StatelessWidget {
  final Message m;
  final String author;
  final VoidCallback onClose;
  const _ReplyPreview({required this.m, required this.author, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: c.inputBar,
        borderRadius: BorderRadius.circular(14),
        border: const Border(left: BorderSide(color: Brand.crimson, width: 4)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(author, style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.crimson, fontSize: 13)),
            Text(AppDb.previewOf(m), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.meta)),
          ]),
        ),
        IconButton(icon: const Icon(Icons.close_rounded), onPressed: onClose),
      ]),
    );
  }
}

class _RecordingBar extends StatelessWidget {
  final Duration elapsed;
  final VoidCallback onCancel;
  final VoidCallback onSend;
  const _RecordingBar({required this.elapsed, required this.onCancel, required this.onSend});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Row(children: [
          Expanded(
            child: Container(
              height: 50,
              decoration: BoxDecoration(color: c.inputBar, borderRadius: BorderRadius.circular(26)),
              child: Row(children: [
                IconButton(
                  tooltip: tr('Rehne dein', 'Cancel'),
                  icon: const Icon(Icons.delete_outline_rounded, color: Brand.crimson),
                  onPressed: onCancel,
                ),
                const _BlinkDot(),
                const SizedBox(width: 8),
                Text(formatDuration(elapsed), style: const TextStyle(fontSize: 16, fontFeatures: [FontFeature.tabularFigures()])),
                const SizedBox(width: 12),
                Expanded(child: Text(tr('Recording ho rahi hai…', 'Recording…'), style: TextStyle(color: c.meta))),
              ]),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 50,
            height: 50,
            child: FloatingActionButton(heroTag: null, elevation: 0, onPressed: onSend, child: const Icon(Icons.send_rounded)),
          ),
        ]),
      ),
    );
  }
}

class _BlinkDot extends StatefulWidget {
  const _BlinkDot();

  @override
  State<_BlinkDot> createState() => _BlinkDotState();
}

class _BlinkDotState extends State<_BlinkDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _c,
        child: const Icon(Icons.fiber_manual_record_rounded, color: Brand.crimson, size: 14),
      );
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focus;
  final bool hasText;
  final VoidCallback onSend;
  final VoidCallback onMic;
  final VoidCallback onPhoto;
  final VoidCallback onTyping;
  const _InputBar({
    required this.controller,
    required this.focus,
    required this.hasText,
    required this.onSend,
    required this.onMic,
    required this.onPhoto,
    required this.onTyping,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    final hint = Theme.of(context).hintColor;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: c.inputBar, borderRadius: BorderRadius.circular(26)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                IconButton(icon: Icon(Icons.emoji_emotions_outlined, color: hint), onPressed: () => focus.requestFocus()),
                Expanded(
                  child: CallbackShortcuts(
                    // Desktop: Enter sends, Shift+Enter adds a new line.
                    bindings: {const SingleActivator(LogicalKeyboardKey.enter): onSend},
                    child: TextField(
                      controller: controller,
                      focusNode: focus,
                      minLines: 1,
                      maxLines: 6,
                      textCapitalization: TextCapitalization.sentences,
                      keyboardType: TextInputType.multiline,
                      onChanged: (_) => onTyping(),
                      decoration: const InputDecoration(
                        hintText: 'Message',
                        filled: false,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                ),
                IconButton(tooltip: 'Photo', icon: Icon(Icons.image_outlined, color: hint), onPressed: onPhoto),
              ]),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 50,
            height: 50,
            child: FloatingActionButton(
              heroTag: null,
              elevation: 0,
              tooltip: hasText ? 'Send' : 'Voice note',
              onPressed: hasText ? onSend : onMic,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                child: Icon(hasText ? Icons.send_rounded : Icons.mic_rounded, key: ValueKey(hasText)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _PhotoPreview extends StatefulWidget {
  final Uint8List bytes;
  const _PhotoPreview({required this.bytes});

  @override
  State<_PhotoPreview> createState() => _PhotoPreviewState();
}

class _PhotoPreviewState extends State<_PhotoPreview> {
  final _caption = TextEditingController();

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        contentPadding: const EdgeInsets.all(12),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 360), child: Image.memory(widget.bytes)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _caption,
            autofocus: true,
            decoration: InputDecoration(hintText: tr('Caption likhein (zaroori nahi)', 'Add a caption (optional)')),
            onSubmitted: (_) => Navigator.pop(context, _caption.text.trim()),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Rehne dein', 'Cancel'))),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, _caption.text.trim()),
            icon: const Icon(Icons.send_rounded),
            label: Text(tr('Bhejein', 'Send')),
          ),
        ],
      );
}
