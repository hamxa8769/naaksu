import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

import '../data/media.dart';
import '../data/session.dart';
import '../theme.dart';
import '../l10n.dart';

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
            _Wave(progress: progress, color: widget.color, seed: widget.media.cacheKey.hashCode),
            const SizedBox(height: 4),
            Text(
              _error ?? formatDuration(playing || _pos > Duration.zero ? _pos : total),
              style: TextStyle(fontSize: 11.5, color: _error != null ? Brand.crimson : widget.meta),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// A fixed, pseudo-random waveform (the real one would need decoding).
class _Wave extends StatelessWidget {
  final double progress;
  final Color color;
  final int seed;
  const _Wave({required this.progress, required this.color, required this.seed});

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
                height: 4 + ((seed >> (i % 24)) ^ (i * 7)) % 17,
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
class EncryptedImage extends StatefulWidget {
  final MediaRef media;
  final double maxHeight;
  final BorderRadius radius;
  const EncryptedImage({super.key, required this.media, this.maxHeight = 320, this.radius = BorderRadius.zero});

  @override
  State<EncryptedImage> createState() => _EncryptedImageState();
}

class _EncryptedImageState extends State<EncryptedImage> with _MediaLoader {
  @override
  MediaRef get mediaRef => widget.media;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: bytes,
      builder: (context, snap) {
        if (snap.hasError) {
          return _placeholder(Icons.broken_image_outlined, tr('Photo load nahi hui', 'Photo did not load'));
        }
        if (!snap.hasData) return _placeholder(null, '');
        return GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => _FullImage(bytes: snap.data!, tag: widget.media.cacheKey),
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

class _FullImage extends StatelessWidget {
  final Uint8List bytes;
  final String tag;
  const _FullImage({required this.bytes, required this.tag});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Center(
          child: InteractiveViewer(
            maxScale: 5,
            child: Hero(tag: tag, child: Image.memory(bytes)),
          ),
        ),
      );
}
