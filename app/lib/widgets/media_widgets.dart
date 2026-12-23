import 'dart:async';

import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db_chats.dart';
import '../data/media.dart';
import '../data/prefs.dart';
import '../data/session.dart';
import '../theme.dart';
import '../l10n.dart';
import 'files_io.dart' if (dart.library.js_interop) 'files_web.dart';

String formatDuration(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Loads attachment bytes once per widget (from cache, else download+decrypt).
mixin _MediaLoader<T extends StatefulWidget> on State<T> {
  Future<Uint8List>? _bytes;
  MediaRef get mediaRef;

  Future<Uint8List> get bytes => _bytes ??= Services.of(context).sync.media.bytes(mediaRef);
}

/// The inside of a voice-note bubble: play/pause, progress, length.
class VoiceNote extends StatefulWidget {
  final MediaRef media;
  final Color color;
  final Color meta;
  const VoiceNote({super.key, required this.media, required this.color, required this.meta});

  @override
  State<VoiceNote> createState() => _VoiceNoteState();
}

class _VoiceNoteState extends State<VoiceNote> with _MediaLoader {
  @override
  MediaRef get mediaRef => widget.media;

  final _player = AudioPlayer();
  final _subs = <StreamSubscription>[];
  PlayerState _state = PlayerState.stopped;
  Duration _pos = Duration.zero;
  Duration? _len;
  bool _loading = false;
  String? _error;
  double _speed = 1;

  Future<void> _nextSpeed() async {
    final s = _speed == 1 ? 1.5 : (_speed == 1.5 ? 2.0 : 1.0);
    setState(() => _speed = s);
    await _player.setPlaybackRate(s);
  }

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_player.onPlayerStateChanged.listen((s) => setState(() => _state = s)))
      ..add(_player.onPositionChanged.listen((p) => setState(() => _pos = p)))
      ..add(_player.onDurationChanged.listen((d) => setState(() => _len = d)))
      ..add(_player.onPlayerComplete.listen((_) => setState(() => _pos = Duration.zero)));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_state == PlayerState.playing) {
      await _player.pause();
      return;
    }
    if (_state == PlayerState.paused) {
      await _player.resume();
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final b = await bytes;
      await _player.play(BytesSource(b, mimeType: widget.media.mime));
      if (_speed != 1) await _player.setPlaybackRate(_speed);
    } catch (e) {
      setState(() => _error = tr('Chal nahi saka', 'Could not play'));
      _bytes = null;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _len ?? Duration(milliseconds: widget.media.durationMs);
    final progress = total.inMilliseconds == 0 ? 0.0 : (_pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    final playing = _state == PlayerState.playing;
    return SizedBox(
      width: 230,
      child: Row(children: [
        SizedBox(
          width: 40,
          height: 40,
          child: _loading
              ? Padding(padding: const EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2.4, color: widget.color))
              : IconButton(
                  padding: EdgeInsets.zero,
                  icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 32, color: widget.color),
                  onPressed: _toggle,
                ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 6),
            _Wave(progress: progress, color: widget.color, seed: widget.media.cacheKey.hashCode, wave: widget.media.wave),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: Text(
                  _error ?? formatDuration(playing || _pos > Duration.zero ? _pos : total),
                  style: TextStyle(fontSize: 11.5, color: _error != null ? Brand.crimson : widget.meta),
                ),
              ),
              if (playing || _speed != 1)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _nextSpeed,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                    child: Text('${_speed == 1.5 ? '1.5' : _speed.toInt()}x',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: widget.color)),
                  ),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// The recording's loudness bars (older notes without them get a fixed pattern).
class _Wave extends StatelessWidget {
  final double progress;
  final Color color;
  final int seed;
  final String wave;
  const _Wave({required this.progress, required this.color, required this.seed, this.wave = ''});

  double _height(int i, int bars) {
    if (wave.isEmpty) return 4.0 + ((seed >> (i % 24)) ^ (i * 7)) % 17;
    final v = (wave.codeUnitAt(i * wave.length ~/ bars) - 97).clamp(0, 25);
    return 3 + v * 0.75;
  }

  @override
  Widget build(BuildContext context) {
    const bars = 32;
    return SizedBox(
      height: 22,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        for (var i = 0; i < bars; i++)
          Expanded(
            child: Center(
              child: Container(
                width: 2.6,
                height: _height(i, bars),
                decoration: BoxDecoration(
                  color: (i / bars) <= progress ? color : color.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A photo from an encrypted attachment; tap for full screen.
/// Settings → Storage and data → auto-download: may media of this kind
/// download by itself on the current network?
Future<bool> autoDownloadAllowed(String kind) async {
  final policy = Prefs.autoFor(kind).value;
  if (policy == 'always') return true;
  if (policy == 'never') return false;
  try {
    final nets = await Connectivity().checkConnectivity();
    return nets.contains(ConnectivityResult.wifi) || nets.contains(ConnectivityResult.ethernet);
  } catch (_) {
    return false;
  }
}

/// Fetches an incoming video, voice note or document ahead of the tap when
/// the auto-download setting allows it.
class MediaPrefetch {
  static final _asked = <String>{};
  static void maybe(BuildContext context, MediaRef ref, String kind) {
    if (!ref.uploaded || !_asked.add(ref.cacheKey)) return;
    final store = Services.of(context).sync.media;
    autoDownloadAllowed(kind).then((ok) {
      if (ok) store.bytes(ref).catchError((Object _) => Uint8List(0));
    });
  }
}

class EncryptedImage extends StatefulWidget {
  final MediaRef media;
  final double maxHeight;
  final BorderRadius radius;

  /// Someone else's photo: obeys the auto-download setting.
  final bool incoming;

  /// Opens the full-screen viewer; without it, just this photo.
  final VoidCallback? onOpen;
  const EncryptedImage({super.key, required this.media, this.maxHeight = 320, this.radius = BorderRadius.zero, this.onOpen, this.incoming = false});

  @override
  State<EncryptedImage> createState() => _EncryptedImageState();
}

class _EncryptedImageState extends State<EncryptedImage> with _MediaLoader {
  @override
  MediaRef get mediaRef => widget.media;

  bool? _allowed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_allowed != null) return;
    if (!widget.incoming) {
      _allowed = true;
      return;
    }
    final db = Services.of(context).db;
    () async {
      final have = await db.hasMedia(widget.media.blob ?? widget.media.local ?? '');
      final ok = have || await autoDownloadAllowed('image');
      if (mounted) setState(() => _allowed = ok);
    }();
  }

  @override
  Widget build(BuildContext context) {
    if (_allowed == null) return _placeholder(null, '');
    if (_allowed == false) {
      return GestureDetector(
        onTap: () => setState(() => _allowed = true),
        child: _placeholder(Icons.download_rounded, fileSize(widget.media.size)),
      );
    }
    return FutureBuilder<Uint8List>(
      future: bytes,
      builder: (context, snap) {
        if (snap.hasError) {
          return _placeholder(Icons.broken_image_outlined, tr('Photo load nahi hui', 'Photo did not load'));
        }
        if (!snap.hasData) return _placeholder(null, '');
        return GestureDetector(
          onTap: widget.onOpen ??
              () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => MediaViewer(items: [(widget.media, false, '')], start: 0),
                  )),
          child: Hero(
            tag: widget.media.cacheKey,
            child: ClipRRect(
              borderRadius: widget.radius,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: widget.maxHeight, minWidth: 160),
                child: Image.memory(snap.data!, fit: BoxFit.cover, gaplessPlayback: true),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder(IconData? icon, String text) => ClipRRect(
        borderRadius: widget.radius,
        child: Container(
          width: 220,
          height: 180,
          color: Colors.black12,
          alignment: Alignment.center,
          child: icon == null
              ? const CircularProgressIndicator(strokeWidth: 2.4)
              : Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon), Text(text)]),
        ),
      );
}

String fileSize(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / 1024 / 1024).toStringAsFixed(bytes < 10 * 1024 * 1024 ? 1 : 0)} MB';

/// A video in a chat: its preview (or a dark tile), length and size.
class VideoTile extends StatelessWidget {
  final MediaRef media;
  final BorderRadius radius;
  final VoidCallback onOpen;
  const VideoTile({super.key, required this.media, required this.onOpen, this.radius = BorderRadius.zero});

  @override
  Widget build(BuildContext context) {
    Uint8List? thumb;
    try {
      if (media.thumb.isNotEmpty) thumb = base64Decode(media.thumb);
    } catch (_) {}
    return GestureDetector(
      onTap: onOpen,
      child: ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          width: 240,
          height: 180,
          child: Stack(fit: StackFit.expand, children: [
            if (thumb != null)
              Image.memory(thumb, fit: BoxFit.cover, gaplessPlayback: true)
            else
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2A2C38), Color(0xFF111218)]))),
            const Center(
              child: CircleAvatar(radius: 26, backgroundColor: Colors.black54, child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34)),
            ),
            Positioned(
              left: 8,
              bottom: 6,
              child: Row(children: [
                const Icon(Icons.videocam_rounded, color: Colors.white, size: 16),
                const SizedBox(width: 4),
                Text(
                  [if (media.durationMs > 0) formatDuration(Duration(milliseconds: media.durationMs)), fileSize(media.size)].join(' · '),
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600, shadows: [Shadow(blurRadius: 4)]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A document in a chat: icon, name, size; tap to open it.
class FileTile extends StatefulWidget {
  final MediaRef media;
  final Color meta;
  const FileTile({super.key, required this.media, required this.meta});

  static IconData iconFor(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'pdf' => Icons.picture_as_pdf_rounded,
      'doc' || 'docx' || 'odt' || 'txt' || 'rtf' => Icons.description_rounded,
      'xls' || 'xlsx' || 'csv' || 'ods' => Icons.table_chart_rounded,
      'ppt' || 'pptx' || 'odp' => Icons.slideshow_rounded,
      'zip' || 'rar' || '7z' => Icons.folder_zip_rounded,
      'mp3' || 'm4a' || 'wav' || 'ogg' || 'aac' => Icons.audiotrack_rounded,
      'apk' => Icons.android_rounded,
      _ => Icons.insert_drive_file_rounded,
    };
  }

  @override
  State<FileTile> createState() => _FileTileState();
}

class _FileTileState extends State<FileTile> with _MediaLoader {
  @override
  MediaRef get mediaRef => widget.media;
  bool _busy = false;

  String get _name => widget.media.name.isEmpty ? 'file' : widget.media.name;

  Future<void> _do(Future<void> Function(Uint8List) job) async {
    setState(() => _busy = true);
    try {
      await job(await bytes);
    } catch (e) {
      _bytes = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('File nahi khul saki: $e', 'Could not open the file: $e'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() => _do((b) async {
        final path = await tempFileFor(b, widget.media.cacheKey, _name);
        if (path.isEmpty || !await openWithSystem(path)) {
          // Nothing on this device opens it (or the browser): offer to save.
          await saveCopy(b, _name);
        }
      });

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _busy ? null : _open,
        child: Container(
          width: 250,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(FileTile.iconFor(_name), size: 34, color: Brand.crimson),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(fileSize(widget.media.size), style: TextStyle(fontSize: 12, color: widget.meta)),
              ]),
            ),
            SizedBox(
              width: 40,
              child: _busy
                  ? const Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2.4))
                  : IconButton(
                      tooltip: tr('Save karein', 'Save'),
                      icon: Icon(Icons.download_rounded, color: widget.meta),
                      onPressed: () => _do((b) async {
                        final saved = await saveCopy(b, _name);
                        if (saved && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Save ho gayi', 'Saved'))));
                        }
                      }),
                    ),
            ),
          ]),
        ),
      );
}

/// Photos and videos of a chat, full screen: swipe between them, pinch to
/// zoom, save a copy.
class MediaViewer extends StatefulWidget {
  final List<(MediaRef, bool video, String title)> items;
  final int start;
  const MediaViewer({super.key, required this.items, required this.start});

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer> {
  late final _pages = PageController(initialPage: widget.start);
  late int _at = widget.start;

  Future<void> _save() async {
    final (ref, video, _) = widget.items[_at];
    final ext = ref.mime.split('/').last.replaceAll('jpeg', 'jpg').replaceAll('quicktime', 'mov');
    final name = ref.name.isNotEmpty ? ref.name : 'naaksu-${DateTime.now().millisecondsSinceEpoch}.$ext';
    try {
      final b = await Services.of(context).sync.media.bytes(ref);
      if (await saveCopy(b, name) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Save ho gayi', 'Saved'))));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(widget.items[_at].$3, style: const TextStyle(color: Colors.white, fontSize: 17)),
          actions: [
            if (widget.items.length > 1)
              Center(child: Text('${_at + 1} / ${widget.items.length}', style: const TextStyle(color: Colors.white70))),
            IconButton(tooltip: tr('Save karein', 'Save'), icon: const Icon(Icons.download_rounded), onPressed: _save),
          ],
        ),
        body: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowRight): () => _pages.nextPage(duration: const Duration(milliseconds: 200), curve: Curves.easeOut),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _pages.previousPage(duration: const Duration(milliseconds: 200), curve: Curves.easeOut),
          },
          child: Focus(
            autofocus: true,
            child: PageView.builder(
              controller: _pages,
              itemCount: widget.items.length,
              onPageChanged: (i) => setState(() => _at = i),
              itemBuilder: (_, i) {
                final (ref, video, _) = widget.items[i];
                return video ? _VideoPage(media: ref, key: ValueKey(ref.cacheKey)) : _PhotoPage(media: ref, key: ValueKey(ref.cacheKey));
              },
            ),
          ),
        ),
      );
}

class _PhotoPage extends StatefulWidget {
  final MediaRef media;
  const _PhotoPage({super.key, required this.media});

  @override
  State<_PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<_PhotoPage> with _MediaLoader {
  @override
  MediaRef get mediaRef => widget.media;

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: bytes,
        builder: (context, snap) => snap.hasData
            ? InteractiveViewer(maxScale: 6, child: Center(child: Hero(tag: widget.media.cacheKey, child: Image.memory(snap.data!))))
            : Center(
                child: snap.hasError
                    ? Text(tr('Photo load nahi hui', 'Photo did not load'), style: const TextStyle(color: Colors.white70))
                    : const CircularProgressIndicator(color: Colors.white),
              ),
      );
}

class _VideoPage extends StatefulWidget {
  final MediaRef media;
  const _VideoPage({super.key, required this.media});

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> with _MediaLoader {
  @override
  MediaRef get mediaRef => widget.media;
  VideoPlayerController? _c;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final b = await bytes;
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
    if (c == null) {
      return Center(
        child: _error != null ? Text(_error!, style: const TextStyle(color: Colors.white70)) : const CircularProgressIndicator(color: Colors.white),
      );
    }
    final v = c.value;
    return GestureDetector(
      onTap: () => v.isPlaying ? c.pause() : c.play(),
      child: Stack(children: [
        Center(child: AspectRatio(aspectRatio: v.aspectRatio == 0 ? 16 / 9 : v.aspectRatio, child: VideoPlayer(c))),
        if (!v.isPlaying)
          const Center(child: CircleAvatar(radius: 32, backgroundColor: Colors.black54, child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 40))),
        Positioned(
          left: 12,
          right: 12,
          bottom: 16,
          child: SafeArea(
            child: Row(children: [
              Text(formatDuration(v.position), style: const TextStyle(color: Colors.white)),
              Expanded(child: VideoProgressIndicator(c, allowScrubbing: true, padding: const EdgeInsets.symmetric(horizontal: 10))),
              Text(formatDuration(v.duration), style: const TextStyle(color: Colors.white)),
            ]),
          ),
        ),
      ]),
    );
  }
}
