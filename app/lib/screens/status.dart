import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/media.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/media_widgets.dart';
import '../l10n.dart';

const statusColors = [0xFFE63946, 0xFF1A1B24, 0xFF19C39C, 0xFF5B6CFF, 0xFFF08C00, 0xFF9C36B5];

/// "Updates" tab: my status and contacts' statuses from the last 24 hours.
/// Statuses are sent end-to-end encrypted to each contact.
class StatusTab extends StatelessWidget {
  const StatusTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return StreamBuilder<List<StatusUpdate>>(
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
        final unseen = people.where((p) => p.value.any((x) => !x.viewed)).toList();
        final seen = people.where((p) => !p.value.any((x) => !x.viewed)).toList();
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
    super.dispose();
  }

  void _show(int i) {
    setState(() => _i = i);
    Services.of(context).db.markStatusViewed(widget.items[i].id);
    _progress.forward(from: 0);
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
        ]),
      ),
    );
  }
}
