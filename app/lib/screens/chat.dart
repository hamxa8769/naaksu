import 'dart:math';
import 'dart:async';

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/hold_button.dart';
import '../widgets/companion.dart';
import 'package:record/record.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/group_rules.dart';
import '../data/rich.dart';
import '../widgets/rich_widgets.dart';
import '../widgets/naaksu_stickers.dart';
import 'package:geolocator/geolocator.dart';
import '../data/media.dart';
import '../data/session.dart';
import '../data/sync.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../data/scam.dart';
import '../widgets/confetti.dart';
import '../widgets/emoji_panel.dart';
import '../widgets/event_card.dart';
import '../widgets/text_format.dart';
import '../widgets/view_once.dart';
import '../widgets/media_picker.dart';
import '../widgets/reaction_bar.dart';
import '../widgets/chat_pane.dart';
import '../widgets/media_viewer.dart';
import '../widgets/media_widgets.dart';
import '../widgets/read_path_io.dart' if (dart.library.js_interop) '../widgets/read_path_web.dart';
import 'forward.dart';
import 'group.dart';
import 'security.dart';
import '../l10n.dart';
import '../data/db_chats.dart';
import '../data/prefs.dart';
import 'chat_list.dart' show askMute, isMuted, openChat;
import 'chat_settings.dart';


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
  late Stream<Chat?> _chat;
  bool _hasText = false;
  // Not setState: scrolling must not rebuild the whole chat.
  final _showJump = ValueNotifier(false);
  final _newBelow = ValueNotifier(0); // messages that came in while scrolled up
  String? _newestSeen; // newest message id when the list was last at the bottom
  int _unreadAtOpen = 0;
  bool _ready = false;
  Message? _replyTo;

  // Messages chosen with a long press (WhatsApp style), and the one being edited.
  final _selected = <String>{};
  Map<String, Message> _byId = const {};
  Message? _editing;

  // Voice recording.
  final _recorder = AudioRecorder();
  DateTime? _recStart; // recording (also while paused)
  DateTime? _recResumed; // when the current stretch began; null while paused
  Duration _recBefore = Duration.zero; // recorded before the last pause
  bool _recLocked = false; // hands-free: no need to keep holding
  bool _holding = false; // the finger is on the mic
  Offset _recDrag = Offset.zero; // finger movement while holding the mic
  final _levels = <double>[]; // loudness, 0..1, ten times a second
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _recTick;

  bool get _group => SocialDb.isGroupId(widget.peerId);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _s = Services.of(context);
    _messages = _s.db.watchMessages(widget.peerId, _limit);
    _chat = _s.db.watchChat(widget.peerId);
    _reactions = _s.db.watchReactions(widget.peerId);
    _partySub = _s.db.watchReactions(widget.peerId).listen(_sawReactions);
    if (_group) {
      _tagSub = _s.db.watchTags(widget.peerId).listen((t) => mounted ? setState(() => _tags = t) : null);
    }
    _contacts = _s.db.select(_s.db.contacts).watch().map((l) => {for (final c in l) c.id: c});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // How many were unread when opened: the "unread messages" line goes there.
      final c = await _s.db.chat(widget.peerId);
      if (mounted && (c?.unread ?? 0) > 0) setState(() => _unreadAtOpen = c!.unread);
      if (mounted) await _s.sync.openChat(widget.peerId);
    });
    // A draft left here last time.
    final draft = Prefs.drafts.value[widget.peerId];
    if (draft != null && draft.isNotEmpty) _input.text = draft;
    _input.addListener(() {
      final has = _input.text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
      _checkMention();
    });
    _scroll.addListener(_onScroll);
    _focus.addListener(_focusMoved);
  }

  void _onScroll() {
    // The list is reversed: maxScrollExtent is the oldest message.
    final p = _scroll.position;
    if (p.pixels > p.maxScrollExtent - 600) _loadOlder();
    _showJump.value = p.pixels > 400;
    if (p.pixels < 40) _newBelow.value = 0;
  }

  // ---------------- search in this chat ----------------
  bool _searching = false;
  final _searchFocus = FocusNode();
  String _searchQ = '';
  List<String> _hits = const []; // newest first
  int _hit = 0;
  final _hitKeys = <String, GlobalKey>{};

  Future<void> _runSearch(String q) async {
    _searchQ = q.trim();
    final found = _searchQ.length < 2 ? const <Message>[] : await _s.db.searchMessages(_searchQ, chatId: widget.peerId, limit: 500);
    if (!mounted) return;
    setState(() {
      _hits = [for (final m in found) m.id];
      _hit = 0;
    });
    if (_hits.isNotEmpty) _jumpTo(_hits.first);
  }

  void _stepHit(int by) {
    if (_hits.isEmpty) return;
    setState(() => _hit = (_hit + by).clamp(0, _hits.length - 1));
    _jumpTo(_hits[_hit]);
  }

  void _closeSearch() => setState(() {
        _searching = false;
        _searchQ = '';
        _hits = const [];
      });

  // ---------------- jumping to a quoted message ----------------
  String? _flashId; // the message being pointed out
  bool _flashOn = false;

  /// Scrolls to [id] and makes it glow for a moment (a tap on a quote).
  Future<void> _flashTo(String id) async {
    setState(() {
      _flashId = id;
      _flashOn = false;
    });
    await _jumpTo(id);
    if (!mounted || _flashId != id) return;
    setState(() => _flashOn = true);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (!mounted || _flashId != id) return;
    setState(() => _flashOn = false);
    await Future<void>.delayed(const Duration(milliseconds: 750));
    if (mounted && _flashId == id) setState(() => _flashId = null);
  }

  /// Scrolls to a message: loads older pages if needed, guesses the place,
  /// then settles on the message itself once it is built.
  Future<void> _jumpTo(String id) async {
    for (var tries = 0; tries < 30 && mounted; tries++) {
      final key = _hitKeys[id];
      final ctx = key?.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(ctx, alignment: 0.5, duration: const Duration(milliseconds: 250));
        return;
      }
      final m = await _s.db.messageById(id);
      if (m == null || !mounted) return;
      final newer = await _s.db.countNewer(widget.peerId, m.ts);
      if (newer >= _limit) {
        setState(() {
          _limit = newer + _pageSize;
          _messages = _s.db.watchMessages(widget.peerId, _limit);
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));
      if (!_scroll.hasClients) continue;
      final p = _scroll.position;
      // About 64 pixels a message; move towards it and look again.
      final target = (newer * 64.0).clamp(0.0, p.maxScrollExtent);
      _scroll.jumpTo(target);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  // ---------------- @mentions ----------------
  String? _mentionQuery; // text after "@" being typed, in a group

  void _checkMention() {
    if (!_group) return;
    final sel = _input.selection;
    final upto = sel.isValid && sel.isCollapsed ? _input.text.substring(0, sel.baseOffset) : _input.text;
    final m = RegExp(r'(?:^|\s)@([^\s@]{0,30})$').firstMatch(upto);
    final q = m?.group(1);
    if (q != _mentionQuery) setState(() => _mentionQuery = q);
  }

  void _pickMention(String name) {
    final text = _input.text;
    final sel = _input.selection;
    final cut = sel.isValid && sel.isCollapsed ? sel.baseOffset : text.length;
    final at = text.substring(0, cut).lastIndexOf('@');
    if (at < 0) return;
    final next = '${text.substring(0, at)}@$name ${text.substring(cut)}';
    _input.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: at + name.length + 2));
    setState(() => _mentionQuery = null);
  }

  // ---------------- live typing ----------------
  void _typed() {
    _checkMention();
    _s.sync.notifyTyping(widget.peerId);
    if (!_group) _s.sync.sendLive(widget.peerId, _input.text);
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
    if (_editing == null) Prefs.setDraft(widget.peerId, _input.text); // keep what was being written
    _recTick?.cancel();
    _ampSub?.cancel();
    _tagSub?.cancel();
    _partySub?.cancel();
    _recorder.dispose();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // Confetti, once for each 🎉 that has just come in or gone out.
  String? _partied;
  void _party(Message? m) {
    if (m == null || m.kind != 'text' || m.id == _partied || !m.body.contains('🎉')) return;
    _partied = m.id;
    if (!emojiOnly(m.body) || DateTime.now().millisecondsSinceEpoch - m.ts > 15000) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) throwConfetti(context);
    });
  }

  StreamSubscription<Object?>? _tagSub, _partySub;
  Map<String, String> _tags = const {};
  Set<String>? _parties; // 🎉 reactions of others, so a new one shows
  void _sawReactions(Map<String, List<Reaction>> all) {
    final now = {for (final rs in all.values) for (final r in rs) if (r.emoji == '🎉' && r.userId != _s.myId) '${r.messageId} ${r.userId}'};
    final fresh = _parties != null && now.difference(_parties!).isNotEmpty;
    _parties = now;
    if (fresh && mounted) throwConfetti(context);
  }

  void _toBottom() {
    if (_scroll.hasClients && _scroll.offset > 0) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
    }
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    final editing = _editing;
    if (editing != null) {
      _input.clear();
      setState(() => _editing = null);
      _s.sync.editText(widget.peerId, editing.id, text).then((ok) {
        if (!ok) _toast(tr('Edit ka waqt guzar gaya (15 minute)', 'Too late to edit (15 minutes)'));
      });
      return;
    }
    _input.clear();
    if (!_group) _s.sync.sendLive(widget.peerId, '');
    _s.sync.sendText(widget.peerId, text, replyTo: _replyTo?.id);
    setState(() => _replyTo = null);
    _toBottom();
    _focus.requestFocus();
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  // ---------------- attachments ----------------

  static const maxFile = 48 * 1024 * 1024; // the server's limit
  static bool get _hasCamera =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static String mimeOf(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return const {
          'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp', 'gif': 'image/gif', 'heic': 'image/heic',
          'mp4': 'video/mp4', 'mov': 'video/quicktime', 'm4v': 'video/mp4', 'webm': 'video/webm', '3gp': 'video/3gpp', 'mkv': 'video/x-matroska',
          'pdf': 'application/pdf', 'txt': 'text/plain', 'csv': 'text/csv', 'zip': 'application/zip',
          'doc': 'application/msword', 'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          'xls': 'application/vnd.ms-excel', 'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          'ppt': 'application/vnd.ms-powerpoint', 'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
          'mp3': 'audio/mpeg', 'm4a': 'audio/mp4', 'wav': 'audio/wav', 'ogg': 'audio/ogg', 'apk': 'application/vnd.android.package-archive',
        }[ext] ??
        'application/octet-stream';
  }

  Future<void> _attach() async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(alignment: WrapAlignment.spaceEvenly, spacing: 12, runSpacing: 12, children: [
            for (final (id, icon, color, label) in [
              ('doc', Icons.insert_drive_file_rounded, const Color(0xFF7F66FF), tr('Document', 'Document')),
              if (_hasCamera) ('camera', Icons.photo_camera_rounded, const Color(0xFFFF2E74), tr('Camera', 'Camera')),
              if (_hasCamera) ('record', Icons.videocam_rounded, const Color(0xFFE63946), tr('Video banayein', 'Record video')),
              ('gallery', Icons.photo_library_rounded, const Color(0xFFC861F9), tr('Gallery', 'Gallery')),
              ('location', Icons.location_on_rounded, const Color(0xFF2BB673), tr('Location', 'Location')),
              ('contact', Icons.person_rounded, const Color(0xFF009DE2), tr('Contact', 'Contact')),
              ('poll', Icons.poll_rounded, const Color(0xFFFFB300), tr('Poll', 'Poll')),
              ('event', Icons.event_rounded, const Color(0xFFE64980), tr('Event', 'Event')),
              ('sticker', Icons.emoji_emotions_rounded, const Color(0xFFFF7043), tr('Sticker', 'Sticker')),
              ('schedule', Icons.schedule_send_rounded, const Color(0xFF5C6BC0), tr('Baad mein bhejein', 'Schedule')),
            ])
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pop(ctx, id),
                child: SizedBox(
                  width: 84,
                  child: Column(children: [
                    CircleAvatar(radius: 28, backgroundColor: color, child: Icon(icon, color: Colors.white)),
                    const SizedBox(height: 6),
                    Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
    switch (pick) {
      case 'doc':
        await _pickDocument();
      case 'gallery':
        await _pickGallery();
      case 'camera':
        await _camera(video: false);
      case 'record':
        await _camera(video: true);
      case 'location':
        await _shareLocation();
      case 'contact':
        if (!mounted) return;
        final c = await pickContactToShare(context);
        if (c != null) await _s.sync.sendContact(widget.peerId, c);
      case 'poll':
        if (!mounted) return;
        final p = await createPoll(context);
        if (p != null) await _s.sync.sendPoll(widget.peerId, p);
      case 'event':
        if (!mounted) return;
        final e = await createEvent(context);
        if (e != null) await _s.sync.sendEvent(widget.peerId, e);
      case 'sticker':
        if (!_panel) _togglePanel();
      case 'schedule':
        await _scheduleMessage();
    }
  }

  // Emoji and stickers, shown where the keyboard was.
  bool _panel = false;
  bool _recOnce = false; // this voice note is to be heard once

  void _togglePanel() {
    if (_panel) {
      setState(() => _panel = false);
      _focus.requestFocus();
      return;
    }
    // A computer keeps the cursor in the text; a phone puts its keyboard away.
    if (_hasCamera) _focus.unfocus();
    setState(() => _panel = true);
  }

  void _focusMoved() {
    if (_hasCamera && _focus.hasFocus && _panel) setState(() => _panel = false);
  }

  /// Holding the send button: send it later.
  Future<void> _holdSend() async {
    final text = _input.text.trim();
    if (text.isEmpty || _editing != null) return;
    HapticFeedback.mediumImpact();
    final at = await askWhen(context);
    if (at == null || !mounted) return;
    await _s.sync.schedule(widget.peerId, text, at);
    if (_input.text.trim() == text) _input.clear();
    _toast(tr('Schedule ho gaya: ${fullTime(at.millisecondsSinceEpoch)}', 'Scheduled for ${fullTime(at.millisecondsSinceEpoch)}'));
  }

  Future<void> _scheduleMessage() async {
    final r = await askSchedule(context, initial: _input.text);
    if (r == null) return;
    await _s.sync.schedule(widget.peerId, r.$1, r.$2);
    if (_input.text.trim() == r.$1) _input.clear();
    _toast(tr('Message schedule ho gaya', 'Message scheduled'));
  }

  /// Sends where I am now (asks for permission first).
  Future<void> _shareLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return _toast(tr('Phone ki location band hai', 'Location is turned off on this device'));
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        return _toast(tr('Location ki ijazat nahi mili', 'Location permission was not given'));
      }
      _toast(tr('Location dhoond rahe hain…', 'Finding your location…'));
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Ye location bhejein?', 'Send this location?')),
          content: Text('${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}\n${tr('(taqreeban ${pos.accuracy.round()} meter tak sahi)', '(accurate to about ${pos.accuracy.round()} m)')}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Rehne dein', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Bhejein', 'Send'))),
          ],
        ),
      );
      if (ok == true) await _s.sync.sendLocation(widget.peerId, Place(pos.latitude, pos.longitude));
    } catch (e) {
      _toast(tr('Location nahi mili: $e', 'Could not get the location: $e'));
    }
  }

  Future<void> _pickGallery() async => _review(await pickMedia(context));

  Future<void> _camera({required bool video}) async => _review(await openCamera(context, video: video));

  /// A last look, then each photo or video goes as its own message.
  Future<void> _review(List<Picked> picked) async {
    final ok = [for (final p in picked) if (p.bytes.length <= (p.video ? maxFile : 15 * 1024 * 1024)) p];
    if (ok.length < picked.length) _toast(tr('Photo 15 MB aur video 48 MB tak', 'Photos up to 15 MB, videos up to 48 MB'));
    if (ok.isEmpty || !mounted) return;
    final send = await reviewMedia(context, ok);
    if (send == null || !mounted) return;
    var replyTo = _replyTo?.id;
    setState(() => _replyTo = null);
    for (final (p, caption) in send.items) {
      await _s.sync.sendMedia(widget.peerId, p.video ? 'video' : 'image', p.bytes, p.mime,
          durationMs: p.durationMs, thumb: p.thumb == null ? '' : base64Encode(p.thumb!), caption: caption, replyTo: replyTo, once: send.once);
      replyTo = null;
    }
    _toBottom();
  }

  Future<void> _pickDocument() async {
    final f = await FilePicker.pickFile();
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (bytes.length > maxFile) return _toast(tr('File 48 MB se bari hai', 'The file is larger than 48 MB'));
    if (bytes.isEmpty) return _toast(tr('File khali hai', 'The file is empty'));
    if (!mounted) return;
    final ok = await showDialog<String>(
      context: context,
      builder: (_) => _CaptionDialog(
        withCaption: false,
        preview: FileTile(media: MediaRef(mime: mimeOf(f.name), size: bytes.length, name: f.name), meta: Theme.of(context).hintColor),
      ),
    );
    if (ok == null) return;
    await _s.sync.sendMedia(widget.peerId, 'file', bytes, mimeOf(f.name), name: f.name, replyTo: _replyTo?.id);
    setState(() => _replyTo = null);
    _toBottom();
  }

  /// Opens the viewer on [m], able to swipe through the chat's other photos
  /// and videos that are loaded.
  /// A home-made sticker in the chat: keep it among mine.
  Future<void> _openSticker(Message m) async {
    final photo = Sticker.tryParse(m.body)?.photo;
    if (photo == null) return;
    final add = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          PhotoSticker(media: photo),
          ListTile(
            leading: const Icon(Icons.add_circle_outline_rounded),
            title: Text(tr('Mere stickers mein rakhein', 'Add to my stickers')),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
    if (add != true) return;
    try {
      await saveSticker(_s.db, await _s.sync.media.bytes(photo));
      _toast(tr('Sticker rakh liya', 'Sticker added'));
    } catch (e) {
      _toast(tr('Sticker nahi mila: internet dekhein', 'Could not get the sticker: check the internet'));
    }
  }

  Future<void> _openMedia(Message m, Map<String, Contact> contacts) async {
    if (m.kind == 'sticker') {
      _openSticker(m);
      return;
    }
    final list = _byId.values.where((x) => x.kind == 'image' || x.kind == 'video').toList()..sort((a, b) => a.ts.compareTo(b.ts));
    final items = <(MediaRef, bool, String)>[];
    final shown = <Message>[];
    var start = 0;
    for (final x in list) {
      final ref = MediaRef.tryParse(x.body);
      if (ref == null) continue;
      if (x.id == m.id) start = items.length;
      shown.add(x);
      items.add((ref, x.kind == 'video', '${_authorName(x, contacts)} · ${chatListTime(x.ts)}'));
    }
    if (items.isEmpty) return;
    final guarded = await _s.db.isGuarded(widget.peerId);
    if (!mounted) return;
    openMediaViewer(context, items, start, canSave: !guarded, onAction: (a, i) {
      if (!mounted) return;
      final x = shown[i];
      switch (a) {
        case MediaAction.show:
          _flashTo(x.id);
        case MediaAction.reply:
          setState(() => _replyTo = x);
          _focus.requestFocus();
        case MediaAction.star:
          _s.sync.setStarred([x.id], !(_byId[x.id]?.starred ?? x.starred));
        case MediaAction.pin:
          _more(x, 'pin');
        case MediaAction.react:
          _moreEmoji(x);
        case MediaAction.forward:
          _forward([x]);
        case MediaAction.delete:
          _delete([x]);
      }
    });
  }

  // ---------------- voice ----------------

  Duration get _recElapsed => _recBefore + (_recResumed == null ? Duration.zero : DateTime.now().difference(_recResumed!));

  /// Hold the mic to record, or tap it to record hands-free ([locked]).
  Future<void> _startRecording({bool locked = false}) async {
    if (_recStart != null) return;
    try {
      if (!await _recorder.hasPermission()) return _toast(tr('Mic ki ijazat nahi mili', 'No microphone permission'));
      final encoder = kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc;
      final path = await newRecordingPath();
      await _recorder.start(RecordConfig(encoder: encoder, numChannels: 1, bitRate: 32000), path: path);
      // Let go meanwhile (Android was asking about the microphone): not recording.
      if (!locked && !_holding) {
        await _recorder.cancel();
        return _toast(tr('Mic ko daba kar rakhein aur bolein', 'Hold the mic and speak'));
      }
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      _levels.clear();
      setState(() {
        _recStart = _recResumed = DateTime.now();
        _recBefore = Duration.zero;
        _recLocked = locked;
        _recDrag = Offset.zero;
      });
      _ampSub = _recorder.onAmplitudeChanged(const Duration(milliseconds: 100)).listen((a) {
        if (_recResumed == null) return;
        // dBFS: about -50 is silence, 0 is as loud as it gets.
        _levels.add(((a.current + 50) / 50).clamp(0.0, 1.0));
      });
      _recTick = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted) setState(() {});
        if (_recResumed != null) _s.sync.notifyTyping(widget.peerId, status: 'recording');
      });
    } catch (e) {
      _toast(tr('Recording shuru nahi ho saki (mic nahi mila?)', 'Could not start recording (no microphone?)'));
    }
  }

  Future<void> _pauseRecording() async {
    if (_recStart == null) return;
    if (_recResumed != null) {
      await _recorder.pause();
      setState(() {
        _recBefore = _recElapsed;
        _recResumed = null;
      });
    } else {
      await _recorder.resume();
      setState(() => _recResumed = DateTime.now());
    }
  }

  void _holdMoved(Offset delta) {
    if (_recStart == null || _recLocked) return;
    setState(() => _recDrag = delta);
    if (delta.dy < -70) {
      HapticFeedback.selectionClick();
      setState(() => _recLocked = true);
    } else if (delta.dx < -120) {
      _stopRecording(send: false);
    }
  }

  void _holdEnded() {
    _holding = false;
    if (_recStart != null && !_recLocked) _stopRecording(send: true);
  }

  /// 48 bars from the loudness samples, one letter each (a quiet, z loud).
  static String _waveOf(List<double> levels) {
    if (levels.isEmpty) return '';
    const bars = 48;
    final out = StringBuffer();
    for (var i = 0; i < bars; i++) {
      final from = i * levels.length ~/ bars, to = ((i + 1) * levels.length ~/ bars).clamp(from + 1, levels.length);
      var peak = 0.0;
      for (var j = from; j < to && j < levels.length; j++) {
        if (levels[j] > peak) peak = levels[j];
      }
      out.writeCharCode(97 + (peak * 25).round());
    }
    return out.toString();
  }

  Future<void> _stopRecording({required bool send}) async {
    final started = _recStart;
    final ms = _recElapsed.inMilliseconds;
    final once = _recOnce;
    _recTick?.cancel();
    await _ampSub?.cancel();
    _ampSub = null;
    setState(() {
      _recStart = _recResumed = null;
      _recLocked = _recOnce = false;
      _recDrag = Offset.zero;
    });
    if (started == null) return;
    if (!send) {
      HapticFeedback.lightImpact();
      await _recorder.cancel();
      _s.sync.notifyTyping(widget.peerId, status: 'stop');
      return;
    }
    final path = await _recorder.stop();
    if (path == null || ms < 700) return _toast(tr('Bohat chhota tha, bheja nahi', 'Too short, not sent'));
    final bytes = await readRecording(path);
    await _s.sync.sendMedia(
      widget.peerId,
      'voice',
      bytes,
      kIsWeb ? 'audio/webm' : 'audio/mp4',
      durationMs: ms,
      wave: _waveOf(_levels),
      replyTo: _replyTo?.id,
      once: once,
    );
    setState(() => _replyTo = null);
    _toBottom();
  }

  // ---------------- build ----------------

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'chat');
    final selecting = _selected.isNotEmpty;
    return PopScope(
      canPop: !selecting && _editing == null && !_panel,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_panel) return setState(() => _panel = false);
        _clearModes();
      },
      child: Scaffold(
      appBar: selecting
          ? PreferredSize(preferredSize: const Size.fromHeight(64), child: _selectionBar())
          : _searching
              ? _SearchBar(
                  focus: _searchFocus,
                  count: _hits.length,
                  index: _hit,
                  searched: _searchQ.length >= 2,
                  onChanged: _runSearch,
                  onOlder: () => _stepHit(1),
                  onNewer: () => _stepHit(-1),
                  onClose: _closeSearch,
                )
              : _ChatAppBar(
                  peerId: widget.peerId,
                  onSearch: () {
                    setState(() => _searching = true);
                    // The closing menu gives focus back to the message box;
                    // take it for the search field once it has.
                    Future<void>.delayed(const Duration(milliseconds: 200), () {
                      if (mounted && _searching) _searchFocus.requestFocus();
                    });
                  },
                ),
      body: StreamBuilder<Chat?>(
        stream: _chat,
        builder: (context, chatSnap) => ChatWallpaper(
        color: wallpaperColor(chatSnap.data?.wallpaper ?? ''),
        child: StreamBuilder<Map<String, Contact>>(
          stream: _contacts,
          builder: (context, contactsSnap) {
            final contacts = contactsSnap.data ?? const {};
            return Column(children: [
              if (!_group) _StrangerBanner(peerId: widget.peerId),
              _PinnedBanner(chatId: widget.peerId, author: (m) => _authorName(m, contacts), onUnpin: () => _s.sync.pin(widget.peerId, null)),
              Expanded(
                child: Stack(key: _listArea, children: [
                  StreamBuilder<List<Message>>(
                    stream: _messages,
                    builder: (context, snap) {
                      final msgs = snap.data ?? const <Message>[];
                      _loadedCount = msgs.length;
                      if (snap.hasData && msgs.isEmpty) return const _EmptyChat();
                      final byId = _byId = {for (final m in msgs) m.id: m};
                      _party(msgs.isEmpty ? null : msgs.first);
                      // Count what arrived below while scrolled up (for the jump button).
                      if (msgs.isNotEmpty) {
                        if (!_showJump.value || _newestSeen == null) {
                          _newestSeen = msgs.first.id;
                        } else if (msgs.first.id != _newestSeen) {
                          final at = msgs.indexWhere((m) => m.id == _newestSeen);
                          final fresh = at < 0 ? 0 : msgs.take(at).where((m) => !m.fromMe).length;
                          if (fresh != _newBelow.value) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _newBelow.value = fresh : null);
                        }
                      }
                      return StreamBuilder<Map<String, List<Reaction>>>(
                        stream: _reactions,
                        // A tap on the empty space around messages ends choosing
                        // (and closes the reactions strip); taps on messages still pick them.
                        builder: (context, rs) => GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: _selected.isEmpty ? null : () => setState(_selected.clear),
                          child: ListView.builder(
                          controller: _scroll,
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                          itemCount: msgs.length,
                          // A new message moves the others by one: they keep their place and state.
                          findChildIndexCallback: (key) {
                            final at = msgs.indexWhere((m) => m.id == (key as ValueKey<String>).value);
                            return at < 0 ? null : at;
                          },
                          itemBuilder: (context, i) =>
                              KeyedSubtree(key: ValueKey(msgs[i].id), child: _buildItem(msgs, i, byId, rs.data ?? const {}, contacts)),
                        ),
                        ),
                      );
                    },
                  ),
                  if (_selected.length == 1 && _byId[_selected.first] != null && _byId[_selected.first]!.kind != 'call')
                    Positioned.fill(
                      child: ReactionBar(
                        key: ValueKey('react ${_selected.first}'),
                        message: _rowKey(_selected.first),
                        area: _listArea,
                        scroll: _scroll,
                        mine: _byId[_selected.first]!.fromMe,
                        onPick: (e) => _react(_byId[_selected.first]!, e),
                        onMore: () => _moreEmoji(_byId[_selected.first]!),
                      ),
                    ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: ListenableBuilder(
                      listenable: Listenable.merge([_showJump, _newBelow]),
                      builder: (context, _) => AnimatedScale(
                      scale: _showJump.value ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: Badge(
                        isLabelVisible: _newBelow.value > 0,
                        label: Text('${_newBelow.value}'),
                        backgroundColor: Brand.mint,
                        child: FloatingActionButton.small(
                          heroTag: null,
                          onPressed: () {
                            _newBelow.value = 0;
                            _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
                          },
                          child: const Icon(Icons.keyboard_double_arrow_down_rounded),
                        ),
                      ),
                    ),
                    ),
                  ),
                ]),
              ),
              if (!_group)
                ValueListenableBuilder(
                  valueListenable: _s.sync.live,
                  builder: (context, live, _) => AnimatedSize(
                    duration: const Duration(milliseconds: 150),
                    child: live[widget.peerId] == null
                        ? _LiveInvite(peerId: widget.peerId)
                        : Padding(padding: const EdgeInsets.fromLTRB(10, 2, 60, 6), child: _LiveBubble(text: live[widget.peerId]!)),
                  ),
                ),
              if (_editing != null)
                _ReplyPreview(
                  m: _editing!,
                  author: tr('Message edit karein', 'Edit message'),
                  onClose: () {
                    _input.clear();
                    setState(() => _editing = null);
                  },
                )
              else if (_replyTo != null)
                _ReplyPreview(
                  m: _replyTo!,
                  author: _authorName(_replyTo!, contacts),
                  onClose: () => setState(() => _replyTo = null),
                ),
                if (_group && _mentionQuery != null) _MentionBar(groupId: widget.peerId, query: _mentionQuery!, onPick: _pickMention),
                _GroupGate(
                  groupId: _group ? widget.peerId : null,
                  child: _InputBar(
                  recording: _recStart == null
                      ? null
                      : _RecordingPanel(
                          elapsed: _recElapsed,
                          levels: _levels,
                          locked: _recLocked,
                          paused: _recResumed == null,
                          drag: _recDrag.dx,
                          onCancel: () => _stopRecording(send: false),
                          onPause: _pauseRecording,
                          once: _recOnce,
                          onOnce: () => setState(() => _recOnce = !_recOnce),
                        ),
                  onMicHold: () {
                    _holding = true;
                    _startRecording();
                  },
                  onSendHold: _holdSend,
                  onMicMove: _holdMoved,
                  onMicRelease: _holdEnded,
                  onRecordedSend: () => _stopRecording(send: true),
                  controller: _input,
                  focus: _focus,
                  hasText: _hasText,
                  onSend: _send,
                  onMic: () => _startRecording(locked: true),
                  onAttach: _attach,
                  onCamera: _hasCamera ? () => _camera(video: false) : _pickGallery,
                  onTyping: _typed,
                  onSticker: _togglePanel,
                  panelOpen: _panel,
                ),
                ),
                if (_panel) EmojiPanel(controller: _input, onChanged: _typed, onSticker: (st) => _s.sync.sendSticker(widget.peerId, st),
                    onPhotoSticker: (b) => _s.sync.sendMedia(widget.peerId, 'sticker', b, 'image/png', name: MediaRef.stickerName)),
            ]);
          },
        ),
      ),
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
      final picked = _selected.contains(m.id);
      final onReply = m.kind == 'deleted' || m.kind == 'call' || _selected.isNotEmpty
          ? null
          : () {
              setState(() => _replyTo = m);
              _focus.requestFocus(); // straight to typing, like WhatsApp
            };
      final bubble = _SwipeToReply(
        key: _rowKey(m.id),
        onReply: onReply,
        child: _Bubble(
          onReply: onReply,
          key: _searchQ.isEmpty && m.id != _flashId ? null : (_hitKeys[m.id] ??= GlobalKey()),
          onQuoteTap: quoted == null || _selected.isNotEmpty ? null : () => _flashTo(quoted.id),
          highlight: _searchQ.length >= 2 ? _searchQ : null,
          current: _hits.isNotEmpty && _hits[_hit] == m.id,
          m: m,
          tail: firstInRun,
          group: _group,
          sender: _group && !m.fromMe && firstInRun ? _authorName(m, contacts) : null,
          senderTag: _tags[m.senderId] ?? '',
          quoted: quoted,
          quotedAuthor: quoted == null ? null : _authorName(quoted, contacts),
          reactions: reactions[m.id] ?? const [],
          onLongPress: () => _toggle(m),
          onTap: _selected.isEmpty ? null : () => _toggle(m),
          onReactions: () => _showReactions(m, reactions[m.id] ?? const [], contacts),
          onOpenMedia: () => _openMedia(m, contacts),
        ),
      );
      final tint = picked
          ? Brand.crimson.withValues(alpha: 0.14)
          : (m.id == _flashId && _flashOn ? Brand.mint.withValues(alpha: 0.28) : Colors.transparent);
      item = m.id == _flashId
          ? AnimatedContainer(duration: Duration(milliseconds: _flashOn ? 200 : 700), color: tint, child: bubble)
          : ColoredBox(color: tint, child: bubble);
    }
    // The "unread messages" line, above the oldest one that was unread on opening.
    final unreadLine = _unreadAtOpen > 0 && i == min(_unreadAtOpen, msgs.length) - 1 ? _UnreadLine(count: _unreadAtOpen) : null;
    if (!newDay) {
      final spaced = Padding(padding: EdgeInsets.only(top: firstInRun ? 8 : 2), child: item);
      return unreadLine == null ? spaced : Column(children: [unreadLine, spaced]);
    }
    return Column(children: [
      // The very top of the conversation says it is encrypted, as a reminder.
      if (older == null) _E2EBanner(onTap: _group ? null : () => openSecurity(context, widget.peerId)),
      _DayChip(label: dayLabel(d)),
      ?unreadLine,
      item,
    ]);
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  // ---------------- choosing messages ----------------

  // Where each message is on screen, so the reactions can sit right by it.
  final _listArea = GlobalKey();
  final _rowKeys = <String, GlobalKey>{};
  GlobalKey _rowKey(String id) => _rowKeys[id] ??= GlobalKey();

  void _toggle(Message m) {
    if (m.kind == 'deleted' && _selected.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _selected.contains(m.id) ? _selected.remove(m.id) : _selected.add(m.id));
  }

  void _clearModes() => setState(() {
        _selected.clear();
        if (_editing != null) _input.clear();
        _editing = null;
      });

  List<Message> get _picked => [for (final id in _selected) ?_byId[id]]..sort((a, b) => a.ts.compareTo(b.ts));

  void _react(Message m, String emoji) {
    _s.sync.react(widget.peerId, m.id, emoji);
    if (emoji == '🎉') throwConfetti(context);
    setState(_selected.clear);
  }

  Future<void> _moreEmoji(Message m) async {
    final e = await pickReaction(context);
    if (e != null) _react(m, e);
  }

  /// Who reacted with what. Tapping your own reaction takes it back.
  void _showReactions(Message m, List<Reaction> rs, Map<String, Contact> contacts) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(tr('${rs.length} reactions', '${rs.length} reactions'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          for (final r in rs)
            ListTile(
              leading: Avatar(name: _nameOf(r.userId, contacts), seed: r.userId, size: 40, photo: contacts[r.userId]?.photo ?? ''),
              title: Text(r.userId == _s.myId ? tr('Aap', 'You') : _nameOf(r.userId, contacts)),
              subtitle: r.userId == _s.myId ? Text(tr('Hatane ke liye tap karein', 'Tap to remove')) : null,
              trailing: EmojiView(r.emoji),
              onTap: r.userId == _s.myId
                  ? () {
                      _s.sync.react(widget.peerId, m.id, '');
                      Navigator.pop(ctx);
                    }
                  : null,
            ),
        ]),
      ),
    );
  }

  String _nameOf(String id, Map<String, Contact> contacts) {
    final c = contacts[id];
    return (c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? '');
  }

  bool _editable(Message m) =>
      m.fromMe &&
      (m.kind == 'text' || m.kind == 'image' || m.kind == 'video') &&
      DateTime.now().millisecondsSinceEpoch - m.ts < SocialDb.editWindow.inMilliseconds;

  Widget _selectionBar() {
    final msgs = _picked;
    final one = msgs.length == 1 ? msgs.first : null;
    final live = msgs.where((m) => m.kind != 'deleted' && m.kind != 'call').toList();
    final allStarred = live.isNotEmpty && live.every((m) => m.starred);
    final texts = [
      for (final m in live)
        if (m.kind == 'text') m.body else if (MediaRef.tryParse(m.body)?.caption.isNotEmpty ?? false) MediaRef.tryParse(m.body)!.caption,
    ];
    return AppBar(
      toolbarHeight: 64,
      leading: IconButton(tooltip: tr('Band karein', 'Close'), icon: const Icon(Icons.close_rounded), onPressed: _clearModes),
      title: Text('${msgs.length}'),
      actions: [
        if (one != null && live.isNotEmpty)
          IconButton(
            tooltip: tr('Jawab dein', 'Reply'),
            icon: const Icon(Icons.reply_rounded),
            onPressed: () {
              setState(() {
                _replyTo = one;
                _selected.clear();
              });
              _focus.requestFocus();
            },
          ),
        if (live.isNotEmpty && live.every((m) => m.kind != 'once'))
          IconButton(
            tooltip: allStarred ? tr('Star hatayein', 'Unstar') : tr('Star karein', 'Star'),
            icon: Icon(allStarred ? Icons.star_border_rounded : Icons.star_rounded),
            onPressed: () {
              _s.sync.setStarred(live.map((m) => m.id), !allStarred);
              setState(_selected.clear);
            },
          ),
        if (texts.isNotEmpty)
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: texts.join('\n')));
              setState(_selected.clear);
              _toast(tr('Copy ho gaya', 'Copied'));
            },
          ),
        if (live.isNotEmpty && live.every((m) => m.kind != 'once'))
          IconButton(
            tooltip: 'Forward',
            icon: const Icon(Icons.shortcut_rounded),
            onPressed: () => _forward(live),
          ),
        IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline_rounded), onPressed: () => _delete(msgs)),
        if (one != null && live.isNotEmpty)
          PopupMenuButton<String>(
            onSelected: (v) => _more(one, v),
            itemBuilder: (_) => [
              if (_editable(one)) PopupMenuItem(value: 'edit', child: Text(tr('Edit karein', 'Edit'))),
              PopupMenuItem(value: 'pin', child: Text(tr('Pin karein', 'Pin'))),
              PopupMenuItem(value: 'remind', child: Text(tr('Yaad dilayein', 'Remind me'))),
              if (one.fromMe) const PopupMenuItem(value: 'info', child: Text('Info')),
              if (_group && !one.fromMe && one.senderId != null)
                PopupMenuItem(value: 'dm', child: Text(tr('Bhejne wale ko message', 'Message the sender'))),
            ],
          ),
      ],
    );
  }

  Future<void> _forward(List<Message> msgs) async {
    final targets = await pickForwardTargets(context);
    if (targets == null || targets.isEmpty) return;
    await _s.sync.forward(msgs, targets);
    if (!mounted) return;
    setState(_selected.clear);
    _toast(tr('Forward ho gaya', 'Forwarded'));
  }

  Future<void> _delete(List<Message> msgs) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final recent = msgs.isNotEmpty &&
        msgs.every((m) => m.fromMe && m.kind != 'deleted' && m.kind != 'call' && now - m.ts < const Duration(hours: 48).inMilliseconds);
    final allowed = await _s.db.mayDeleteForAll(widget.peerId, _s.myId);
    final forAll = recent && allowed;
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(msgs.length == 1 ? tr('Message delete karein?', 'Delete message?') : tr('${msgs.length} messages delete karein?', 'Delete ${msgs.length} messages?')),
        content: !recent
            ? null
            : Text(allowed
                ? tr('Ho sakta hai "sab ke liye" ke baad bhi message kisi ke phone par reh jaye.', 'After "for everyone", the message may still remain on someone\'s phone.')
                : tr('Is group mein sirf admin sab ke liye mita sakte hain.', 'In this group only admins can delete for everyone.')),
        actionsOverflowDirection: VerticalDirection.up,
        actionsOverflowButtonSpacing: 4,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Rehne dein', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, 'me'), child: Text(tr('Sirf mere liye delete', 'Delete for me'))),
          if (forAll)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'all'),
              child: Text(tr('Sab ke liye delete', 'Delete for everyone'), style: const TextStyle(color: Brand.crimson)),
            ),
        ],
      ),
    );
    if (choice == null) return;
    for (final m in msgs) {
      if (choice == 'all') {
        await _s.sync.deleteForEveryone(widget.peerId, m.id);
      } else {
        await _s.db.deleteMessage(m.id);
      }
    }
    if (mounted) setState(_selected.clear);
  }

  Future<void> _more(Message m, String action) async {
    switch (action) {
      case 'edit':
        final text = m.kind == 'text' ? m.body : (MediaRef.tryParse(m.body)?.caption ?? '');
        setState(() {
          _selected.clear();
          _replyTo = null;
          _editing = m;
        });
        _input.text = text;
        _input.selection = TextSelection.collapsed(offset: text.length);
        _focus.requestFocus();
      case 'pin':
        final lasts = await showDialog<Duration>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(tr('Kitni der pin rahe?', 'Keep it pinned for')),
            children: [
              for (final (d, l) in [
                (const Duration(hours: 24), tr('24 ghante', '24 hours')),
                (const Duration(days: 7), tr('7 din', '7 days')),
                (const Duration(days: 30), tr('30 din', '30 days')),
              ])
                SimpleDialogOption(onPressed: () => Navigator.pop(ctx, d), child: Text(l)),
            ],
          ),
        );
        if (lasts == null) return;
        await _s.sync.pin(widget.peerId, m.id, lasts: lasts);
        if (mounted) setState(_selected.clear);
      case 'remind':
        final at = await askWhen(context,
            title: tr('Kab yaad dilaun?', 'When should I remind you?'), note: tr('Yaad-dihani sirf aap ko aayegi.', 'Only you get the reminder.'));
        if (at == null) return;
        final who = m.fromMe ? tr('Aap', 'You') : ((await _s.db.contact(m.senderId ?? m.chatId))?.name ?? '');
        await _s.tasks.add('$who: ${AppDb.previewOf(m)}', at, 'none', true);
        if (!mounted) return;
        setState(_selected.clear);
        _toast(tr('Yaad dila dunga: ${fullTime(at.millisecondsSinceEpoch)}', 'I will remind you: ${fullTime(at.millisecondsSinceEpoch)}'));
      case 'dm':
        setState(_selected.clear);
        await openChat(context, m.senderId!);
      case 'info':
        setState(_selected.clear);
        showModalBottomSheet(context: context, builder: (_) => MessageInfoSheet(messageId: m.id));
    }
  }
}

// =====================================================================
// app bar
// =====================================================================

class _ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String peerId;
  final VoidCallback onSearch;
  const _ChatAppBar({required this.peerId, required this.onSearch});

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final group = SocialDb.isGroupId(peerId);
    return AppBar(
      toolbarHeight: 64,
      titleSpacing: ChatPaneScope.maybeOf(context) != null && !ChatPaneScope.isAlone(context) && !Navigator.of(context).canPop() ? 12 : 0,
      // In a small computer window the chat takes the list's place.
      leading: ChatPaneScope.isAlone(context) && !Navigator.of(context).canPop()
          ? BackButton(onPressed: () => ChatPaneScope.read(context)?.value = null)
          : null,
      title: group ? _GroupTitle(groupId: peerId) : _PersonTitle(peerId: peerId),
      actions: [
        IconButton(
          tooltip: 'Video call',
          icon: const Icon(Icons.videocam_outlined),
          onPressed: () => group ? _startGroupCall(context, video: true) : s.calls.start(peerId, video: true),
        ),
        IconButton(
          tooltip: 'Voice call',
          icon: const Icon(Icons.call_outlined),
          onPressed: () => group ? _startGroupCall(context, video: false) : s.calls.start(peerId, video: false),
        ),
        StreamBuilder<Chat?>(
          stream: s.db.watchChat(peerId),
          builder: (context, snap) {
            final c = snap.data;
            return PopupMenuButton<String>(
              tooltip: tr('Aur', 'More'),
              onSelected: (v) async {
                final title = group ? ((await s.db.group(peerId))?.name ?? '') : ((await s.db.contact(peerId))?.name ?? '');
                if (!context.mounted) return;
                switch (v) {
                  case 'info':
                    group
                        ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => GroupInfoScreen(groupId: peerId)))
                        : openSecurity(context, peerId);
                  case 'search':
                    onSearch();
                  case 'support':
                    await sendChatToSupport(context, peerId, title);
                  case 'media':
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatMediaScreen(chatId: peerId, title: title)));
                  case 'mute':
                    if (c != null && isMuted(c)) {
                      await s.db.setMuted([peerId], 0);
                    } else {
                      final until = await askMute(context);
                      if (until != null) await s.db.setMuted([peerId], until);
                    }
                  case 'timer':
                    await askTimer(context, peerId, c?.timer ?? 0);
                  case 'wallpaper':
                    await askWallpaper(context, peerId, c?.wallpaper ?? '');
                  case 'scheduled':
                    await showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (_) => ScheduledSheet(chatId: peerId));
                  case 'export':
                    await exportChat(context, peerId, title);
                  case 'clear':
                    await clearChat(context, peerId);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'info', child: Text(group ? tr('Group info', 'Group info') : tr('Contact info', 'Contact info'))),
                PopupMenuItem(value: 'search', child: Text(tr('Talaash', 'Search'))),
                PopupMenuItem(value: 'media', child: Text(tr('Media, links aur docs', 'Media, links and docs'))),
                PopupMenuItem(value: 'mute', child: Text(c != null && isMuted(c) ? tr('Unmute', 'Unmute notifications') : tr('Mute', 'Mute notifications'))),
                PopupMenuItem(value: 'timer', child: Text(tr('Disappearing messages', 'Disappearing messages'))),
                PopupMenuItem(value: 'wallpaper', child: Text(tr('Wallpaper', 'Wallpaper'))),
                PopupMenuItem(value: 'scheduled', child: Text(tr('Scheduled messages', 'Scheduled messages'))),
                PopupMenuItem(value: 'export', child: Text(tr('Chat export', 'Export chat'))),
                PopupMenuItem(value: 'support', child: Text(tr('Support ko bhejein', 'Send to support'))),
                PopupMenuItem(value: 'clear', child: Text(tr('Chat saaf karein', 'Clear chat'))),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _startGroupCall(BuildContext context, {required bool video}) async {
    final why = await Services.of(context).groupCalls.start(peerId, video: video);
    if (why != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(why), behavior: SnackBarBehavior.floating));
    }
  }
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
              avatar: Hero(tag: 'avatar-$groupId', child: g.data == null ? Avatar(name: name, seed: groupId, size: 40, group: true) : GroupAvatar(group: g.data!, size: 40)),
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

class _SwipeToReplyState extends State<_SwipeToReply> with TickerProviderStateMixin {
  double _dx = 0;
  AnimationController? _back; // slides it back; made only when it is needed

  @override
  void dispose() {
    _back?.dispose();
    super.dispose();
  }

  void _slideBack() {
    final from = _dx;
    final c = _back ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
    c.value = 0;
    void move() => setState(() => _dx = from * (1 - Curves.easeOut.transform(c.value)));
    c.addListener(move);
    c.forward().whenCompleteOrCancel(() => c.removeListener(move));
  }

  static const _trigger = 64.0;

  @override
  Widget build(BuildContext context) {
    if (widget.onReply == null) return widget.child;
    return GestureDetector(
      onHorizontalDragStart: (_) => _back?.stop(),
      onHorizontalDragUpdate: (d) => setState(() => _dx = (_dx + d.delta.dx).clamp(0, 90)),
      onHorizontalDragEnd: (_) {
        if (_dx >= _trigger) {
          HapticFeedback.lightImpact();
          widget.onReply!();
        }
        if (_dx > 0) _slideBack();
      },
      child: Stack(alignment: Alignment.centerLeft, children: [
        Transform.translate(offset: Offset(_dx, 0), child: widget.child),
        if (_dx > 0)
          Positioned(
            left: 8,
            child: Opacity(opacity: (_dx / _trigger).clamp(0, 1), child: const Icon(Icons.reply_rounded, size: 22)),
          ),
      ]),
    );
  }
}

/// [text] with every match of [q] marked, as in a search.
List<InlineSpan> _marked(String text, String? q, bool current) {
  if (q == null || q.isEmpty) return formatted(text, _mentions);
  final low = text.toLowerCase(), lq = q.toLowerCase();
  final out = <InlineSpan>[];
  var at = 0;
  while (true) {
    final i = low.indexOf(lq, at);
    if (i < 0) break;
    if (i > at) out.add(TextSpan(text: text.substring(at, i)));
    out.add(TextSpan(
      text: text.substring(i, i + q.length),
      style: TextStyle(backgroundColor: current ? const Color(0xFFFFC94D) : const Color(0x66FFC94D), fontWeight: FontWeight.w700),
    ));
    at = i + q.length;
  }
  if (at < text.length) out.add(TextSpan(text: text.substring(at)));
  return out;
}

/// "@Name" in a message, in the accent colour.
List<InlineSpan> _mentions(String text) {
  if (!text.contains('@')) return [TextSpan(text: text)];
  final out = <InlineSpan>[];
  var at = 0;
  for (final m in RegExp(r'@[^\s@]+(?: [A-Z][^\s@]*)?').allMatches(text)) {
    if (m.start > 0 && !RegExp(r'\s').hasMatch(text[m.start - 1])) continue;
    if (m.start > at) out.add(TextSpan(text: text.substring(at, m.start)));
    out.add(TextSpan(text: m[0], style: const TextStyle(color: Brand.mint, fontWeight: FontWeight.w700)));
    at = m.end;
  }
  if (at < text.length) out.add(TextSpan(text: text.substring(at)));
  return out;
}

/// One message as the list shows it, for tests.
@visibleForTesting
Widget messageRow(Message m, {VoidCallback? onReply, required VoidCallback onHold}) => _SwipeToReply(
      onReply: onReply,
      child: _Bubble(m: m, tail: true, group: false, sender: null, quoted: null, quotedAuthor: null, reactions: const [], onReply: onReply, onLongPress: onHold, onReactions: () {}, onOpenMedia: () {}),
    );

class _Bubble extends StatelessWidget {
  final Message m;
  final bool tail;
  final bool group;
  final String? sender;
  final String senderTag;
  final Message? quoted;
  final String? quotedAuthor;
  final List<Reaction> reactions;
  final VoidCallback onLongPress;
  final VoidCallback? onTap;
  final VoidCallback? onReply; // a double tap beside the bubble
  final VoidCallback onReactions;
  final VoidCallback onOpenMedia;
  final VoidCallback? onQuoteTap; // jump to the message this one answers
  final String? highlight; // search words to mark
  final bool current; // the search result being looked at
  const _Bubble({
    super.key,
    this.highlight,
    this.current = false,
    this.senderTag = '',
    required this.m,
    required this.tail,
    required this.group,
    required this.sender,
    required this.quoted,
    required this.quotedAuthor,
    required this.reactions,
    required this.onLongPress,
    this.onReply,
    required this.onReactions,
    required this.onOpenMedia,
    this.onTap,
    this.onQuoteTap,
  });

  static final _widths = <(String, double), double>{};
  static double _timeWidth(String text, TextScaler scaler) {
    if (_widths.length > 1000) _widths.clear();
    return _widths.putIfAbsent((text, scaler.scale(11)), () {
      final p = TextPainter(text: TextSpan(text: text, style: const TextStyle(fontSize: 11)), textDirection: TextDirection.ltr, textScaler: scaler)..layout();
      final w = p.width;
      p.dispose();
      return w;
    });
  }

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

    final edited = m.editedAt > 0 && m.kind != 'deleted' ? '${tr('edit hua', 'edited')} ' : '';
    final meta = Row(mainAxisSize: MainAxisSize.min, children: [
      if (m.starred) ...[Icon(Icons.star_rounded, size: 12, color: c.meta), const SizedBox(width: 2)],
      Text('$edited${bubbleTime(m.ts)}', style: TextStyle(fontSize: 11, color: c.meta)),
      if (me) ...[const SizedBox(width: 3), StatusTicks(status: m.status, color: c.meta, size: 15)],
    ]);
    // Measured, not spaces: spaces at a line end collapse and would let the
    // text run under the time.
    final metaWidth = _timeWidth('$edited${bubbleTime(m.ts)}', MediaQuery.textScalerOf(context)) + (me ? 18 : 0) + (m.starred ? 14 : 0) + 8;

    Widget textWithMeta(String text, {FontStyle? style, Color? color}) => Stack(children: [
          Text.rich(
            TextSpan(children: [
              ..._marked(text, highlight, current),
              WidgetSpan(child: SizedBox(width: metaWidth, height: 10)),
            ]),
            style: TextStyle(fontSize: 15.5, height: 1.3, color: color ?? fg, fontStyle: style),
          ),
          Positioned(right: 0, bottom: 0, child: meta),
        ]);

    final media = const {'voice', 'image', 'video', 'file', 'once'}.contains(m.kind) ? MediaRef.tryParse(m.body) : null;
    Widget content;
    var bare = false; // a sticker: no bubble around it
    var pad = const EdgeInsets.fromLTRB(12, 7, 10, 6);
    switch (m.kind) {
      case 'call':
        content = _CallLine(m: m, color: fg, meta: c.meta);
      case 'deleted':
        content = Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.block_rounded, size: 16, color: c.meta),
          const SizedBox(width: 6),
          Flexible(child: textWithMeta(me ? tr('Aap ne ye message delete kar diya', 'You deleted this message') : tr('Ye message delete kar diya gaya', 'This message was deleted'), style: FontStyle.italic, color: c.meta)),
        ]);
      case 'once' when media != null:
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          onTap == null ? OnceTile(m: m, media: media, color: fg, meta: c.meta) : IgnorePointer(child: OnceTile(m: m, media: media, color: fg, meta: c.meta)),
          meta,
        ]);
      case 'event' when ChatEvent.tryParse(m.body) != null:
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          EventCard(m: m, event: ChatEvent.tryParse(m.body)!, meta: c.meta),
          meta,
        ]);
      case 'voice' when media != null:
        if (!me) MediaPrefetch.maybe(context, media, 'voice');
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          VoiceNote(media: media, color: me ? Brand.crimson : Brand.charcoal.withValues(alpha: 0.8), meta: c.meta),
          meta,
        ]);
        pad = const EdgeInsets.fromLTRB(6, 6, 10, 6);
      case 'file' when media != null:
        if (!me) MediaPrefetch.maybe(context, media, 'file');
        pad = const EdgeInsets.fromLTRB(5, 5, 8, 5);
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          FileTile(media: media, meta: c.meta),
          const SizedBox(height: 3),
          meta,
        ]);
      case 'image' || 'video' when media != null:
        if (!me && m.kind == 'video') MediaPrefetch.maybe(context, media, 'video');
        pad = const EdgeInsets.all(4);
        content = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Stack(children: [
            if (m.kind == 'video')
              VideoTile(media: media, radius: BorderRadius.circular(14), onOpen: onTap ?? onOpenMedia)
            else
              EncryptedImage(media: media, radius: BorderRadius.circular(14), onOpen: onTap ?? onOpenMedia, incoming: !me),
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
      case 'location' when Place.tryParse(m.body) != null:
        pad = const EdgeInsets.fromLTRB(5, 5, 8, 5);
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          LocationCard(place: Place.tryParse(m.body)!, meta: c.meta),
          const SizedBox(height: 3),
          meta,
        ]);
      case 'contact' when SharedContact.tryParse(m.body) != null:
        final sc = SharedContact.tryParse(m.body)!;
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          ContactCard(
            contact: sc,
            meta: c.meta,
            onMessage: () async {
              final s = Services.of(context);
              await s.db.upsertContact(sc.id, sc.handle, sc.name);
              if (context.mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: sc.id)));
            },
          ),
          meta,
        ]);
      case 'poll' when Poll.tryParse(m.body) != null:
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          PollCard(m: m, poll: Poll.tryParse(m.body)!, meta: c.meta),
          meta,
        ]);
      case 'sticker' when Sticker.tryParse(m.body) != null:
        bare = true;
        content = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          if (Sticker.tryParse(m.body)!.photo != null)
            GestureDetector(onTap: onTap ?? onOpenMedia, child: StickerView(sticker: Sticker.tryParse(m.body)!))
          else
            StickerView(sticker: Sticker.tryParse(m.body)!),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: bg.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(10)),
            child: meta,
          ),
        ]);
      case 'text' when emojiOnly(m.body):
        // One to three emoji alone: shown big, without a bubble, like WhatsApp.
        bare = true;
        content = Column(crossAxisAlignment: me ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(m.body.trim(), style: const TextStyle(fontSize: 46, height: 1.15)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: bg.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(10)),
            child: meta,
          ),
        ]);
      default:
        final lp = m.kind == 'text' ? LinkPreview.tryParse(m.preview) : null;
        content = lp == null
            ? textWithMeta(m.body)
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  LinkPreviewCard(p: lp, meta: c.meta),
                  textWithMeta(m.body),
                ]),
              );
    }

    final bubble = DecoratedBox(
      decoration: bare
          ? const BoxDecoration()
          : BoxDecoration(
        color: bg,
        borderRadius: radius,
        boxShadow: const [BoxShadow(color: Color(0x12000000), offset: Offset(0, 1))],
      ),
      child: Padding(
        padding: pad,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (sender != null)
            Padding(
              padding: EdgeInsets.only(bottom: 2, left: pad.left < 8 ? 8 : 0, top: pad.top < 6 ? 4 : 0),
              child: Text.rich(
                TextSpan(text: sender!, children: [
                  if (senderTag.isNotEmpty) TextSpan(text: '  $senderTag', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: c.meta)),
                ]),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: senderColor(m.senderId ?? '')),
              ),
            ),
          if (m.forwarded && m.kind != 'deleted')
            Padding(
              padding: EdgeInsets.only(bottom: 3, left: pad.left < 8 ? 6 : 0, top: pad.top < 6 ? 3 : 0),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.shortcut_rounded, size: 14, color: c.meta),
                const SizedBox(width: 3),
                Text(tr('Forwarded', 'Forwarded'), style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: c.meta)),
              ]),
            ),
          if (quoted != null) GestureDetector(onTap: onQuoteTap, child: _Quote(m: quoted!, author: quotedAuthor ?? '', me: me)),
          content,
        ]),
      ),
    );

    // The whole row belongs to the message, not only the bubble: beside it a
    // swipe or double tap replies and holding chooses it. A single tap there
    // stays with the list (it ends choosing).
    return Stack(children: [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onDoubleTap: onReply,
          onLongPress: onLongPress,
          onSecondaryTap: onLongPress,
        ),
      ),
      Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        // Opens the reactions. Not where a single tap already does something
        // (photo, player, file): it would have to wait for a second one.
        onDoubleTap: onTap == null && const {'text', 'sticker', 'location', 'contact'}.contains(m.kind) ? onLongPress : null,
        onLongPress: onLongPress,
        onSecondaryTap: onLongPress, // right-click on desktop and web
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: Column(
            crossAxisAlignment: me ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              bubble,
              if (reactions.isNotEmpty) GestureDetector(onTap: onReactions, child: _ReactionChips(reactions: reactions)),
            ],
          ),
        ),
      ),
      ),
    ]);
  }
}

/// A stable colour per group member, for their name above their messages.
Color senderColor(String id) {
  const palette = [Color(0xFFD9480F), Color(0xFF1971C2), Color(0xFF2F9E44), Color(0xFF9C36B5), Color(0xFFC2255C), Color(0xFF0C8599)];
  return palette[id.hashCode.abs() % palette.length];
}

/// "3 unread messages", where the new ones start.
class _UnreadLine extends StatelessWidget {
  final int count;
  const _UnreadLine({required this.count});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(vertical: 5),
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.75),
        alignment: Alignment.center,
        child: Text(
          tr('$count naye message', count == 1 ? '1 unread message' : '$count unread messages'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.mint),
        ),
      );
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
        child: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final e in counts.entries)
            Row(mainAxisSize: MainAxisSize.min, children: [
              EmojiView(e.key, size: Sticker.naaksuId(e.key) == null ? 13 : 16),
              if (e.value > 1) Text('${e.value}', style: const TextStyle(fontSize: 12)),
            ]),
        ]),
      ),
    );
  }
}

/// Someone I never answered has written: block or report them in one tap, and
/// a warning if it reads like a scam. Decided on this phone.
class _StrangerBanner extends StatefulWidget {
  final String peerId;
  const _StrangerBanner({required this.peerId});

  @override
  State<_StrangerBanner> createState() => _StrangerBannerState();
}

class _StrangerBannerState extends State<_StrangerBanner> {
  Stream<List<Message>>? _last;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final c = Theme.of(context).extension<ChatColors>()!;
    return ValueListenableBuilder<Set<String>>(
      valueListenable: Prefs.trusted,
      builder: (context, trusted, _) => trusted.contains(widget.peerId) || Prefs.knows(widget.peerId)
          ? const SizedBox.shrink()
          : StreamBuilder<List<Message>>(
              stream: _last ??= s.db.watchMessages(widget.peerId, 50),
              builder: (context, snap) {
                final msgs = snap.data ?? const <Message>[];
                final theirs = [for (final m in msgs) if (!m.fromMe && !const {'system', 'undecryptable', 'deleted'}.contains(m.kind)) m];
                if (theirs.isEmpty || msgs.any((m) => m.fromMe)) return const SizedBox.shrink();
                final scam = looksLikeScam(scamSigns([for (final m in theirs) if (m.kind == 'text') m.body]));
                return Container(
                  width: double.infinity,
                  color: scam ? Brand.crimson.withValues(alpha: 0.12) : c.inputBar,
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(scam ? Icons.gpp_maybe_rounded : Icons.person_outline_rounded, color: scam ? Brand.crimson : c.meta),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          scam
                              ? tr('Yeh dhoka ho sakta hai. Code, PIN ya paise kabhi na bhejein, aur link na kholein.', 'This may be a scam. Never send codes, PINs or money, and do not open links.')
                              : tr('Is shakhs se aap ki pehle baat nahi hui.', 'You have not talked to this person before.'),
                          style: TextStyle(fontWeight: scam ? FontWeight.w700 : FontWeight.w500),
                        ),
                      ),
                    ]),
                    Wrap(alignment: WrapAlignment.end, children: [
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: Brand.crimson),
                        onPressed: () async {
                          final toast = ScaffoldMessenger.of(context);
                          try {
                            await s.api.setBlocked(widget.peerId, true);
                            await Prefs.setTrusted(widget.peerId); // decided: no more asking
                            toast.showSnackBar(SnackBar(content: Text(tr('Block kar diya', 'Blocked'))));
                          } catch (e) {
                            toast.showSnackBar(SnackBar(content: Text('$e')));
                          }
                        },
                        child: Text(tr('Block karein', 'Block')),
                      ),
                      TextButton(onPressed: () => openSecurity(context, widget.peerId), child: Text(tr('Report karein', 'Report'))),
                      TextButton(onPressed: () => Prefs.setTrusted(widget.peerId), child: Text(tr('Theek hai', 'It\'s fine'))),
                    ]),
                  ]),
                );
              },
            ),
    );
  }
}

/// The message pinned in this chat, above the conversation.
class _PinnedBanner extends StatelessWidget {
  final String chatId;
  final String Function(Message) author;
  final VoidCallback onUnpin;
  const _PinnedBanner({required this.chatId, required this.author, required this.onUnpin});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final c = Theme.of(context).extension<ChatColors>()!;
    return StreamBuilder<Message?>(
      stream: s.db.watchPinned(chatId),
      builder: (context, snap) {
        final m = snap.data;
        if (m == null) return const SizedBox.shrink();
        return Material(
          color: c.inputBar,
          child: InkWell(
            onTap: () => showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(author(m)),
                content: Text(AppDb.previewOf(m)),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Theek hai', 'OK'))),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      onUnpin();
                    },
                    child: Text(tr('Unpin karein', 'Unpin')),
                  ),
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: Row(children: [
                Icon(Icons.push_pin_rounded, size: 18, color: c.meta),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(author(m), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.crimson)),
                    Text(AppDb.previewOf(m), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: c.meta)),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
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

/// Timer, live loudness and, depending on the mode, how to cancel or lock
/// (while holding) or pause and delete (hands-free).
class _RecordingPanel extends StatelessWidget {
  final Duration elapsed;
  final List<double> levels;
  final bool locked;
  final bool paused;
  final double drag;
  final VoidCallback onCancel;
  final VoidCallback onPause;
  final bool once;
  final VoidCallback onOnce;
  const _RecordingPanel({
    required this.elapsed,
    required this.levels,
    required this.locked,
    required this.paused,
    required this.drag,
    required this.onCancel,
    required this.onPause,
    required this.once,
    required this.onOnce,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    final recent = levels.length > 40 ? levels.sublist(levels.length - 40) : levels;
    return Container(
      height: 50,
      decoration: BoxDecoration(color: c.inputBar, borderRadius: BorderRadius.circular(26)),
      child: Row(children: [
        if (locked)
          IconButton(tooltip: tr('Mitayein', 'Delete'), icon: const Icon(Icons.delete_outline_rounded, color: Brand.crimson), onPressed: onCancel)
        else
          const SizedBox(width: 14),
        paused ? Icon(Icons.pause_rounded, size: 14, color: c.meta) : const _BlinkDot(),
        const SizedBox(width: 8),
        Text(formatDuration(elapsed), style: const TextStyle(fontSize: 16, fontFeatures: [FontFeature.tabularFigures()])),
        const SizedBox(width: 10),
        Expanded(
          child: locked
              ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  for (final l in recent)
                    Expanded(
                      child: Center(
                        child: Container(
                          width: 2.4,
                          height: 3 + l * 22,
                          decoration: BoxDecoration(color: Brand.crimson.withValues(alpha: paused ? 0.4 : 0.85), borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                    ),
                ])
              : Opacity(
                  opacity: (1 + drag / 120).clamp(0.2, 1.0),
                  child: Row(children: [
                    Icon(Icons.chevron_left_rounded, color: c.meta),
                    Flexible(child: Text(tr('Cancel ke liye ghaseetein', 'Slide to cancel'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.meta))),
                    const SizedBox(width: 6),
                    Icon(Icons.lock_outline_rounded, size: 16, color: c.meta),
                    Icon(Icons.keyboard_arrow_up_rounded, size: 18, color: c.meta),
                  ]),
                ),
        ),
        if (locked)
          IconButton(
            tooltip: paused ? tr('Phir shuru', 'Resume') : tr('Rokein', 'Pause'),
            icon: Icon(paused ? Icons.mic_rounded : Icons.pause_circle_outline_rounded, color: Brand.crimson),
            onPressed: onPause,
          ),
        if (locked) OnceButton(on: once, color: c.meta, onTap: onOnce),
      ]),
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
  final VoidCallback onAttach;
  final VoidCallback onCamera;
  final VoidCallback onTyping;
  final VoidCallback onSticker;
  final bool panelOpen;
  final Widget? recording; // in place of the text field while recording
  final VoidCallback onMicHold;
  final VoidCallback onSendHold; // schedule it
  final void Function(Offset) onMicMove;
  final VoidCallback onMicRelease;
  final VoidCallback onRecordedSend;
  const _InputBar({
    required this.controller,
    required this.focus,
    required this.hasText,
    required this.onSend,
    required this.onMic,
    required this.onAttach,
    required this.onCamera,
    required this.onTyping,
    required this.onSticker,
    required this.panelOpen,
    required this.onMicHold,
    required this.onSendHold,
    required this.onMicMove,
    required this.onMicRelease,
    required this.onRecordedSend,
    this.recording,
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
            child: recording ?? Container(
              decoration: BoxDecoration(color: c.inputBar, borderRadius: BorderRadius.circular(26)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                IconButton(tooltip: panelOpen ? tr('Keyboard', 'Keyboard') : tr('Emoji aur stickers', 'Emoji and stickers'), icon: Icon(panelOpen ? Icons.keyboard_rounded : Icons.emoji_emotions_outlined, color: hint), onPressed: onSticker),
                Expanded(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: Prefs.enterSends,
                    builder: (context, enterSends, field) => CallbackShortcuts(
                      // Settings → Chats → Enter is send: Enter sends, Shift+Enter adds a line.
                      bindings: {if (enterSends) const SingleActivator(LogicalKeyboardKey.enter): onSend},
                      child: field!,
                    ),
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
                IconButton(tooltip: tr('Attach karein', 'Attach'), icon: Icon(Icons.attach_file_rounded, color: hint), onPressed: onAttach),
                IconButton(tooltip: tr('Camera', 'Camera'), icon: Icon(Icons.photo_camera_outlined, color: hint), onPressed: onCamera),
              ]),
            ),
          ),
          const SizedBox(width: 6),
          // The same button throughout: a finger holding it keeps its gesture
          // while the text field turns into the recording panel.
          HoldButton(
            icon: hasText || recording != null ? Icons.send_rounded : Icons.mic_rounded,
            label: hasText || recording != null ? tr('Bhejein', 'Send') : tr('Voice note (daba kar rakhein)', 'Voice note (hold)'),
            big: recording != null && !(recording as _RecordingPanel).locked,
            onTap: recording != null ? onRecordedSend : (hasText ? onSend : onMic),
            onHold: recording != null ? null : (hasText ? onSendHold : onMicHold),
            onMove: onMicMove,
            onRelease: onMicRelease,
          ),
        ]),
      ),
    );
  }
}

/// Shows what is about to be sent, with an optional caption. Returns the
/// caption (maybe empty), or null when cancelled.
class _CaptionDialog extends StatefulWidget {
  final Widget preview;
  final bool withCaption;
  const _CaptionDialog({required this.preview, this.withCaption = true});

  @override
  State<_CaptionDialog> createState() => _CaptionDialogState();
}

class _CaptionDialogState extends State<_CaptionDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          widget.preview,
          if (widget.withCaption) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _c,
              autofocus: true,
              maxLines: 3,
              minLines: 1,
              onSubmitted: (v) => Navigator.pop(context, v.trim()),
              decoration: InputDecoration(hintText: tr('Caption likhein (zaroori nahi)', 'Add a caption (optional)')),
            ),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Rehne dein', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, _c.text.trim()), child: Text(tr('Bhejein', 'Send'))),
        ],
      );
}

/// The app bar while searching inside a chat.
class _SearchBar extends StatelessWidget implements PreferredSizeWidget {
  final int count, index;
  final bool searched;
  final ValueChanged<String> onChanged;
  final VoidCallback onOlder, onNewer, onClose;
  final FocusNode focus;
  const _SearchBar({
    required this.focus,
    required this.count,
    required this.index,
    required this.searched,
    required this.onChanged,
    required this.onOlder,
    required this.onNewer,
    required this.onClose,
  });

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) => AppBar(
        toolbarHeight: 64,
        leading: IconButton(tooltip: tr('Band karein', 'Close'), icon: const Icon(Icons.arrow_back_rounded), onPressed: onClose),
        title: TextField(
          focusNode: focus,
          autofocus: true,
          decoration: InputDecoration(hintText: tr('Is chat mein talaash…', 'Search this chat…'), filled: false, border: InputBorder.none),
          onChanged: onChanged,
        ),
        actions: [
          if (searched)
            Center(
              child: Text(count == 0 ? tr('Kuch nahi', 'None') : '${index + 1}/$count', style: TextStyle(color: Theme.of(context).hintColor)),
            ),
          IconButton(tooltip: tr('Purana', 'Older'), icon: const Icon(Icons.keyboard_arrow_up_rounded), onPressed: index + 1 < count ? onOlder : null),
          IconButton(tooltip: tr('Naya', 'Newer'), icon: const Icon(Icons.keyboard_arrow_down_rounded), onPressed: index > 0 ? onNewer : null),
        ],
      );
}

/// A call in the chat: which way it went, how long it took or why it did not
/// happen, and a button to call (back).
class _CallLine extends StatelessWidget {
  final Message m;
  final Color color, meta;
  const _CallLine({required this.m, required this.color, required this.meta});

  @override
  Widget build(BuildContext context) {
    final call = CallNote.tryParse(m.body) ?? const CallNote(video: false, result: 'failed');
    final out = m.fromMe, missed = call.missed(out);
    final tint = missed ? Brand.crimson : (out ? color : Brand.mint);
    final detail = switch (call.result) {
      'answered' => formatDuration(Duration(seconds: call.seconds)),
      'missed' => out ? tr('Jawab nahi mila', 'No answer') : tr('Wapas call karein', 'Tap to call back'),
      'declined' => out ? tr('Call reject hui', 'Declined') : tr('Aap ne reject ki', 'You declined'),
      _ => tr('Nahi lagi', 'Failed'),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      CircleAvatar(
        radius: 19,
        backgroundColor: tint.withValues(alpha: 0.16),
        child: Icon(
            missed
                ? (call.video ? Icons.missed_video_call_rounded : Icons.phone_missed_rounded)
                : (out ? Icons.call_made_rounded : Icons.call_received_rounded),
            size: 20,
            color: tint),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(call.title(out), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: missed ? Brand.crimson : color)),
          Text('$detail · ${bubbleTime(m.ts)}', style: TextStyle(fontSize: 12.5, color: meta)),
        ]),
      ),
      const SizedBox(width: 6),
      IconButton(
        tooltip: call.video ? 'Video call' : 'Voice call',
        icon: Icon(call.video ? Icons.videocam_rounded : Icons.call_rounded, color: out ? color : Brand.crimson),
        onPressed: () => Services.of(context).calls.start(m.chatId, video: call.video),
      ),
    ]);
  }
}

/// They turned live typing on and I have not: one tap turns it on here too.
class _LiveInvite extends StatefulWidget {
  final String peerId;
  const _LiveInvite({required this.peerId});

  @override
  State<_LiveInvite> createState() => _LiveInviteState();
}

class _LiveInviteState extends State<_LiveInvite> {
  static final _notNow = <String>{};
  Stream<Chat?>? _chat;

  @override
  Widget build(BuildContext context) {
    const none = SizedBox(width: double.infinity);
    if (_notNow.contains(widget.peerId)) return none;
    final s = Services.of(context);
    final c = Theme.of(context).extension<ChatColors>()!;
    return StreamBuilder<Chat?>(
      stream: _chat ??= s.db.watchChat(widget.peerId),
      builder: (context, snap) {
        final chat = snap.data;
        if (chat == null || chat.peerLiveKey.isEmpty || chat.liveKey.isNotEmpty) return none;
        return Container(
          margin: const EdgeInsets.fromLTRB(10, 2, 10, 6),
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          decoration: BoxDecoration(color: c.incoming, borderRadius: BorderRadius.circular(14), border: Border.all(color: Brand.mint.withValues(alpha: 0.5))),
          child: Row(children: [
            const Icon(Icons.keyboard_alt_outlined, size: 18, color: Brand.mint),
            const SizedBox(width: 10),
            Expanded(
              child: Text(tr('Unhon ne live typing on ki hai. Aap bhi on karein to dono ko likha hua foran dikhega.', 'They turned on live typing. Turn it on too and you both see words as they are typed.'),
                  style: TextStyle(fontSize: 13, color: c.incomingText)),
            ),
            TextButton(onPressed: () => s.sync.setLive(widget.peerId, true), child: Text(tr('On karein', 'Turn on'))),
            IconButton(
              tooltip: tr('Abhi nahi', 'Not now'),
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () => setState(() => _notNow.add(widget.peerId)),
            ),
          ]),
        );
      },
    );
  }
}

/// What the other person is writing right now (live typing), faded.
class _LiveBubble extends StatelessWidget {
  final String text;
  const _LiveBubble({required this.text});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: c.incoming,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Brand.mint.withValues(alpha: 0.5)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2, right: 6), child: Icon(Icons.edit_rounded, size: 14, color: Brand.mint)),
          Flexible(
            child: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontStyle: FontStyle.italic, color: c.incomingText.withValues(alpha: 0.75))),
          ),
        ]),
      ),
    );
  }
}

/// In a group where only admins may write (or I am no longer a member), the
/// typing box makes way for a note.
class _GroupGate extends StatelessWidget {
  final String? groupId;
  final Widget child;
  const _GroupGate({required this.groupId, required this.child});

  @override
  Widget build(BuildContext context) {
    final id = groupId;
    if (id == null) return child;
    final s = Services.of(context);
    return StreamBuilder<Group?>(
      stream: s.db.watchGroup(id),
      builder: (context, g) => StreamBuilder<List<String>>(
        stream: s.db.watchGroupMemberIds(id),
        builder: (context, m) {
          if (g.data == null || m.data == null) return child;
          final String? note = !m.data!.contains(s.myId)
              ? tr('Aap ab is group ke member nahi, is liye message nahi bhej sakte.', 'You can\'t send messages because you are no longer a member.')
              : (!g.data!.canSend(s.myId) ? tr('Sirf admins message bhej sakte hain', 'Only admins can send messages') : null);
          if (note == null) return child;
          return SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: Theme.of(context).colorScheme.surface,
              child: Text(note, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
            ),
          );
        },
      ),
    );
  }
}

/// Members to mention while typing "@…" in a group.
class _MentionBar extends StatelessWidget {
  final String groupId, query;
  final ValueChanged<String> onPick;
  const _MentionBar({required this.groupId, required this.query, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return FutureBuilder<List<Contact>>(
      future: () async {
        final ids = await s.db.groupMemberIds(groupId);
        final out = <Contact>[];
        for (final id in ids) {
          if (id == s.myId) continue;
          final c = await s.db.contact(id);
          if (c != null && c.name.isNotEmpty && c.name.toLowerCase().contains(query.toLowerCase())) out.add(c);
        }
        return out;
      }(),
      builder: (context, snap) {
        final list = snap.data ?? const <Contact>[];
        if (list.isEmpty) return const SizedBox.shrink();
        return Material(
          color: Theme.of(context).colorScheme.surface,
          elevation: 2,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
              for (final c in list)
                ListTile(
                  dense: true,
                  leading: Avatar(name: c.name, seed: c.id, size: 34, photo: c.photo),
                  title: Text(c.name),
                  onTap: () => onPick(c.name),
                ),
            ]),
          ),
        );
      },
    );
  }
}
