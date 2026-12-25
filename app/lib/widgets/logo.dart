import 'package:material_ui/material_ui.dart';

/// The Naaksu mark: a hooded assassin in the dark, only the red eyes and the
/// scarf catching the light. Drawn in code so it stays sharp at every size.
/// Geometry matches assets/logo.svg (100 x 100 units).
class NaaksuLogo extends StatelessWidget {
  final double size;

  /// The red-to-black background. Without it, only the figure.
  final bool tile;

  /// The figure. Off for the background layer of the Android icon.
  final bool figure;

  /// Corner radius of the tile in units; 0 runs over the edges, for icons
  /// whose corners the system cuts.
  final double corner;

  /// How far the eyes have lit up, 0 to 1 (for the opening animation).
  final double drawn;
  const NaaksuLogo({super.key, this.size = 96, this.tile = true, this.figure = true, this.corner = 28, this.drawn = 1});

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _LogoPainter(tile: tile, figure: figure, corner: corner, drawn: drawn)),
      );
}

class _LogoPainter extends CustomPainter {
  final bool tile, figure;
  final double corner, drawn;
  _LogoPainter({required this.tile, required this.figure, required this.corner, required this.drawn});

  static const _box = Rect.fromLTWH(0, 0, 100, 100);

  static Path _eyes() => Path()
    ..moveTo(36, 54)
    ..lineTo(47, 59)
    ..cubicTo(44, 63, 38, 62, 36, 54)
    ..close()
    ..moveTo(64, 54)
    ..lineTo(53, 59)
    ..cubicTo(56, 63, 62, 62, 64, 54)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100);
    if (corner > 0) canvas.clipRRect(RRect.fromRectAndRadius(_box, Radius.circular(corner)));

    if (tile) {
      canvas.drawRect(
        _box.inflate(60),
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, -0.16),
            radius: 0.7,
            colors: [Color(0xFFC4142E), Color(0xFF4A0A18), Color(0xFF0D0B12)],
            stops: [0, 0.55, 1],
          ).createShader(_box),
      );
      canvas.drawCircle(
        const Offset(50, 42),
        30,
        Paint()
          ..color = const Color(0x73FF2E4A)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    if (figure) _figure(canvas);
    canvas.restore();
  }

  void _figure(Canvas canvas) {
    // The cloak goes on below the edge, for icons that show more of it.
    final hood = Path()
      ..moveTo(50, 10)
      ..cubicTo(32, 21, 21, 41, 21, 64)
      ..cubicTo(21, 71, 17, 78, 12, 84)
      ..lineTo(0, 102)
      ..lineTo(0, 160)
      ..lineTo(100, 160)
      ..lineTo(100, 102)
      ..lineTo(88, 84)
      ..cubicTo(83, 78, 79, 71, 79, 64)
      ..cubicTo(79, 41, 68, 21, 50, 10)
      ..close();
    canvas.drawPath(
      hood,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5B5F78), Color(0xFF262837), Color(0xFF0E0F17)],
          stops: [0, 0.45, 1],
        ).createShader(const Rect.fromLTRB(12, 10, 88, 100)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(50, 10)
        ..cubicTo(32, 21, 21, 41, 21, 64)
        ..cubicTo(21, 71, 17, 78, 12, 84),
      Paint()
        ..color = const Color(0xCC9AA0C4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // The dark inside the hood.
    canvas.drawPath(
      Path()
        ..moveTo(50, 29)
        ..cubicTo(37, 38, 32, 50, 32, 62)
        ..cubicTo(32, 73, 40, 80, 50, 80)
        ..cubicTo(60, 80, 68, 73, 68, 62)
        ..cubicTo(68, 50, 63, 38, 50, 29)
        ..close(),
      Paint()..color = const Color(0xFF050508),
    );

    // The eyes.
    if (drawn > 0) {
      canvas.drawPath(
        _eyes(),
        Paint()
          ..color = const Color(0xFFFF1F3D).withValues(alpha: drawn)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
      );
      canvas.drawPath(_eyes(), Paint()..color = const Color(0xFFFF6B7C).withValues(alpha: drawn));
    }

    // The scarf.
    canvas.drawPath(
      Path()
        ..moveTo(27, 72)
        ..cubicTo(41, 81, 59, 81, 73, 72)
        ..lineTo(76, 84)
        ..cubicTo(60, 94, 40, 94, 24, 84)
        ..close(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFF4D5E), Color(0xFF8E0F22)],
        ).createShader(const Rect.fromLTRB(24, 72, 76, 91.5)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(29, 77)
        ..cubicTo(42, 84, 58, 84, 71, 77),
      Paint()
        ..color = const Color(0x99FFA3AC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.tile != tile || old.figure != figure || old.corner != corner || old.drawn != drawn;
}
