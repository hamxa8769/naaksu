import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/rich.dart';
import '../l10n.dart';
import '../theme.dart';
import 'mascot.dart';

/// Naaksu's own stickers and emoji: him, in a pose, with something around
/// him. Nothing is downloaded: both phones draw them from the name.
MascotPose _pose(String id, double t) {
  final s = sin(t * 2 * pi), beat = sin(t * 4 * pi);
  return switch (id) {
    'salam' => MascotPose(wave: 1, wavePhase: t * 4 * pi, bob: s, yaw: 0.1),
    'love' => MascotPose(arms: 0.9 + 0.1 * s, wavePhase: t * 2 * pi, bob: beat, yaw: 0.0),
    'laugh' => MascotPose(talk: 0.6 + 0.4 * beat.abs(), blink: 0.75, bob: beat * 2.5, crouch: 0.25 + 0.15 * beat, lookY: -0.4, yaw: 0.15),
    'sad' => MascotPose(sit: 1, lookY: 0.9, blink: 0.35, bob: s * 0.6, yaw: 0.15),
    'angry' => MascotPose(sword: 1, wavePhase: t * 8 * pi, bob: beat, yaw: 0.25 + 0.04 * beat, lift: 0.3),
    'shock' => MascotPose(surprise: 1, arms: 0.55, air: 0.25 + 0.1 * beat, wavePhase: t * 4 * pi, lift: 0.5, yaw: 0),
    'sleep' => MascotPose(sit: 1, sleep: true, bob: s, yaw: 0.2),
    'party' => MascotPose(arms: 1, talk: 0.7, wavePhase: t * 6 * pi, air: 0.35 * beat.abs(), lift: 0.4 * beat.abs(), yaw: 0.25 * s),
    'yes' => MascotPose(point: const Offset(0.35, -1), lookY: 0.35 * beat, bob: beat, yaw: 0.1),
    'no' => MascotPose(lookX: 0.9 * beat, crouch: 0.1, yaw: 0),
    'attack' => MascotPose(sword: 1, slash: (t * 1.0).clamp(0.02, 1), yaw: 0.45, lift: 0.5, sway: -0.4),
    'run' => MascotPose(walking: true, run: 1, walk: t * 8 * pi, sway: -0.9, lift: 0.75, facing: 1),
    _ => MascotPose(bob: s),
  };
}

/// Wall text on some of them, said the way people here text.
String? _word(String id) => switch (id) {
      'salam' => tr('Salam!', 'Hi!'),
      'laugh' => 'Haha!',
      'yes' => tr('Haan!', 'Yes!'),
      'no' => tr('Nahi!', 'No!'),
      'run' => tr('Aa raha hoon!', 'On my way!'),
      'party' => tr('Mubarak!', 'Congrats!'),
      _ => null,
    };

class NaaksuStickerPainter extends CustomPainter {
  final String id;
  final double t; // 0 to 1, loops
  final bool face; // just the head, for emoji
  NaaksuStickerPainter(this.id, this.t, {this.face = false});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final s = size.width / 120;
    canvas.scale(s);
    if (face) {
      canvas.translate(60, 60);
      canvas.scale(2.45);
      canvas.translate(-60, id == 'sleep' || id == 'sad' ? -66 : -45);
    }
    canvas.save();
    canvas.translate(10, face ? 0 : 4);
    if (!face && _word(id) != null) {
      // Room for the word above his hood.
      canvas.translate(50, 114);
      canvas.scale(0.86);
      canvas.translate(-50, -114);
    }
    MascotPainter(_pose(id, face ? 0.12 : t)).paint(canvas, const Size(100, 120));
    canvas.restore();
    _around(canvas);
    final w = face ? null : _word(id);
    if (w != null) _text(canvas, w, const Offset(60, 9), 17);
    canvas.restore();
  }

  static void _text(Canvas canvas, String s, Offset at, double size) {
    for (final stroke in const [true, false]) {
      final p = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
            text: s,
            style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w900,
                foreground: Paint()
                  ..style = stroke ? PaintingStyle.stroke : PaintingStyle.fill
                  ..strokeWidth = 4.5
                  ..strokeJoin = StrokeJoin.round
                  ..color = stroke ? Colors.white : Brand.crimson)),
      )..layout();
      p.paint(canvas, at - Offset(p.width / 2, p.height / 2));
      p.dispose();
    }
  }

  static void _heart(Canvas canvas, Offset c, double r, double alpha) {
    final path = Path()
      ..moveTo(c.dx, c.dy + r)
      ..cubicTo(c.dx - r * 1.9, c.dy - r * 0.3, c.dx - r * 0.8, c.dy - r * 1.5, c.dx, c.dy - r * 0.45)
      ..cubicTo(c.dx + r * 0.8, c.dy - r * 1.5, c.dx + r * 1.9, c.dy - r * 0.3, c.dx, c.dy + r)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFFF4D67).withValues(alpha: alpha));
  }

  void _around(Canvas canvas) {
    switch (id) {
      case 'love':
        if (face) {
          _heart(canvas, const Offset(37, 31), 6.5, 1);
          _heart(canvas, const Offset(85, 34), 5, 1);
          return;
        }
        for (var i = 0; i < 4; i++) {
          final u = (t + i / 4) % 1;
          _heart(canvas, Offset(const [16.0, 104.0, 28.0, 94.0][i] + sin(u * 6 + i) * 3, (face ? 62 : 74) - u * 46), 4.5 + i % 2 * 2, sin(u * pi).clamp(0, 1));
        }
      case 'sad':
        for (final x in const [54.0, 67.0]) {
          final u = (t * 1.0 + (x > 60 ? 0.5 : 0)) % 1;
          canvas.drawOval(Rect.fromCenter(center: Offset(x + 2, 66 + u * 18), width: 2.8, height: 4.2), Paint()..color = const Color(0xFF63C7FF).withValues(alpha: 1 - u));
        }
      case 'angry':
        final p = Paint()
          ..color = Brand.crimson
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        for (final a in const [0.0, 1.57, 3.14, 4.71]) {
          final d = Offset(cos(a + 0.78), sin(a + 0.78));
          canvas.drawLine(const Offset(33, 20) + d * 2.4, const Offset(33, 20) + d * (6 + sin(t * 4 * pi)), p);
        }
      case 'shock':
        final p = Paint()
          ..color = const Color(0xFFFFC53D)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 7; i++) {
          final a = pi + i * pi / 6;
          final d = Offset(cos(a), sin(a));
          canvas.drawLine(const Offset(60, 38) + d * 33, const Offset(60, 38) + d * (39 + 2 * sin(t * 4 * pi + i)), p);
        }
      case 'sleep':
        for (var i = 0; i < 3; i++) {
          final u = (t + i / 3) % 1;
          _text(canvas, 'z', Offset(82 + u * 18, 46 - u * 34), 9 + u * 8);
        }
      case 'party':
        const colors = [Brand.crimson, Brand.mint, Color(0xFFFFC53D), Color(0xFF6C8CFF)];
        for (var i = 0; i < 16; i++) {
          final u = (t + i * 0.37) % 1;
          canvas.save();
          canvas.translate((i * 37 % 112) + 4 + sin(u * 7 + i) * 4, 4 + u * 104);
          canvas.rotate(u * 9 + i);
          canvas.drawRect(const Rect.fromLTWH(-2, -1.2, 4, 2.4), Paint()..color = colors[i % 4].withValues(alpha: 1 - u * 0.6));
          canvas.restore();
        }
      case 'run':
        final p = Paint()
          ..color = Colors.grey.withValues(alpha: 0.6)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 4; i++) {
          final u = (t * 2 + i / 4) % 1;
          canvas.drawLine(Offset(26 - u * 18, 62 + i * 13), Offset(14 - u * 18, 62 + i * 13), p);
        }
      default:
    }
  }

  @override
  bool shouldRepaint(NaaksuStickerPainter old) => old.t != t || old.id != id;
}

/// A sticker in a chat: he moves for a few seconds, then rests. Tap: again.
class NaaksuStickerView extends StatefulWidget {
  final String id;
  final double size;
  final bool live;
  const NaaksuStickerView({super.key, required this.id, this.size = 150, this.live = true});

  @override
  State<NaaksuStickerView> createState() => _NaaksuStickerViewState();
}

class _NaaksuStickerViewState extends State<NaaksuStickerView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.id == 'attack' ? 1700 : 2000));

  @override
  void initState() {
    super.initState();
    if (widget.live && !NaaksuGuide.still) _play();
  }

  void _play() => _c.repeat(count: 3).orCancel.catchError((_) {});

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // At rest: a moment that shows what it is about.
  double get _rest => widget.id == 'attack' ? 0.52 : 0.2;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Naaksu ${widget.id}',
        image: true,
        child: GestureDetector(
          onTap: widget.live ? _play : null,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) =>
                  CustomPaint(size: Size(widget.size, widget.size * 1.03), painter: NaaksuStickerPainter(widget.id, _c.isAnimating ? _c.value : _rest)),
            ),
          ),
        ),
      );
}

/// An emoji, ordinary or one of Naaksu's ("n:love").
class EmojiView extends StatelessWidget {
  final String emoji;
  final double size;
  const EmojiView(this.emoji, {super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    final id = Sticker.naaksuId(emoji);
    if (id == null) return Text(emoji, style: TextStyle(fontSize: size));
    return Semantics(
      label: 'Naaksu $id',
      image: true,
      child: SizedBox.square(dimension: size * 1.25, child: ClipRect(child: CustomPaint(painter: NaaksuStickerPainter(id, 0.2, face: true)))),
    );
  }
}
