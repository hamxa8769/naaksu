import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Naaksu's mascot: a small cartoon assassin in the white hood of the logo,
/// with the two linked crimson rings as eyes, a crimson scarf and a tiny
/// dagger on the back. Drawn in code (a 100 x 120 box), so it stays sharp.
class MascotPose {
  final double walk; // leg swing phase (radians); used while [walking]
  final bool walking;
  final double wave; // right arm raised and waving, 0 to 1
  final double wavePhase;
  final double blink; // 0 open, 1 shut
  final double talk; // mouth open, 0 to 1
  final double bob; // body up and down, -1 to 1
  final double look; // eyes look left (-1) or right (1)
  const MascotPose({
    this.walk = 0,
    this.walking = false,
    this.wave = 0,
    this.wavePhase = 0,
    this.blink = 0,
    this.talk = 0,
    this.bob = 0,
    this.look = 0,
  });
}

class MascotPainter extends CustomPainter {
  final MascotPose p;
  MascotPainter(this.p);

  static const _white = Color(0xFFF7F4F2);
  static const _shade = Color(0xFFD9D2CF);

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width / 100, size.height / 120);
    canvas.translate((size.width - 100 * s) / 2, (size.height - 120 * s) / 2);
    canvas.scale(s);

    final swing = p.walking ? sin(p.walk) : 0.0;
    final lift = p.walking ? (cos(p.walk * 2).abs() * 2.5) : 0.0;
    final dy = p.bob * 1.6 - lift;

    // Shadow on the ground.
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 115), width: 46 - lift * 2, height: 7),
        Paint()..color = Colors.black.withValues(alpha: 0.28));

    // Legs and feet.
    final leg = Paint()
      ..color = Brand.charcoal
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (final (x, dir) in [(43.0, 1.0), (57.0, -1.0)]) {
      final a = swing * 0.5 * dir;
      final hip = Offset(x, 99 + dy);
      final foot = hip + Offset(sin(a) * 11, cos(a) * 11);
      canvas.drawLine(hip, foot, leg);
      canvas.drawOval(Rect.fromCenter(center: foot + Offset(dir > 0 ? -1 : 1, 1.5), width: 11, height: 6), Paint()..color = Brand.charcoal);
    }

    canvas.save();
    canvas.translate(0, dy);

    // Body: a little cloak.
    final body = Path()
      ..moveTo(33, 68)
      ..lineTo(67, 68)
      ..quadraticBezierTo(73, 84, 73, 99)
      ..quadraticBezierTo(50, 104, 27, 99)
      ..quadraticBezierTo(27, 84, 33, 68)
      ..close();
    canvas.drawPath(body, Paint()..color = _white);
    canvas.drawPath(
        Path()
          ..moveTo(50, 70)
          ..lineTo(50, 101),
        Paint()
          ..color = _shade
          ..strokeWidth = 1.4
          ..style = PaintingStyle.stroke);
    // Belt.
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(29.5, 86, 41, 5), const Radius.circular(2.5)), Paint()..color = Brand.charcoal);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(46, 85, 8, 7), const Radius.circular(2)), Paint()..color = Brand.crimson);

    // A little dagger in its sheath at the left hip.
    canvas.save();
    canvas.translate(33, 92);
    canvas.rotate(0.5);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-2.6, 0, 5.2, 14), const Radius.circular(2.6)), Paint()..color = Brand.charcoal);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-5.5, -2.5, 11, 3), const Radius.circular(1.5)), Paint()..color = Brand.crimson);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-1.8, -8.5, 3.6, 6.5), const Radius.circular(1.5)), Paint()..color = const Color(0xFF5A3E36));
    canvas.drawCircle(const Offset(0, -9.5), 2.2, Paint()..color = Brand.crimson);
    canvas.restore();

    // Left arm, swinging a little as he walks.
    _arm(canvas, const Offset(31, 75), 0.3 - swing * 0.35);

    // Scarf with a tail that flutters.
    final flutter = sin(p.walk * 1.5 + p.bob * 2) * 3;
    final tail = Path()
      ..moveTo(60, 70)
      ..quadraticBezierTo(70 + flutter, 74, 74 + flutter, 82)
      ..lineTo(68 + flutter, 83)
      ..quadraticBezierTo(64, 77, 56, 72)
      ..close();
    canvas.drawPath(tail, Paint()..color = const Color(0xFFB8202C));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(31, 64, 38, 8), const Radius.circular(4)), Paint()..color = Brand.crimson);

    // Head: the hood from the logo, a bit rounder.
    final hood = Path()
      ..moveTo(50, 4)
      ..cubicTo(36, 14, 18, 30, 18, 50)
      ..cubicTo(18, 62, 28, 70, 50, 70)
      ..cubicTo(72, 70, 82, 62, 82, 50)
      ..cubicTo(82, 30, 64, 14, 50, 4)
      ..close();
    canvas.drawPath(hood, Paint()..color = _white);
    // Hood fold.
    canvas.drawPath(
        Path()
          ..moveTo(50, 6)
          ..quadraticBezierTo(47, 20, 50, 28),
        Paint()
          ..color = _shade
          ..strokeWidth = 1.6
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round);

    // Face opening.
    final face = Path()
      ..moveTo(50, 28)
      ..cubicTo(36, 32, 28, 42, 28, 52)
      ..cubicTo(28, 61, 37, 66, 50, 66)
      ..cubicTo(63, 66, 72, 61, 72, 52)
      ..cubicTo(72, 42, 64, 32, 50, 28)
      ..close();
    canvas.drawPath(face, Paint()..color = Brand.charcoal);

    // Eyes: the two linked rings, glowing; they squash shut to blink.
    final open = 1 - p.blink.clamp(0, 1) * 0.92;
    final glow = Paint()
      ..color = Brand.crimson.withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final x in [42.5, 57.5]) {
      final c = Offset(x + p.look * 1.2, 48);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, open);
      canvas.drawCircle(Offset.zero, 6.5, glow);
      canvas.drawCircle(
          Offset.zero,
          5.6,
          Paint()
            ..color = Brand.crimson
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6);
      canvas.drawCircle(Offset(p.look * 1.6, 0.6), 2.1, Paint()..color = Colors.white);
      canvas.restore();
    }

    // Cheeks.
    for (final x in [35.0, 65.0]) {
      canvas.drawCircle(Offset(x, 57), 2.6, Paint()..color = Brand.crimson.withValues(alpha: 0.35));
    }

    // Mouth: a smile, or open while talking.
    final mouth = Paint()..color = _white;
    if (p.talk > 0.05) {
      canvas.drawOval(Rect.fromCenter(center: const Offset(50, 59.5), width: 6 + p.talk * 1.5, height: 1.8 + p.talk * 4.2), mouth);
    } else {
      canvas.drawArc(
          Rect.fromCenter(center: const Offset(50, 57), width: 8, height: 5),
          0.25,
          pi - 0.5,
          false,
          mouth
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round);
    }

    // Right arm last, so a wave shows in front of the hood.
    final raise = Curves.easeOut.transform(p.wave.clamp(0, 1));
    final wag = sin(p.wavePhase) * 0.35 * raise;
    _arm(canvas, const Offset(69, 75), -0.3 + swing * 0.35 - raise * 2.4 + wag);
    canvas.restore();
  }

  /// An arm from [shoulder], turned by [angle] (0 = straight down).
  void _arm(Canvas canvas, Offset shoulder, double angle) {
    canvas.save();
    canvas.translate(shoulder.dx, shoulder.dy);
    canvas.rotate(angle);
    final sleeve = RRect.fromRectAndRadius(const Rect.fromLTWH(-4.5, -2, 9, 17), const Radius.circular(4.5));
    canvas.drawRRect(sleeve, Paint()..color = _shade);
    canvas.drawRRect(
        sleeve,
        Paint()
          ..color = const Color(0xFF9E9290)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    canvas.drawCircle(const Offset(0, 17), 4.6, Paint()..color = Brand.charcoal);
    canvas.restore();
  }

  @override
  bool shouldRepaint(MascotPainter old) => true;
}

/// The mascot with a speech bubble: he walks in, waves, and says [message]
/// letter by letter, moving his mouth. A new message makes him hop and talk
/// again. [compact] puts him smaller beside the bubble (phones, later steps).
class NaaksuGuide extends StatefulWidget {
  final String message;
  final double size; // mascot height
  final bool dark; // on the dark brand backdrop
  const NaaksuGuide({super.key, required this.message, this.size = 130, this.dark = true});

  /// No movement at all (widget tests, which wait for animations to end).
  static bool still = false;

  @override
  State<NaaksuGuide> createState() => _NaaksuGuideState();
}

class _NaaksuGuideState extends State<NaaksuGuide> with TickerProviderStateMixin {
  late final AnimationController _clock; // drives the idle, walk and talk loops
  late final AnimationController _enter; // walking in from the left
  late final AnimationController _wave;
  late final AnimationController _blink;
  late final AnimationController _hop;
  Timer? _blinkTimer, _typeTimer;
  int _shown = 0; // letters of the message shown so far
  final _rnd = Random();

  bool get _still => NaaksuGuide.still || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this, duration: const Duration(seconds: 60));
    if (!NaaksuGuide.still) _clock.repeat();
    _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
    _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
    _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 170));
    _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    if (!NaaksuGuide.still) _scheduleBlink();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (_still) {
        _enter.value = 1;
        _shown = widget.message.length;
        setState(() {});
        return;
      }
      await _enter.forward();
      if (!mounted) return;
      _wave.forward(from: 0);
      _type();
    });
  }

  @override
  void didUpdateWidget(NaaksuGuide old) {
    super.didUpdateWidget(old);
    if (old.message != widget.message) {
      if (_still || _enter.value < 1) {
        _shown = _still ? widget.message.length : 0;
        return;
      }
      _hop.forward(from: 0);
      _type();
    }
  }

  void _type() {
    _typeTimer?.cancel();
    _shown = 0;
    _typeTimer = Timer.periodic(const Duration(milliseconds: 28), (t) {
      if (!mounted) return t.cancel();
      setState(() => _shown = min(_shown + 1, widget.message.length));
      if (_shown >= widget.message.length) t.cancel();
    });
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(Duration(milliseconds: 1800 + _rnd.nextInt(3200)), () async {
      if (!mounted) return;
      await _blink.forward(from: 0);
      if (!mounted) return;
      await _blink.reverse();
      _scheduleBlink();
    });
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _typeTimer?.cancel();
    for (final c in [_clock, _enter, _wave, _blink, _hop]) {
      c.dispose();
    }
    super.dispose();
  }

  MascotPose _pose() {
    final t = _clock.value * 60; // seconds
    final walking = _enter.value > 0 && _enter.value < 1;
    final talking = _shown < widget.message.length && _enter.value >= 1;
    final w = _wave.value;
    return MascotPose(
      walking: walking,
      walk: t * 11,
      wave: w == 0 ? 0 : sin(w * pi).clamp(0, 1) * 1.2,
      wavePhase: t * 14,
      blink: _blink.value,
      talk: talking ? (sin(t * 22).abs() * 0.8 + 0.2) : 0,
      bob: sin(t * 2.6) - sin(_hop.value * pi) * 4,
      look: talking ? 0.6 : sin(t * 0.7) * 0.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.size;
    final text = widget.message.substring(0, min(_shown, widget.message.length));
    return AnimatedBuilder(
      animation: Listenable.merge([_clock, _enter, _wave, _blink, _hop]),
      builder: (context, _) {
        final enter = Curves.easeOutCubic.transform(_enter.value);
        return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Transform.translate(
            offset: Offset(-(1 - enter) * h * 2.2, 0),
            child: SizedBox(width: h * 100 / 120, height: h, child: CustomPaint(painter: MascotPainter(_pose()))),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 250),
              opacity: _enter.value >= 1 ? 1 : 0,
              child: Padding(
                padding: EdgeInsets.only(bottom: h * (h < 110 ? 0.3 : 0.42)),
                child: _Bubble(
                  // The full text sets the size, so the bubble does not jump as letters appear.
                  full: widget.message,
                  shown: text,
                  dark: widget.dark,
                  fontSize: h < 110 ? 13 : 14.5,
                ),
              ),
            ),
          ),
        ]);
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  final String full, shown;
  final bool dark;
  final double fontSize;
  const _Bubble({required this.full, required this.shown, required this.dark, this.fontSize = 14.5});

  @override
  Widget build(BuildContext context) {
    final bg = dark ? Colors.white : Brand.charcoal;
    final fg = dark ? Brand.charcoal : Colors.white;
    final style = TextStyle(color: fg, fontSize: fontSize, height: 1.35, fontWeight: FontWeight.w600);
    return CustomPaint(
      painter: _BubblePainter(bg),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 11, 14, 12),
        child: Stack(children: [
          Opacity(opacity: 0, child: Text(full, style: style)),
          Text(shown, style: style),
        ]),
      ),
    );
  }
}

/// A rounded bubble with a little tail on its bottom left, toward the mascot.
class _BubblePainter extends CustomPainter {
  final Color color;
  _BubblePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16));
    final tail = Path()
      ..moveTo(10, size.height - 14)
      ..lineTo(-8, size.height + 4)
      ..lineTo(22, size.height - 2)
      ..close();
    final paint = Paint()..color = color;
    canvas.drawShadow(Path()..addRRect(r), Colors.black, 4, false);
    canvas.drawRRect(r, paint);
    canvas.drawPath(tail, paint);
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.color != color;
}
