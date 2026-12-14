import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The Naaksu mark (design A2): a hooded figure whose face holds two linked
/// crimson rings, on a charcoal rounded tile. Drawn in code so it stays sharp
/// at every size. Geometry matches assets/logo.svg (100 x 100 units).
class NaaksuLogo extends StatelessWidget {
  final double size;
  final bool tile;
  const NaaksuLogo({super.key, this.size = 96, this.tile = true});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _LogoPainter(tile: tile)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  final bool tile;
  _LogoPainter({required this.tile});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.scale(s);

    if (tile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 100, 100), const Radius.circular(28)),
        Paint()..color = Brand.charcoal,
      );
    }

    // Hood (outer silhouette), coordinates relative to the 100x100 tile.
    final hood = Path()
      ..moveTo(50, 12)
      ..cubicTo(34, 26, 24, 44, 24, 70)
      ..lineTo(24, 88)
      ..lineTo(76, 88)
      ..lineTo(76, 70)
      ..cubicTo(76, 44, 66, 26, 50, 12)
      ..close();
    canvas.drawPath(hood, Paint()..color = Colors.white);

    // Face opening.
    final face = Path()
      ..moveTo(50, 40)
      ..cubicTo(38, 48, 34, 58, 34, 72)
      ..lineTo(34, 88)
      ..lineTo(66, 88)
      ..lineTo(66, 72)
      ..cubicTo(66, 58, 62, 48, 50, 40)
      ..close();
    canvas.drawPath(face, Paint()..color = tile ? Brand.charcoal : Colors.black);

    // Two linked rings.
    final ring = Paint()
      ..color = Brand.crimson
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    canvas.drawCircle(const Offset(44, 73), 7, ring);
    canvas.drawCircle(const Offset(56, 73), 7, ring);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.tile != tile;
}
