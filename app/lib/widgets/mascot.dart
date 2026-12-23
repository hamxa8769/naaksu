import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme.dart';
import 'mascot_voice.dart';

/// What the signup screen tells the mascot: where the pointer is, taps, and
/// typing. Letters someone typed and then deleted are sent to [cuts], and the
/// mascot slices them with his sword.
class MascotSignals {
  static final pointer = ValueNotifier<Offset?>(null); // global position
  static final taps = StreamController<Offset>.broadcast();
  static final typed = ValueNotifier<int>(0); // counts key presses
  static final cuts = StreamController<String>.broadcast();

  /// Watches [c] for typing and deletions. Returns a function that stops.
  static VoidCallback watch(TextEditingController c) {
    var before = c.text;
    void changed() {
      final now = c.text;
      if (now == before) return;
      if (now.length < before.length) {
        // The deleted part: what is left after the shared start and end.
        var start = 0;
        while (start < now.length && now[start] == before[start]) {
          start++;
        }
        var end = 0;
        while (end < now.length - start && now[now.length - 1 - end] == before[before.length - 1 - end]) {
          end++;
        }
        final gone = before.substring(start, before.length - end).trim();
        if (gone.isNotEmpty) cuts.add(gone.length > 10 ? gone.substring(gone.length - 10) : gone);
      }
      typed.value++;
      before = now;
    }

    c.addListener(changed);
    return () => c.removeListener(changed);
  }
}

/// Naaksu's mascot: a small cartoon assassin in the white hood of the logo,
/// with the two linked crimson rings as eyes, a crimson scarf, a dagger at
/// the hip and a sword he draws when you type. Drawn in code (a 100 x 120
/// box), so it stays sharp.
class MascotPose {
  final double walk; // leg swing phase (radians); used while [walking]
  final bool walking;
  final double wave; // right arm raised and waving, 0 to 1
  final double wavePhase;
  final double blink; // 0 open, 1 shut
  final double talk; // mouth open, 0 to 1
  final double bob; // body up and down
  final double lookX, lookY; // where the eyes look, -1 to 1
  final double sword; // sword drawn and held ready, 0 to 1
  final double slash; // a cut in progress, 0 to 1 (0 = none)
  final double facing; // 1 right, -1 left
  final double surprise; // eyes wide, 0 to 1
  const MascotPose({
    this.walk = 0,
    this.walking = false,
    this.wave = 0,
    this.wavePhase = 0,
    this.blink = 0,
    this.talk = 0,
    this.bob = 0,
    this.lookX = 0,
    this.lookY = 0,
    this.sword = 0,
    this.slash = 0,
    this.facing = 1,
    this.surprise = 0,
  });

  /// The right arm's angle (0 = hanging down, negative = raised outward).
  double armAngle(double swing) {
    if (slash > 0) return slashAngle(slash);
    final raise = Curves.easeOut.transform(wave.clamp(0, 1));
    final idle = -0.3 + swing * 0.35 - raise * 2.4 + sin(wavePhase) * 0.35 * raise;
    final ready = -2.25 + sin(wavePhase * 0.25) * 0.06;
    return idle + (ready - idle) * Curves.easeOut.transform(sword.clamp(0, 1));
  }

  /// A cut: wind up overhead, swing down across in slow motion, recover.
  static double slashAngle(double t) {
    const ready = -2.25, top = -3.05, low = 0.95;
    if (t < 0.22) return ready + (top - ready) * Curves.easeOut.transform(t / 0.22);
    if (t < 0.78) {
      // Fast at the start and end of the swing, slowest in the middle: slow motion.
      final u = (t - 0.22) / 0.56;
      final slow = 0.5 + 4 * pow(u - 0.5, 3).toDouble();
      return top + (low - top) * slow;
    }
    return low + (ready - low) * Curves.easeInOut.transform((t - 0.78) / 0.22);
  }
}

class MascotPainter extends CustomPainter {
  final MascotPose p;
  MascotPainter(this.p);

  static const _white = Color(0xFFF7F4F2);
  static const _shade = Color(0xFFD9D2CF);
  static const _steel = Color(0xFFE3E9F0);

  /// The right shoulder, in the 100 x 120 box.
  static const shoulder = Offset(69, 75);

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width / 100, size.height / 120);
    canvas.translate((size.width - 100 * s) / 2, (size.height - 120 * s) / 2);
    canvas.scale(s);
    if (p.facing < 0) {
      canvas.translate(100, 0);
      canvas.scale(-1, 1);
    }
    final lookX = p.lookX * p.facing;

    final swing = p.walking ? sin(p.walk) : 0.0;
    final lift = p.walking ? (cos(p.walk * 2).abs() * 2.5) : 0.0;
    final dy = p.bob * 1.6 - lift;

    // Shadow on the ground.
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 115), width: 46 - lift * 2, height: 7), Paint()..color = Colors.black.withValues(alpha: 0.28));

    // Legs and feet: wider apart in a fighting stance.
    final stance = p.sword * 3.5;
    final leg = Paint()
      ..color = Brand.charcoal
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (final (x, dir) in [(43.0, 1.0), (57.0, -1.0)]) {
      final a = swing * 0.5 * dir - stance * 0.06 * dir;
      final hip = Offset(x, 99 + dy);
      final foot = hip + Offset(sin(a) * 11, cos(a) * 11);
      canvas.drawLine(hip, foot, leg);
      canvas.drawOval(Rect.fromCenter(center: foot + Offset(dir > 0 ? -1 : 1, 1.5), width: 11, height: 6), Paint()..color = Brand.charcoal);
    }

    canvas.save();
    canvas.translate(0, dy + stance * 0.5);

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
        ..style = PaintingStyle.stroke,
    );
    // Belt.
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(29.5, 86, 41, 5), const Radius.circular(2.5)), Paint()..color = Brand.charcoal);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(46, 85, 8, 7), const Radius.circular(2)), Paint()..color = Brand.crimson);

    // Dagger in its sheath at the left hip.
    canvas.save();
    canvas.translate(33, 92);
    canvas.rotate(0.5);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-2.6, 0, 5.2, 14), const Radius.circular(2.6)), Paint()..color = Brand.charcoal);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-5.5, -2.5, 11, 3), const Radius.circular(1.5)), Paint()..color = Brand.crimson);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-1.8, -8.5, 3.6, 6.5), const Radius.circular(1.5)), Paint()..color = const Color(0xFF5A3E36));
    canvas.drawCircle(const Offset(0, -9.5), 2.2, Paint()..color = Brand.crimson);
    canvas.restore();

    // Left arm, swinging a little as he walks.
    _arm(canvas, const Offset(31, 75), 0.3 - swing * 0.35 + p.sword * 0.25);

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

    // Head: the hood from the logo, a bit rounder; it tilts toward where he looks.
    canvas.save();
    canvas.translate(50, 66);
    canvas.rotate(lookX * 0.06);
    canvas.translate(-50, -66 + p.lookY * 0.8);
    final hood = Path()
      ..moveTo(50, 4)
      ..cubicTo(36, 14, 18, 30, 18, 50)
      ..cubicTo(18, 62, 28, 70, 50, 70)
      ..cubicTo(72, 70, 82, 62, 82, 50)
      ..cubicTo(82, 30, 64, 14, 50, 4)
      ..close();
    canvas.drawPath(hood, Paint()..color = _white);
    canvas.drawPath(
      Path()
        ..moveTo(50, 6)
        ..quadraticBezierTo(47, 20, 50, 28),
      Paint()
        ..color = _shade
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    // Face opening.
    final face = Path()
      ..moveTo(50, 28)
      ..cubicTo(36, 32, 28, 42, 28, 52)
      ..cubicTo(28, 61, 37, 66, 50, 66)
      ..cubicTo(63, 66, 72, 61, 72, 52)
      ..cubicTo(72, 42, 64, 32, 50, 28)
      ..close();
    canvas.drawPath(face, Paint()..color = Brand.charcoal);

    // Eyes: the two linked rings, glowing. They follow the pointer, squash
    // shut to blink, narrow when he fights and open wide when startled.
    final fierce = p.sword * (1 - p.surprise);
    final open = (1 - p.blink.clamp(0, 1) * 0.92) * (1 - fierce * 0.3);
    final big = 1 + p.surprise * 0.25;
    final glow = Paint()
      ..color = Brand.crimson.withValues(alpha: 0.35 + fierce * 0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final x in [42.5, 57.5]) {
      final c = Offset(x + lookX * 1.3, 48 + p.lookY * 0.8);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(big, open * big);
      canvas.drawCircle(Offset.zero, 6.5, glow);
      canvas.drawCircle(
        Offset.zero,
        5.6,
        Paint()
          ..color = Brand.crimson
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      canvas.drawCircle(Offset(lookX * 1.9, 0.4 + p.lookY * 1.6), 2.1 - p.surprise * 0.5, Paint()..color = Colors.white);
      canvas.restore();
    }
    // Brows when fighting.
    if (fierce > 0.05) {
      final brow = Paint()
        ..color = Brand.crimson.withValues(alpha: fierce)
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(const Offset(36.5, 39.5), const Offset(46, 42.5), brow);
      canvas.drawLine(const Offset(63.5, 39.5), const Offset(54, 42.5), brow);
    }

    // Cheeks.
    for (final x in [35.0, 65.0]) {
      canvas.drawCircle(Offset(x, 57), 2.6, Paint()..color = Brand.crimson.withValues(alpha: 0.35));
    }

    // Mouth: talking, startled "o", a fighter's grin, or a smile.
    final mouth = Paint()..color = _white;
    final line = Paint()
      ..color = _white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    if (p.talk > 0.05) {
      canvas.drawOval(Rect.fromCenter(center: const Offset(50, 59.5), width: 6 + p.talk * 1.5, height: 1.8 + p.talk * 4.2), mouth);
    } else if (p.surprise > 0.3) {
      canvas.drawOval(Rect.fromCenter(center: const Offset(50, 59.5), width: 4.5, height: 5), line);
    } else if (fierce > 0.5) {
      canvas.drawPath(
        Path()
          ..moveTo(45.5, 58)
          ..quadraticBezierTo(50, 60.5, 54.5, 57.5),
        line,
      );
    } else {
      canvas.drawArc(Rect.fromCenter(center: const Offset(50, 57), width: 8, height: 5), 0.25, pi - 0.5, false, line);
    }
    canvas.restore();

    // The sword's trail during a cut.
    if (p.slash > 0.24 && p.slash < 0.86) {
      _trail(canvas);
    }

    // Right arm last, so a wave or the sword shows in front of the hood.
    _arm(canvas, shoulder, p.armAngle(swing), sword: max(p.sword, p.slash > 0 ? 1 : 0));
    canvas.restore();
  }

  /// A white arc behind the blade's tip, fading out behind it.
  void _trail(Canvas canvas) {
    final now = MascotPose.slashAngle(p.slash);
    final from = MascotPose.slashAngle(max(0.22, p.slash - 0.25));
    const reach = 50.0; // shoulder to the blade's tip
    Offset tip(double a) => shoulder + Offset(-sin(a), cos(a)) * reach;
    const steps = 14;
    for (var i = 0; i < steps; i++) {
      final a = from + (now - from) * i / steps;
      final b = from + (now - from) * (i + 1) / steps;
      canvas.drawLine(
        tip(a),
        tip(b),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.75 * (i + 1) / steps)
          ..strokeWidth = 1.5 + 4.5 * (i + 1) / steps
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  /// An arm from [at], turned by [angle] (0 = straight down), holding a sword
  /// when [sword] > 0 (it grows out of the hand as he draws it).
  void _arm(Canvas canvas, Offset at, double angle, {double sword = 0}) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(angle);
    final sleeve = RRect.fromRectAndRadius(const Rect.fromLTWH(-4.5, -2, 9, 17), const Radius.circular(4.5));
    canvas.drawRRect(sleeve, Paint()..color = _shade);
    canvas.drawRRect(
      sleeve,
      Paint()
        ..color = const Color(0xFF9E9290)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    if (sword > 0.02) {
      final len = 30 * Curves.easeOut.transform(sword.clamp(0, 1));
      final blade = Path()
        ..moveTo(-1.9, 22)
        ..lineTo(1.9, 22)
        ..lineTo(1.6, 22 + len)
        ..lineTo(0, 25 + len)
        ..lineTo(-1.6, 22 + len)
        ..close();
      canvas.drawPath(blade, Paint()..color = _steel);
      canvas.drawLine(
        Offset(0.6, 23),
        Offset(0.6, 21 + len),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 0.8,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-6, 19.5, 12, 3), const Radius.circular(1.5)), Paint()..color = Brand.crimson);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-1.7, 12, 3.4, 8), const Radius.circular(1.4)), Paint()..color = const Color(0xFF5A3E36));
    }
    canvas.drawCircle(const Offset(0, 17), 4.6, Paint()..color = Brand.charcoal);
    canvas.restore();
  }

  @override
  bool shouldRepaint(MascotPainter old) => true;
}

/// Letters being cut: they hang in the air, the blade passes through them
/// in slow motion, and the two halves fly apart and fade.
class _Cut {
  final String text;
  final double start; // seconds on the clock
  _Cut(this.text, this.start);
  static const seconds = 1.7;
  double progress(double now) => ((now - start) / seconds).clamp(0, 1);
}

/// The mascot with a speech bubble. He walks in, waves and says [message]
/// (letter by letter, and aloud with [voice]). His eyes follow the pointer;
/// a tap startles him and a tap on him makes him jump. While someone types
/// he runs up to [roam] pixels toward the form and draws his sword; letters
/// they delete he slices in slow motion.
class NaaksuGuide extends StatefulWidget {
  final String message;
  final double size; // mascot height
  final bool dark; // on the dark brand backdrop
  final String? voice; // the recorded line to play (see MascotVoice.lines)
  final double roam;
  const NaaksuGuide({super.key, required this.message, this.voice, this.size = 130, this.dark = true, this.roam = 40});

  /// No movement at all (widget tests, which wait for animations to end).
  static bool still = false;

  @override
  State<NaaksuGuide> createState() => _NaaksuGuideState();
}

class _NaaksuGuideState extends State<NaaksuGuide> with TickerProviderStateMixin {
  late final AnimationController _clock; // drives everything that moves
  late final AnimationController _enter; // walking in from the left
  late final AnimationController _wave;
  late final AnimationController _blink;
  late final AnimationController _hop;
  Timer? _blinkTimer, _typeTimer;
  StreamSubscription<String>? _cutSub;
  StreamSubscription<Offset>? _tapSub;
  int _shown = 0; // letters of the message shown so far
  final _rnd = Random();
  final _body = GlobalKey();

  // State that eases toward its target every frame.
  double _last = 0; // clock seconds at the previous frame
  double _x = 0; // how far he has run toward the form
  double _sword = 0;
  double _lookX = 0, _lookY = 0;
  double _surprise = 0;
  double _facing = 1;
  double _typedAt = -100; // clock seconds of the last key press
  double _tappedAt = -100;
  final _cuts = <_Cut>[];

  bool get _still => NaaksuGuide.still || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  double get _now => _clock.value * 600;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this, duration: const Duration(seconds: 600));
    if (!NaaksuGuide.still) _clock.repeat();
    _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
    _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
    _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 170));
    _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    if (!NaaksuGuide.still) _scheduleBlink();
    MascotSignals.typed.addListener(_onTyped);
    _cutSub = MascotSignals.cuts.stream.listen((text) {
      if (_still || _cuts.length > 4) return;
      _typedAt = _now;
      _cuts.add(_Cut(text, _now));
    });
    _tapSub = MascotSignals.taps.stream.listen((_) => _tappedAt = _now);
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

  void _onTyped() => _typedAt = _now;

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
    if (widget.voice != null) MascotVoice.say(widget.voice!);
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

  /// A tap on him: a jump and a wave.
  void _poked() {
    if (_still) return;
    _hop.forward(from: 0);
    _wave.forward(from: 0);
    _tappedAt = _now;
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _typeTimer?.cancel();
    _cutSub?.cancel();
    _tapSub?.cancel();
    MascotSignals.typed.removeListener(_onTyped);
    MascotVoice.stop();
    for (final c in [_clock, _enter, _wave, _blink, _hop]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Moves the easing state one frame on and returns the pose to draw.
  MascotPose _pose() {
    final t = _now;
    var dt = t - _last;
    if (dt < 0 || dt > 0.2) dt = 0.016;
    _last = t;
    double ease(double from, double to, double speed) => from + (to - from) * min(1.0, dt * speed);

    _cuts.removeWhere((c) => c.progress(t) >= 1);
    final cutting = _cuts.isNotEmpty;
    final typing = t - _typedAt < 2.8;

    // Run toward the form while typing, stroll back when it is quiet.
    final target = typing || cutting ? widget.roam : 0.0;
    final before = _x;
    _x = ease(_x, target, typing ? 3.2 : 1.4);
    final moving = (target - _x).abs() > 1.5;
    if (moving) _facing = _x > before ? 1 : -1;
    if (!moving) _facing = ease(_facing, 1, 8) > 0 ? 1 : -1;

    _sword = ease(_sword, typing || cutting ? 1 : 0, typing ? 6 : 2);

    // Eyes follow the pointer.
    var lx = sin(t * 0.7) * 0.4, ly = 0.0;
    final ptr = MascotSignals.pointer.value;
    final box = _body.currentContext?.findRenderObject() as RenderBox?;
    if (ptr != null && box != null && box.hasSize && box.attached) {
      final eyes = box.localToGlobal(Offset(box.size.width * 0.5, box.size.height * 0.4));
      final d = ptr - eyes;
      final len = max(d.distance, 1.0);
      final pull = min(1.0, len / 120);
      lx = d.dx / len * pull;
      ly = d.dy / len * pull;
    }
    if (cutting) {
      lx = 1;
      ly = 0.1;
    }
    _lookX = ease(_lookX, lx, 10);
    _lookY = ease(_lookY, ly, 10);
    _surprise = ease(_surprise, t - _tappedAt < 0.45 ? 1 : 0, 12);

    final walking = (_enter.value > 0 && _enter.value < 1) || moving;
    final talking = (_shown < widget.message.length || MascotVoice.speaking.value) && _enter.value >= 1;
    final w = _wave.value;
    return MascotPose(
      walking: walking,
      walk: t * (moving ? 17 : 11),
      wave: w == 0 || _sword > 0.5 ? 0 : sin(w * pi).clamp(0, 1) * 1.2,
      wavePhase: t * 14,
      blink: _blink.value,
      talk: talking ? (sin(t * 22).abs() * 0.8 + 0.2) : 0,
      bob: sin(t * 2.6) - sin(_hop.value * pi) * 4 - _surprise * 1.5,
      lookX: _lookX,
      lookY: _lookY,
      sword: _sword,
      slash: cutting ? _cuts.first.progress(t).clamp(0.001, 1) : 0,
      facing: _facing,
      surprise: _surprise,
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.size;
    final w = h * 100 / 120;
    final text = widget.message.substring(0, min(_shown, widget.message.length));
    return AnimatedBuilder(
      animation: Listenable.merge([_clock, _enter, _wave, _blink, _hop, MascotVoice.enabled]),
      builder: (context, _) {
        final enter = Curves.easeOutCubic.transform(_enter.value);
        final pose = _pose();
        final now = _now;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Room he has run across (the bubble moves along and gets narrower).
            SizedBox(width: _x),
            Transform.translate(
              offset: Offset(-(1 - enter) * h * 2.2, 0),
              child: GestureDetector(
                onTap: _poked,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      key: _body,
                      width: w,
                      height: h,
                      child: CustomPaint(painter: MascotPainter(pose)),
                    ),
                    // Letters being cut, just in front of his sword.
                    for (final c in _cuts)
                      Positioned(
                        left: w * 0.78,
                        top: h * 0.30,
                        child: IgnorePointer(
                          child: _SlicedText(text: c.text, t: c.progress(now), size: h),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: _enter.value >= 1 ? 1 : 0,
                child: Padding(
                  padding: EdgeInsets.only(bottom: h * (h < 110 ? 0.3 : 0.42)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: _Bubble(
                          // The full text sets the size, so the bubble does not jump as letters appear.
                          full: widget.message,
                          shown: text,
                          dark: widget.dark,
                          fontSize: h < 110 ? 13 : 14.5,
                        ),
                      ),
                      if (widget.voice != null) _VoiceButton(voice: widget.voice!, dark: widget.dark),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Deleted letters meeting the sword: they pop up and hang, the blade
/// passes (slowest right as it touches them), and the top half flies up and
/// away while the bottom half drops, both fading.
class _SlicedText extends StatelessWidget {
  final String text;
  final double t; // 0 to 1
  final double size;
  const _SlicedText({required this.text, required this.t, required this.size});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Colors.white,
      fontSize: max(16, size * 0.17),
      fontWeight: FontWeight.w900,
      shadows: const [Shadow(color: Brand.crimson, blurRadius: 8)],
    );
    final appear = Curves.easeOutBack.transform((t / 0.2).clamp(0, 1));
    final cut = ((t - 0.5) / 0.5).clamp(0.0, 1.0); // after the blade passed
    final apart = Curves.easeOut.transform(cut);
    final fade = 1 - Curves.easeIn.transform(cut);
    final shake = t < 0.5 ? sin(t * 90) * 1.2 : 0.0;
    Widget half(bool top) => ClipRect(
      child: Align(
        alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
        heightFactor: 0.5,
        child: Text(text, style: style),
      ),
    );
    return Opacity(
      opacity: fade.clamp(0, 1) * appear.clamp(0, 1),
      child: Transform.translate(
        offset: Offset(shake, (1 - appear) * 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Transform.translate(
              offset: Offset(apart * 26, -apart * 22),
              child: Transform.rotate(angle: -apart * 0.5, child: half(true)),
            ),
            // The cut line flashes as the blade goes through.
            if (cut > 0 && cut < 0.35)
              Container(
                height: 1.5,
                width: text.length * style.fontSize! * 0.62,
                color: Colors.white.withValues(alpha: 1 - cut / 0.35),
              ),
            Transform.translate(
              offset: Offset(-apart * 10, apart * 34),
              child: Transform.rotate(angle: apart * 0.35, child: half(false)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Turns the mascot's voice on or off.
class _VoiceButton extends StatelessWidget {
  final String voice;
  final bool dark;
  const _VoiceButton({required this.voice, required this.dark});

  @override
  Widget build(BuildContext context) {
    final on = MascotVoice.enabled.value;
    return IconButton(
      visualDensity: VisualDensity.compact,
      iconSize: 20,
      tooltip: on ? tr('Awaaz band karein', 'Mute') : tr('Awaaz chalayein', 'Unmute'),
      color: dark ? Colors.white.withValues(alpha: 0.8) : Brand.charcoal,
      icon: Icon(on ? Icons.volume_up_rounded : Icons.volume_off_rounded),
      onPressed: () async {
        await MascotVoice.setEnabled(!on);
        if (!on) await MascotVoice.say(voice);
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
        child: Stack(
          children: [
            Opacity(opacity: 0, child: Text(full, style: style)),
            Text(shown, style: style),
          ],
        ),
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
