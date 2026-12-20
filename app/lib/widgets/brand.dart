import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme.dart';
import 'logo.dart';

/// The Naaksu backdrop: charcoal, a crimson glow, and faint pairs of linked
/// rings, the same two rings as in the logo.
class BrandBackdrop extends StatelessWidget {
  final Widget child;
  const BrandBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: const _BackdropPainter(), child: child);
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.clipRect(rect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF22232F), Brand.charcoal, Color(0xFF120E14)],
        ).createShader(rect),
    );
    final reach = max(size.width, size.height);
    void glow(Offset at, double r, double alpha) => canvas.drawCircle(
          at,
          r,
          Paint()
            ..shader = RadialGradient(colors: [Brand.crimson.withValues(alpha: alpha), Brand.crimson.withValues(alpha: 0)])
                .createShader(Rect.fromCircle(center: at, radius: r)),
        );
    glow(Offset(size.width * 0.9, 0), reach * 0.55, 0.38);
    glow(Offset(0, size.height), reach * 0.45, 0.22);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: 0.05);
    const step = 112.0;
    for (var row = 0; row * step * 0.75 < size.height + step; row++) {
      for (var x = row.isEven ? 0.0 : step / 2; x < size.width + step; x += step) {
        final at = Offset(x, row * step * 0.75);
        canvas.drawCircle(at - const Offset(8, 0), 13, line);
        canvas.drawCircle(at + const Offset(8, 0), 13, line);
      }
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => false;
}

/// The logo, whose two rings draw themselves and link up when it appears.
class LinkingLogo extends StatelessWidget {
  final double size;
  const LinkingLogo({super.key, required this.size});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 1300),
        curve: Curves.easeInOutCubic,
        builder: (_, t, _) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.28),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
            boxShadow: [BoxShadow(color: Brand.crimson.withValues(alpha: 0.45 * t), blurRadius: size * 0.4)],
          ),
          child: NaaksuLogo(size: size, drawn: t),
        ),
      );
}

/// "Naaksu" in white with its full stop in crimson.
class Wordmark extends StatelessWidget {
  final double size;
  const Wordmark({super.key, required this.size});

  @override
  Widget build(BuildContext context) => Text.rich(
        const TextSpan(children: [
          TextSpan(text: 'Naaksu'),
          TextSpan(text: '.', style: TextStyle(color: Brand.crimson)),
        ]),
        semanticsLabel: 'Naaksu',
        style: TextStyle(color: Colors.white, fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -size * 0.03, height: 1.1),
      );
}

/// Picks the language, for use on the dark brand backdrop.
class LanguagePill extends StatelessWidget {
  const LanguagePill({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final l in Lang.values)
            Semantics(
              button: true,
              selected: L10n.lang.value == l,
              child: Material(
                color: L10n.lang.value == l ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(19),
                child: InkWell(
                  borderRadius: BorderRadius.circular(19),
                  onTap: () => L10n.set(l),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Text(
                      l.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: L10n.lang.value == l ? Brand.charcoal : Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}
