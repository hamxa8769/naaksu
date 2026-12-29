import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../data/media.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import 'common.dart';
import 'files_io.dart' if (dart.library.js_interop) 'files_web.dart';
import 'media_widgets.dart';

/// Opens photos and videos over the whole window (on a computer too, where
/// the chat itself is only a pane).
Future<void> openMediaViewer(
  BuildContext context,
  List<(MediaRef, bool video, String title)> items,
  int start, {
  void Function(MediaAction action, int index)? onAction,
  bool canSave = true,
}) =>
    Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, _, _) => MediaViewer(items: items, start: start, onAction: onAction, canSave: canSave),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));

/// What can be done with the message of a photo; the chat does it.
enum MediaAction { show, reply, star, pin, react, forward, delete }

/// Photos and videos of a chat, full screen: swipe (or the arrows) to move
/// between them, pinch, double tap or the wheel to zoom, reply, forward, save.
class MediaViewer extends StatefulWidget {
  final List<(MediaRef, bool video, String title)> items; // title: "name · time"
  final int start;
  final void Function(MediaAction action, int index)? onAction;
  final bool canSave; // false with advanced chat privacy
  const MediaViewer({super.key, required this.items, required this.start, this.onAction, this.canSave = true});

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer> {
  late final _pages = PageController(initialPage: widget.start);
  late final _strip = ScrollController(initialScrollOffset: _stripOffset(widget.start, 0));
  late int _at = widget.start;
  bool _chrome = true; // a tap on the photo hides everything else
  bool _zoomed = false; // dragging moves the photo, not the page

  static const _cell = 92.0;
  static double _stripOffset(int i, double view) => (i * _cell - view / 2 + _cell / 2).clamp(0, double.infinity);

  void _go(int i) {
    if (i < 0 || i >= widget.items.length) return;
    _pages.animateToPage(i, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  void _moved(int i) {
    setState(() {
      _at = i;
      _zoomed = false;
    });
    if (_strip.hasClients) {
      _strip.animateTo(_stripOffset(i, _strip.position.viewportDimension).clamp(0, _strip.position.maxScrollExtent),
          duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    }
  }

  void _act(MediaAction a) {
    // A star is set without leaving; the rest happens in the chat.
    if (a != MediaAction.star) Navigator.of(context).pop();
    widget.onAction?.call(a, _at);
    if (a == MediaAction.star) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Star badal diya', 'Star changed')), duration: const Duration(seconds: 1)));
  }

  Future<void> _save() async {
    final (ref, _, _) = widget.items[_at];
    final ext = ref.mime.split('/').last.replaceAll('jpeg', 'jpg').replaceAll('quicktime', 'mov');
    final name = ref.name.isNotEmpty ? ref.name : 'naaksu-${DateTime.now().millisecondsSinceEpoch}.$ext';
    final toast = ScaffoldMessenger.of(context);
    try {
      final b = await Services.of(context).sync.media.bytes(ref);
      if (await saveCopy(b, name)) toast.showSnackBar(SnackBar(content: Text(tr('Save ho gayi', 'Saved'))));
    } catch (e) {
      toast.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    _strip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final theme = Theme.of(context);
    final (ref, _, title) = widget.items[_at];
    final cut = title.lastIndexOf(' · ');
    final (name, time) = cut < 0 ? (title, '') : (title.substring(0, cut), title.substring(cut + 3));
    // A computer shows it like a page of the app; a phone on black.
    final paper = wide ? theme.scaffoldBackgroundColor : Colors.black;
    final ink = wide ? theme.colorScheme.onSurface : Colors.white;
    final faint = wide ? theme.hintColor : Colors.white60;
    final line = theme.dividerColor.withValues(alpha: 0.35);

    Widget button(IconData icon, String tip, VoidCallback onTap) => IconButton(tooltip: tip, icon: Icon(icon, color: ink), onPressed: onTap);
    final can = widget.onAction != null;
    final header = SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: wide ? 22 : 4, vertical: wide ? 12 : 4),
        child: Row(children: [
          if (!wide) button(Icons.arrow_back_rounded, tr('Wapas', 'Back'), () => Navigator.of(context).maybePop()),
          if (wide && name.isNotEmpty) ...[Avatar(name: name, seed: name, size: 42), const SizedBox(width: 14)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w600)),
              if (time.isNotEmpty) Text(time, style: TextStyle(color: faint, fontSize: 13)),
            ]),
          ),
          if (can && wide) button(Icons.chat_outlined, tr('Message par jayein', 'Go to message'), () => _act(MediaAction.show)),
          if (can) button(Icons.reply_rounded, tr('Jawab dein', 'Reply'), () => _act(MediaAction.reply)),
          if (can && wide) button(Icons.star_border_rounded, tr('Star', 'Star'), () => _act(MediaAction.star)),
          if (can && wide) button(Icons.push_pin_outlined, tr('Pin karein', 'Pin'), () => _act(MediaAction.pin)),
          if (can && wide) button(Icons.emoji_emotions_outlined, tr('Reaction', 'React'), () => _act(MediaAction.react)),
          if (can) button(Icons.shortcut_rounded, 'Forward', () => _act(MediaAction.forward)),
          if (widget.canSave) button(Icons.download_rounded, tr('Save karein', 'Save'), _save),
          if (can)
            PopupMenuButton<MediaAction>(
              icon: Icon(Icons.more_vert_rounded, color: ink),
              onSelected: _act,
              itemBuilder: (_) => [
                if (!wide) ...[
                  PopupMenuItem(value: MediaAction.show, child: Text(tr('Message par jayein', 'Go to message'))),
                  PopupMenuItem(value: MediaAction.star, child: Text(tr('Star', 'Star'))),
                  PopupMenuItem(value: MediaAction.pin, child: Text(tr('Pin karein', 'Pin'))),
                  PopupMenuItem(value: MediaAction.react, child: Text(tr('Reaction', 'React'))),
                ],
                PopupMenuItem(value: MediaAction.delete, child: Text(tr('Delete karein', 'Delete'))),
              ],
            ),
          if (wide) button(Icons.close_rounded, tr('Band karein', 'Close'), () => Navigator.of(context).maybePop()),
        ]),
      ),
    );

    final pages = PageView.builder(
      controller: _pages,
      physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
      itemCount: widget.items.length,
      onPageChanged: _moved,
      itemBuilder: (_, i) {
        final (ref, video, _) = widget.items[i];
        return video
            ? _VideoPage(media: ref, key: ValueKey('v$i-${ref.cacheKey}'), onFull: () => setState(() => _chrome = !_chrome))
            : _PhotoPage(
                media: ref,
                key: ValueKey('p$i-${ref.cacheKey}'),
                onTap: () => setState(() => _chrome = !_chrome),
                onZoom: (z) {
                  if (z != _zoomed) setState(() => _zoomed = z);
                },
              );
      },
    );

    Widget arrow(bool right) {
      final to = _at + (right ? 1 : -1);
      final ok = to >= 0 && to < widget.items.length;
      return IconButton.filled(
        tooltip: right ? tr('Agli', 'Next') : tr('Pichhli', 'Previous'),
        style: IconButton.styleFrom(
          backgroundColor: const Color(0x99000000),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0x33000000),
          disabledForegroundColor: Colors.white70,
          minimumSize: const Size(46, 46),
        ),
        icon: Icon(right ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, size: 28),
        onPressed: ok ? () => _go(to) : null,
      );
    }

    final Widget body;
    if (wide) {
      body = Column(children: [
        if (_chrome) header,
        Expanded(
          child: Row(children: [
            if (_chrome && widget.items.length > 1) Padding(padding: const EdgeInsets.only(left: 28, right: 20), child: arrow(false)),
            Expanded(child: pages),
            if (_chrome && widget.items.length > 1) Padding(padding: const EdgeInsets.only(left: 20, right: 28), child: arrow(true)),
          ]),
        ),
        if (_chrome) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
            child: Text(ref.caption, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: faint, fontSize: 15)),
          ),
          if (widget.items.length > 1)
            Container(
              height: 112,
              decoration: BoxDecoration(border: Border(top: BorderSide(color: line))),
              alignment: Alignment.centerLeft,
              child: ListView.builder(
                controller: _strip,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(12),
                itemExtent: _cell,
                itemCount: widget.items.length,
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => _go(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: EdgeInsets.all(i == _at ? 2 : 0),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: i == _at ? Brand.crimson : Colors.transparent, width: 3),
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(5), child: _Small(media: widget.items[i].$1, video: widget.items[i].$2)),
                  ),
                ),
              ),
            ),
        ],
      ]);
    } else {
      body = Stack(children: [
        Positioned.fill(child: pages),
        if (_chrome) Positioned(left: 0, right: 0, top: 0, child: ColoredBox(color: const Color(0x99000000), child: header)),
        if (_chrome && ref.caption.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: widget.items[_at].$2 ? 72 : 0,
            child: IgnorePointer(
              child: ColoredBox(
                color: const Color(0x99000000),
                child: SafeArea(
                  top: false,
                  child: Padding(padding: const EdgeInsets.all(14), child: Text(ref.caption, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15))),
                ),
              ),
            ),
          ),
      ]);
    }

    return Scaffold(
      backgroundColor: paper,
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(_at + 1),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(_at - 1),
          const SingleActivator(LogicalKeyboardKey.escape): () => _chrome ? Navigator.of(context).maybePop() : setState(() => _chrome = true),
        },
        child: Focus(autofocus: true, child: body),
      ),
    );
  }
}

/// One picture of the strip at the bottom.
class _Small extends StatefulWidget {
  final MediaRef media;
  final bool video;
  const _Small({required this.media, required this.video});

  @override
  State<_Small> createState() => _SmallState();
}

class _SmallState extends State<_Small> {
  Future<Uint8List>? _bytes;

  @override
  Widget build(BuildContext context) {
    if (widget.video) {
      return Stack(fit: StackFit.expand, children: [
        if (widget.media.thumb.isEmpty) const ColoredBox(color: Brand.charcoal) else Image.memory(base64Decode(widget.media.thumb), fit: BoxFit.cover, gaplessPlayback: true),
        Align(
          alignment: Alignment.bottomLeft,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(5, 10, 5, 3),
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB3000000)])),
            child: Row(children: [
              const Icon(Icons.videocam_rounded, color: Colors.white, size: 14),
              const SizedBox(width: 4),
              Text(formatDuration(Duration(milliseconds: widget.media.durationMs)), style: const TextStyle(color: Colors.white, fontSize: 11.5)),
            ]),
          ),
        ),
      ]);
    }
    return FutureBuilder<Uint8List>(
      future: _bytes ??= Services.of(context).sync.media.bytes(widget.media),
      builder: (_, snap) => snap.hasData
          ? Image.memory(snap.data!, fit: BoxFit.cover, cacheWidth: 160, gaplessPlayback: true, errorBuilder: (_, _, _) => const ColoredBox(color: Brand.charcoal))
          : const ColoredBox(color: Brand.charcoal),
    );
  }
}

class _PhotoPage extends StatefulWidget {
  final MediaRef media;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoom;
  const _PhotoPage({super.key, required this.media, required this.onTap, required this.onZoom});

  @override
  State<_PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<_PhotoPage> {
  Future<Uint8List>? _bytes;
  final _view = TransformationController();
  Offset _tapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _view.addListener(() => widget.onZoom(_view.value.getMaxScaleOnAxis() > 1.02));
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// Zooms in on the spot that was tapped, and back out.
  void _double() {
    if (_view.value.getMaxScaleOnAxis() > 1.02) {
      _view.value = Matrix4.identity();
    } else {
      const k = 2.5;
      _view.value = Matrix4.diagonal3Values(k, k, 1)..setTranslationRaw(-_tapAt.dx * (k - 1), -_tapAt.dy * (k - 1), 0);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: _bytes ??= Services.of(context).sync.media.bytes(widget.media),
        builder: (context, snap) => snap.hasData
            ? GestureDetector(
                onTap: widget.onTap,
                onDoubleTapDown: (d) => _tapAt = d.localPosition,
                onDoubleTap: _double,
                child: InteractiveViewer(
                  transformationController: _view,
                  maxScale: 8,
                  child: SizedBox.expand(child: Hero(tag: widget.media.cacheKey, child: Image.memory(snap.data!, fit: BoxFit.contain))),
                ),
              )
            : Center(
                child: snap.hasError
                    ? Text(tr('Photo load nahi hui', 'Photo did not load'), style: const TextStyle(color: Colors.white70))
                    : const CircularProgressIndicator(color: Colors.white),
              ),
      );
}

/// A view-once video.
class OnceVideo extends StatelessWidget {
  final MediaRef media;
  const OnceVideo({super.key, required this.media});

  @override
  Widget build(BuildContext context) => _VideoPage(media: media, onFull: () {});
}

class _VideoPage extends StatefulWidget {
  final MediaRef media;
  final VoidCallback onFull; // hide everything but the video, and back
  const _VideoPage({super.key, required this.media, required this.onFull});

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  static const _speeds = [1.0, 1.5, 2.0, 0.5];
  VideoPlayerController? _c;
  String? _error;
  bool _started = false;
  int _speed = 0;
  bool _muted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final b = await Services.of(context).sync.media.bytes(widget.media);
      final c = kIsWeb
          ? VideoPlayerController.networkUrl(Uri.dataFromBytes(b, mimeType: widget.media.mime))
          : videoController(await tempFileFor(b, widget.media.cacheKey, 'video.${widget.media.mime.split('/').last}'));
      await c.initialize();
      if (!mounted) return await c.dispose();
      c.addListener(() {
        if (mounted) setState(() {});
      });
      setState(() => _c = c);
      await c.play();
    } catch (e) {
      if (mounted) setState(() => _error = tr('Video chal nahi saki', 'Could not play the video'));
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return Center(child: _error != null ? Text(_error!) : const CircularProgressIndicator(color: Brand.crimson));
    final v = c.value;
    void toggle() => v.isPlaying ? c.pause() : c.play();
    Widget small(IconData icon, String tip, VoidCallback onTap) =>
        IconButton(visualDensity: VisualDensity.compact, tooltip: tip, icon: Icon(icon, color: Colors.white), onPressed: onTap);
    return SafeArea(
      child: Center(
        child: AspectRatio(
          aspectRatio: v.aspectRatio == 0 ? 16 / 9 : v.aspectRatio,
          child: Stack(fit: StackFit.expand, children: [
            GestureDetector(onTap: toggle, onDoubleTap: widget.onFull, child: VideoPlayer(c)),
            if (!v.isPlaying)
              const IgnorePointer(
                child: Center(child: CircleAvatar(radius: 32, backgroundColor: Colors.black54, child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 40))),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB3000000)]),
                ),
                child: Row(children: [
                  small(v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, v.isPlaying ? tr('Rokein', 'Pause') : tr('Chalayein', 'Play'), toggle),
                  Text(formatDuration(v.position), style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                  Expanded(
                    child: VideoProgressIndicator(c,
                        allowScrubbing: true,
                        colors: const VideoProgressColors(playedColor: Colors.white, bufferedColor: Colors.white54, backgroundColor: Colors.white30),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
                  ),
                  Text(formatDuration(v.duration), style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(44, 36), padding: EdgeInsets.zero),
                    onPressed: () {
                      _speed = (_speed + 1) % _speeds.length;
                      c.setPlaybackSpeed(_speeds[_speed]);
                      setState(() {});
                    },
                    child: Text('${_speeds[_speed]}×'),
                  ),
                  small(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, _muted ? tr('Awaaz on', 'Unmute') : tr('Awaaz band', 'Mute'), () {
                    _muted = !_muted;
                    c.setVolume(_muted ? 0 : 1);
                    setState(() {});
                  }),
                  small(Icons.fullscreen_rounded, tr('Poori screen', 'Full screen'), widget.onFull),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
