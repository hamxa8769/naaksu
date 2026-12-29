import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// Confetti over the whole screen for a moment (🎉). It never takes a tap,
/// and stays away for people who turned animations off.
void throwConfetti(BuildContext context) {
  if (MediaQuery.disableAnimationsOf(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => Positioned.fill(child: IgnorePointer(child: _Confetti(onDone: () => entry.remove()))));
  overlay.insert(entry);
}

class _Confetti extends StatefulWidget {
  final VoidCallback onDone;
  const _Confetti({required this.onDone});

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  late final _bits = [for (var i = 0; i < 110; i++) _Bit(Random())];

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Painter(_c, _bits), size: Size.infinite);
}

class _Bit {
  static const _colors = [Color(0xFFE63946), Color(0xFF2EC4A6), Color(0xFFFFC94D), Color(0xFF5C7CFA), Color(0xFFF783AC), Color(0xFFFFFFFF)];
  final bool left; // thrown from this bottom corner
  final double angle, speed, spin, size, sway;
  final Color color;
  _Bit(Random r)
      : left = r.nextBool(),
        angle = 0.9 + r.nextDouble() * 0.6,
        speed = 0.75 + r.nextDouble() * 0.85,
        spin = (r.nextDouble() - 0.5) * 22,
        size = 6 + r.nextDouble() * 6,
        sway = r.nextDouble() * 6.28,
        color = _colors[r.nextInt(_colors.length)];
}

class _Painter extends CustomPainter {
  final Animation<double> t;
  final List<_Bit> bits;
  _Painter(this.t, this.bits) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final s = t.value * 2.6; // seconds
    final paint = Paint();
    final reach = min(size.width, 900.0);
    for (final b in bits) {
      final x = cos(b.angle) * b.speed * s * reach * 0.55 + sin(s * 3 + b.sway) * 12;
      final y = size.height - (sin(b.angle) * b.speed * s - 0.42 * s * s) * size.height * 0.95;
      if (y > size.height + 20 && s > 0.5) continue;
      paint.color = b.color.withValues(alpha: (1 - ((t.value - 0.8) / 0.2).clamp(0.0, 1.0)));
      canvas
        ..save()
        ..translate(b.left ? x : size.width - x, y)
        ..rotate(b.spin * s);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: b.size, height: b.size * (0.35 + 0.3 * sin(s * 9 + b.sway).abs())), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
