import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme.dart';
import 'mascot_rig.dart';
import 'mascot_voice.dart';

export 'mascot_rig.dart';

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
  double _sway = 0, _lift = 0, _yaw = 0.2;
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

    _sway = ease(_sway, moving ? -(_x - before).sign * 0.9 : sin(t * 0.8) * 0.12, 5);
    _lift = ease(_lift, moving ? 0.6 : 0, 5);
    _yaw = ease(_yaw, (_enter.value < 1 || moving) ? _facing * 1.2 : 0.2 + _sword * 0.35, 8);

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
      yaw: _yaw,
      run: moving ? 1 : 0,
      sway: _sway,
      lift: _lift,
      crouch: _hop.value > 0.85 && _hop.isAnimating ? 0.6 : 0,
      air: sin(_hop.value * pi) * 0.4,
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
                  padding: EdgeInsets.only(bottom: h * (h < 110 ? 0.18 : 0.42)),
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
