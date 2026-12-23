import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/media.dart';
import '../data/prefs.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/media_widgets.dart';
import '../l10n.dart';
import 'group.dart' show ContactPicker;

const statusColors = [0xFFE63946, 0xFF1A1B24, 0xFF19C39C, 0xFF5B6CFF, 0xFFF08C00, 0xFF9C36B5];

/// "Updates" tab: my status and contacts' statuses from the last 24 hours.
/// Statuses are sent end-to-end encrypted to each contact.
class StatusTab extends StatelessWidget {
  const StatusTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ValueListenableBuilder<Set<String>>(
      valueListenable: Prefs.mutedStatus,
      builder: (context, _, _) => StreamBuilder<List<StatusUpdate>>(
      stream: s.db.watchStatuses(),
      builder: (context, snap) {
        final all = snap.data ?? const <StatusUpdate>[];
        final mine = all.where((x) => x.userId == s.myId).toList().reversed.toList();
        final byUser = <String, List<StatusUpdate>>{};
        for (final x in all.where((x) => x.userId != s.myId)) {
          byUser.putIfAbsent(x.userId, () => []).add(x);
        }
        // Oldest first inside each person's set; people with unseen ones first.
        final people = byUser.entries.map((e) => MapEntry(e.key, e.value.reversed.toList())).toList()
          ..sort((a, b) {
            final ua = a.value.any((x) => !x.viewed), ub = b.value.any((x) => !x.viewed);
            if (ua != ub) return ua ? -1 : 1;
            return b.value.last.ts.compareTo(a.value.last.ts);
          });
        final muted = Prefs.mutedStatus.value;
        final unseen = people.where((p) => !muted.contains(p.key) && p.value.any((x) => !x.viewed)).toList();
        final seen = people.where((p) => !muted.contains(p.key) && !p.value.any((x) => !x.viewed)).toList();
        final quiet = people.where((p) => muted.contains(p.key)).toList();
        return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: _Ring(
              count: mine.length,
              seen: true,
              child: Stack(clipBehavior: Clip.none, children: [
                Avatar(name: s.myName, seed: s.myId, size: 50),
                if (mine.isEmpty)
                  const Positioned(
                    right: -4,
                    bottom: -4,
                    child: CircleAvatar(radius: 11, backgroundColor: Brand.crimson, child: Icon(Icons.add, size: 16, color: Colors.white)),
                  ),
              ]),
            ),
            title: Text(tr('Mera status', 'My status'), style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(mine.isEmpty ? tr('Update daalne ke liye tap karein', 'Tap to add an update') : '${mine.length} update · ${chatListTime(mine.last.ts)}'),
            onTap: () => mine.isEmpty ? composeStatus(context) : _view(context, s.myName, mine),
            trailing: mine.isEmpty
                ? null
                : IconButton(icon: const Icon(Icons.add_circle_outline_rounded), onPressed: () => composeStatus(context)),
          ),
          if (unseen.isNotEmpty) _Header(tr('Naye updates', 'New updates')),
          for (final p in unseen) _PersonRow(userId: p.key, items: p.value),
          if (seen.isNotEmpty) _Header(tr('Dekhe hue', 'Seen')),
          for (final p in seen) _PersonRow(userId: p.key, items: p.value),
          if (quiet.isNotEmpty) _Header(tr('Mute kiye hue', 'Muted')),
          for (final p in quiet) Opacity(opacity: 0.6, child: _PersonRow(userId: p.key, items: p.value)),
          ListTile(
            leading: const Icon(Icons.lock_outline_rounded),
            title: Text(tr('Status privacy', 'Status privacy')),
            subtitle: ValueListenableBuilder<String>(
              valueListenable: Prefs.statusAudience,
              builder: (_, a, _) => Text(statusAudienceName(a, Prefs.statusList.value.length)),
            ),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatusPrivacyPage())),
          ),
          if (people.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyState(
                icon: Icons.blur_circular_rounded,
                title: tr('Abhi koi update nahi', 'No updates yet'),
                text: tr('Contacts ke status 24 ghante ke liye yahan dikhenge. Sab end-to-end encrypted.', 'Your contacts\' updates show here for 24 hours. All end-to-end encrypted.'),
              ),
            ),
        ]);
      },
    ),
    );
  }

  static void _view(BuildContext context, String name, List<StatusUpdate> items) {
    Navigator.of(context).push(PageRouteBuilder(
      opaque: true,
      pageBuilder: (_, _, _) => StatusViewer(name: name, items: items),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text, style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
      );
}

class _PersonRow extends StatelessWidget {
  final String userId;
  final List<StatusUpdate> items;
  const _PersonRow({required this.userId, required this.items});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return StreamBuilder<Contact?>(
      stream: s.db.watchContact(userId),
      builder: (context, c) {
        final name = (c.data?.name.isNotEmpty ?? false) ? c.data!.name : (c.data?.phone ?? '…');
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: _Ring(count: items.length, seen: !items.any((x) => !x.viewed), child: Avatar(name: name, seed: userId, size: 50, photo: c.data?.photo ?? '')),
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(chatListTime(items.last.ts)),
          onTap: () => StatusTab._view(context, name, items),
          onLongPress: () async {
            final muted = Prefs.mutedStatus.value.contains(userId);
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(muted ? tr('$name ke status unmute karein?', 'Unmute $name\'s updates?') : tr('$name ke status mute karein?', 'Mute $name\'s updates?')),
                content: Text(tr('Mute kiye hue updates neeche alag dikhte hain.', 'Muted updates move to the bottom.')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nahi', 'No'))),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(muted ? tr('Unmute', 'Unmute') : tr('Mute', 'Mute'))),
                ],
              ),
            );
            if (ok == true) await Prefs.setStatusMuted(userId, !muted);
          },
        );
      },
    );
  }
}

/// The segmented ring around an avatar (one segment per update).
class _Ring extends StatelessWidget {
  final int count;
  final bool seen;
  final Widget child;
  const _Ring({required this.count, required this.seen, required this.child});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RingPainter(count, seen ? Colors.grey.shade400 : Brand.crimson),
      child: Padding(padding: const EdgeInsets.all(4), child: child),
    );
  }
}

class _RingPainter extends CustomPainter {
  final int n;
  final Color color;
  _RingPainter(this.n, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (n == 0) return;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.38));
    if (n == 1) {
      canvas.drawRRect(r, p);
      return;
    }
    // Dashes along the rounded square, one per update.
    final path = Path()..addRRect(r);
    final metric = path.computeMetrics().first;
    final seg = metric.length / n;
    for (var i = 0; i < n; i++) {
      canvas.drawPath(metric.extractPath(i * seg + 3, (i + 1) * seg - 3), p);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.n != n || old.color != color;
}

/// Write a text status (with a background colour) or pick a photo.
Future<void> composeStatus(BuildContext context) async {
  final s = Services.of(context);
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.text_fields_rounded), title: const Text('Text status'), onTap: () => Navigator.pop(ctx, 'text')),
        ListTile(leading: const Icon(Icons.image_outlined), title: const Text('Photo status'), onTap: () => Navigator.pop(ctx, 'photo')),
      ]),
    ),
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'photo') {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    final ext = (f.extension ?? 'jpg').toLowerCase();
    await s.sync.postStatus(image: bytes, mime: ext == 'png' ? 'image/png' : 'image/jpeg');
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _TextStatusComposer()));
}

class _TextStatusComposer extends StatefulWidget {
  const _TextStatusComposer();

  @override
  State<_TextStatusComposer> createState() => _TextStatusComposerState();
}

class _TextStatusComposerState extends State<_TextStatusComposer> {
  final _text = TextEditingController();
  int _color = statusColors.first;
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(_color),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: tr('Rang badlein', 'Change colour'),
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => setState(() => _color = statusColors[(statusColors.indexOf(_color) + 1) % statusColors.length]),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.white,
        foregroundColor: Color(_color),
        onPressed: _sending
            ? null
            : () async {
                if (_text.text.trim().isEmpty) return;
                setState(() => _sending = true);
                await Services.of(context).sync.postStatus(text: _text.text, color: _color);
                if (context.mounted) Navigator.pop(context);
              },
        child: const Icon(Icons.send_rounded),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: TextField(
            controller: _text,
            autofocus: true,
            maxLines: null,
            maxLength: 700,
            textAlign: TextAlign.center,
            cursorColor: Colors.white,
            style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w600, height: 1.3),
            decoration: InputDecoration(
              filled: false,
              border: InputBorder.none,
              counterStyle: TextStyle(color: Colors.white70),
              hintText: tr('Kuch likhein…', 'Write something…'),
              hintStyle: TextStyle(color: Colors.white54, fontSize: 30),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen viewer with progress bars; tap right/left to move.
class StatusViewer extends StatefulWidget {
  final String name;
  final List<StatusUpdate> items;
  const StatusViewer({super.key, required this.name, required this.items});

  @override
  State<StatusViewer> createState() => _StatusViewerState();
}

class _StatusViewerState extends State<StatusViewer> with SingleTickerProviderStateMixin {
  static const _each = Duration(seconds: 5);
  late final _progress = AnimationController(vsync: this, duration: _each)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _next();
    });
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _show(0);
  }

  @override
  void dispose() {
    _progress.dispose();
    _reply.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  final _reply = TextEditingController();
  final _replyFocus = FocusNode();

  void _show(int i) {
    setState(() => _i = i);
    final s = Services.of(context);
    final st = widget.items[i];
    if (!st.viewed) s.sync.statusSeen(st);
    s.db.markStatusViewed(st.id);
    _progress.forward(from: 0);
  }

  Future<void> _sendReply(StatusUpdate st) async {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    _reply.clear();
    await Services.of(context).sync.replyToStatus(st, text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Jawab bhej diya', 'Reply sent'))));
    _replyFocus.unfocus();
    _progress.forward();
  }

  void _showViews(StatusUpdate st) {
    final s = Services.of(context);
    _progress.stop();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: StreamBuilder<List<StatusView>>(
          stream: (s.db.select(s.db.statusViews)..where((v) => v.statusId.equals(st.id))).watch(),
          builder: (context, snap) {
            final views = snap.data ?? const <StatusView>[];
            return ListView(shrinkWrap: true, children: [
              ListTile(title: Text(tr('${views.length} ne dekha', 'Viewed by ${views.length}'), style: const TextStyle(fontWeight: FontWeight.w700))),
              for (final v in views)
                FutureBuilder<Contact?>(
                  future: s.db.contact(v.userId),
                  builder: (context, c) => ListTile(
                    leading: Avatar(name: c.data?.name ?? '', seed: v.userId, size: 40, photo: c.data?.photo ?? ''),
                    title: Text((c.data?.name.isNotEmpty ?? false) ? c.data!.name : (c.data?.phone ?? '')),
                    subtitle: Text(chatListTime(v.ts)),
                  ),
                ),
              if (views.isEmpty)
                Padding(padding: const EdgeInsets.all(16), child: Text(tr('Abhi kisi ne nahi dekha', 'No views yet'))),
            ]);
          },
        ),
      ),
    ).whenComplete(() {
      if (mounted) _progress.forward();
    });
  }

  void _next() => _i + 1 < widget.items.length ? _show(_i + 1) : Navigator.pop(context);
  void _prev() => _i > 0 ? _show(_i - 1) : _show(0);

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final st = widget.items[_i];
    final mine = st.userId == s.myId;
    final media = st.kind == 'image' ? MediaRef.tryParse(st.body) : null;
    return Scaffold(
      backgroundColor: st.kind == 'text' ? Color(st.color) : Colors.black,
      body: GestureDetector(
        onTapUp: (d) => d.globalPosition.dx < MediaQuery.sizeOf(context).width / 3 ? _prev() : _next(),
        onLongPressStart: (_) => _progress.stop(),
        onLongPressEnd: (_) => _progress.forward(),
        child: Stack(children: [
          Positioned.fill(
            child: Center(
              child: media != null
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      EncryptedImage(media: media, maxHeight: MediaQuery.sizeOf(context).height * 0.75),
                      if (media.caption.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(media.caption, style: const TextStyle(color: Colors.white, fontSize: 18)),
                        ),
                    ])
                  : Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        st.body,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w600, height: 1.3),
                      ),
                    ),
            ),
          ),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Row(children: [
                  for (var k = 0; k < widget.items.length; k++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: AnimatedBuilder(
                          animation: _progress,
                          builder: (_, _) => LinearProgressIndicator(
                            value: k < _i ? 1 : (k == _i ? _progress.value : 0),
                            minHeight: 2.5,
                            backgroundColor: Colors.white30,
                            valueColor: const AlwaysStoppedAnimation(Colors.white),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              ListTile(
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                title: Text(mine ? tr('Mera status', 'My status') : widget.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                subtitle: Text(chatListTime(st.ts), style: const TextStyle(color: Colors.white70)),
                trailing: mine
                    ? IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
                        onPressed: () async {
                          _progress.stop();
                          await s.sync.deleteStatus(st.id);
                          if (context.mounted) Navigator.pop(context);
                        },
                      )
                    : null,
              ),
            ]),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: mine
                    ? Center(
                        child: TextButton.icon(
                          onPressed: () => _showViews(st),
                          icon: const Icon(Icons.visibility_outlined, color: Colors.white),
                          label: StreamBuilder<List<StatusView>>(
                            stream: (s.db.select(s.db.statusViews)..where((v) => v.statusId.equals(st.id))).watch(),
                            builder: (_, v) => Text('${v.data?.length ?? 0}', style: const TextStyle(color: Colors.white, fontSize: 16)),
                          ),
                        ),
                      )
                    : Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _reply,
                            focusNode: _replyFocus,
                            style: const TextStyle(color: Colors.white),
                            onTap: _progress.stop,
                            onSubmitted: (_) => _sendReply(st),
                            decoration: InputDecoration(
                              hintText: tr('Jawab dein…', 'Reply…'),
                              hintStyle: const TextStyle(color: Colors.white70),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.15),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: Brand.crimson),
                          onPressed: () => _sendReply(st),
                          icon: const Icon(Icons.send_rounded, color: Colors.white),
                        ),
                      ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

String statusAudienceName(String a, int n) => switch (a) {
      'except' => tr('Mere contacts, $n ke siwa', 'My contacts except $n'),
      'only' => tr('Sirf $n logon ke saath', 'Only share with $n'),
      _ => tr('Mere contacts', 'My contacts'),
    };

/// Who sees my status: my contacts, all but some, or only some.
class StatusPrivacyPage extends StatelessWidget {
  const StatusPrivacyPage({super.key});

  @override
  Widget build(BuildContext context) => WideFrame(child: Scaffold(
        appBar: AppBar(title: Text(tr('Status privacy', 'Status privacy'))),
        body: ValueListenableBuilder<String>(
          valueListenable: Prefs.statusAudience,
          builder: (context, a, _) => ListView(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('Mere status updates kaun dekhe:', 'Who can see my status updates:'), style: TextStyle(color: Theme.of(context).hintColor)),
            ),
            RadioGroup<String>(
              groupValue: a,
              onChanged: (v) => _choose(context, v!),
              child: Column(children: [
                RadioListTile<String>(value: 'contacts', title: Text(tr('Mere contacts', 'My contacts'))),
                RadioListTile<String>(
                  value: 'except',
                  title: Text(tr('Mere contacts, in ke siwa…', 'My contacts except…')),
                  subtitle: a == 'except' ? Text(tr('${Prefs.statusList.value.length} chune hue', '${Prefs.statusList.value.length} excluded')) : null,
                ),
                RadioListTile<String>(
                  value: 'only',
                  title: Text(tr('Sirf in ke saath…', 'Only share with…')),
                  subtitle: a == 'only' ? Text(tr('${Prefs.statusList.value.length} chune hue', '${Prefs.statusList.value.length} included')) : null,
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('Tabdeeli agle status se lagti hai. Status sirf chune hue logon ke phones par encrypted jata hai.', 'Changes apply to your next updates. A status is sent, encrypted, only to the chosen people\'s phones.'),
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
            ),
          ]),
        ),
      ));

  Future<void> _choose(BuildContext context, String audience) async {
    if (audience == 'contacts') return Prefs.setStatusPrivacy('contacts', {});
    final picked = await Navigator.of(context).push<List<String>>(MaterialPageRoute(
      builder: (_) => ContactPicker(
        title: audience == 'except' ? tr('Kis se chhupayein', 'Hide status from') : tr('Kis ko dikhayein', 'Share status with'),
        exclude: const {},
        action: tr('Theek', 'Done'),
      ),
    ));
    if (picked == null) return;
    await Prefs.setStatusPrivacy(audience, picked.toSet());
  }
}
