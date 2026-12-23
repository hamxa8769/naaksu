import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import 'brand.dart';
import 'mascot.dart';

/// The opening screen while the app gets ready: the mascot drops in, the
/// logo's rings link up, and the name rises into place.
class AppSplash extends StatefulWidget {
  const AppSplash({super.key});

  @override
  State<AppSplash> createState() => _AppSplashState();
}

class _AppSplashState extends State<AppSplash> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  late final AnimationController _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (!NaaksuGuide.still) _idle.repeat();
  }

  @override
  void dispose() {
    _in.dispose();
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BrandBackdrop(
        child: Center(
          child: AnimatedBuilder(
            animation: Listenable.merge([_in, _idle]),
            builder: (context, _) {
              final t = _in.value;
              final drop = Curves.bounceOut.transform((t / 0.7).clamp(0, 1));
              final rise = Curves.easeOutCubic.transform(((t - 0.45) / 0.55).clamp(0, 1));
              final phase = _idle.value * 6.283;
              return Column(mainAxisSize: MainAxisSize.min, children: [
                Transform.translate(
                  offset: Offset(0, -(1 - drop) * 260),
                  child: SizedBox(
                    width: 130,
                    height: 156,
                    child: CustomPaint(
                      painter: MascotPainter(MascotPose(
                        bob: t >= 1 ? -_bounce(phase) * 3 : 0,
                        wave: t >= 1 ? 1 : 0,
                        wavePhase: phase * 2,
                        lookX: 0.3,
                      )),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Opacity(
                  opacity: rise,
                  child: Transform.translate(
                    offset: Offset(0, (1 - rise) * 24),
                    child: Column(children: [
                      const Wordmark(size: 44),
                      const SizedBox(height: 8),
                      Text(tr('Baatein apnon ki, raaz apne.', 'Your people. Your privacy.'),
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 15)),
                      const SizedBox(height: 26),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        for (var i = 0; i < 3; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Opacity(
                              opacity: 0.35 + 0.65 * _bounce(phase - i * 0.9),
                              child: const CircleAvatar(radius: 4, backgroundColor: Colors.white),
                            ),
                          ),
                      ]),
                    ]),
                  ),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }

  static double _bounce(double x) => (0.5 + 0.5 * sin(x)).clamp(0, 1);
}
