import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'mascot_shade.dart';

/// How Naaksu stands at one moment. Everything eases between poses in the
/// widgets that drive him; this is just the picture.
class MascotPose {
  final double walk; // step phase in radians; used while [walking]
  final bool walking;
  final double run; // 0 stroll, 1 sprint: longer steps, leaning in
  final double wave; // right arm raised and waving, 0 to 1
  final double wavePhase;
  final double blink; // 0 open, 1 shut
  final double talk; // 0 to 1
  final double bob; // breathing
  final double lookX, lookY; // where he looks, -1 to 1
  final double sword; // drawn and ready, 0 to 1
  final double slash; // a cut in progress, 0 to 1 (0 = none)
  final double facing; // 1 right, -1 left; used when [yaw] is not given
  final double? yaw; // which way the body points: 0 at you, + right, - left
  final double surprise; // 0 to 1
  final double crouch; // knees bent, 0 to 1
  final double air; // off the ground, 0 to 1: legs tucked, shadow small
  final double sit; // 0 to 1
  final double sway, lift; // the cape: blown sideways, lifted behind
  final Offset? point; // direction the right arm points in, on screen
  final double arms; // both arms thrown up, 0 to 1
  final bool sleep;
  final bool shadow;
  const MascotPose({
    this.walk = 0,
    this.walking = false,
    this.run = 0,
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
    this.yaw,
    this.surprise = 0,
    this.crouch = 0,
    this.air = 0,
    this.sit = 0,
    this.sway = 0,
    this.lift = 0,
    this.point,
    this.arms = 0,
    this.sleep = false,
    this.shadow = true,
  });

  /// The sword arm's angle (0 = down, negative = raised outward).
  double armAngle() {
    if (slash > 0) return slashAngle(slash);
    final raise = Curves.easeOut.transform(wave.clamp(0, 1));
    final idle = -0.22 - raise * 2.45 + sin(wavePhase) * 0.35 * raise;
    final ready = -2.1 + sin(wavePhase * 0.25) * 0.06;
    return idle + (ready - idle) * Curves.easeOut.transform(sword.clamp(0, 1));
  }

  /// A cut: wind up overhead, swing down across in slow motion, recover.
  static double slashAngle(double t) {
    const ready = -2.1, top = -3.05, low = 0.95;
    if (t < 0.22) return ready + (top - ready) * Curves.easeOut.transform(t / 0.22);
    if (t < 0.78) {
      // Fast at both ends of the swing, slowest in the middle: slow motion.
      final u = (t - 0.22) / 0.56;
      return top + (low - top) * (0.5 + 4 * pow(u - 0.5, 3).toDouble());
    }
    return low + (ready - low) * Curves.easeInOut.transform((t - 0.78) / 0.22);
  }
}

/// A point in space: x right, y down (as on screen), z toward the viewer.
class _P {
  final double x, y, z;
  const _P(this.x, this.y, this.z);
  _P operator +(_P o) => _P(x + o.x, y + o.y, z + o.z);
  _P operator -(_P o) => _P(x - o.x, y - o.y, z - o.z);
  _P operator *(double k) => _P(x * k, y * k, z * k);
  double dot(_P o) => x * o.x + y * o.y + z * o.z;
  double get len => sqrt(dot(this));
  _P get unit {
    final l = len;
    return l < 1e-6 ? const _P(0, 1, 0) : this * (1 / l);
  }
}

/// A projected point: where it lands, how big things are there, and depth.
typedef _S = ({Offset at, double k, double z});

/// Draws Naaksu, a hooded assassin, in a 100 x 120 box with his feet at
/// y = 113. He is a small skeleton in real 3D space: joints are placed and
/// turned in three dimensions, then projected with perspective and drawn far
/// to near with light from the upper left. So he can turn any way he likes,
/// and knees, elbows, hood and cape follow.
class MascotPainter extends CustomPainter {
  final MascotPose p;
  MascotPainter(this.p) : super(repaint: MascotShade.ready);

  static const _cloth = Color(0xFFEDE8E4);
  static const _sleeve = Color(0xFFD8D0CB);
  static const _leg = Color(0xFF34364A);
  static const _boot = Color(0xFF23242F);
  static const _leather = Color(0xFF5A3E36);
  static const _light = Offset(-0.55, -0.83);

  static const _ground = 113.0;

  late double _yaw;

  _P _turn(_P a, double yaw) {
    final c = cos(yaw), s = sin(yaw);
    return _P(a.x * c + a.z * s, a.y, -a.x * s + a.z * c);
  }

  /// Body space to screen, seen from slightly above.
  _S _proj(_P a, [double? yaw]) {
    final r = _turn(a, yaw ?? _yaw);
    final k = 1 + r.z * 0.0045;
    final y = r.y + r.z * 0.13;
    return (at: Offset(50 + r.x * k, 64 + (y - 64) * k), k: k, z: r.z);
  }

  static Color _hi(Color c, [double t = 0.45]) => Color.lerp(c, Colors.white, t)!;
  static Color _lo(Color c, [double t = 0.42]) => Color.lerp(c, const Color(0xFF14101C), t)!;

  Paint _lit(Offset c, double r, Color base) =>
      MascotShade.line(c + _light * r * 1.1, c - _light * r * 1.1, [_hi(base), base, _lo(base)], const [0, 0.42, 1]);

  /// A limb: a rounded, tapering tube between two joints.
  void _tube(Canvas canvas, _S a, _S b, double ra, double rb, Color color) {
    final r1 = ra * a.k, r2 = rb * b.k;
    final d = b.at - a.at;
    final mid = (a.at + b.at) / 2;
    final paint = _lit(mid, max(r1, r2) + d.distance * 0.18, color);
    if (d.distance < 0.5) {
      canvas.drawCircle(mid, max(r1, r2), paint);
      return;
    }
    final u = d / d.distance;
    final n = Offset(-u.dy, u.dx);
    final path = Path()
      ..moveTo(a.at.dx + n.dx * r1, a.at.dy + n.dy * r1)
      ..lineTo(b.at.dx + n.dx * r2, b.at.dy + n.dy * r2)
      ..arcToPoint(b.at - n * r2, radius: Radius.circular(r2), clockwise: false)
      ..lineTo(a.at.dx - n.dx * r1, a.at.dy - n.dy * r1)
      ..arcToPoint(a.at + n * r1, radius: Radius.circular(r1), clockwise: false)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _ball(Canvas canvas, _S c, double r, Color color) {
    final rr = r * c.k;
    canvas.drawCircle(c.at, rr, MascotShade.round(c.at + _light * rr * 0.45, rr * 1.45, [_hi(color, 0.6), color, _lo(color, 0.5)], const [0, 0.45, 1]));
  }

  /// The joint between [root] and [end] for two bones, bending toward [hint].
  static _P _knee(_P root, _P end, double l1, double l2, _P hint) {
    final v = end - root;
    final d = v.len.clamp(0.5, l1 + l2 - 0.05);
    final u = v.unit;
    final a = (l1 * l1 - l2 * l2 + d * d) / (2 * d);
    final h = sqrt(max(0, l1 * l1 - a * a));
    final side = (hint - u * hint.dot(u)).unit;
    return root + u * a + side * h;
  }

  static _P _reach(_P root, _P target, double most) {
    final v = target - root;
    return v.len > most ? root + v.unit * most : target;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width / 100, size.height / 120);
    canvas.save();
    canvas.translate((size.width - 100 * s) / 2, (size.height - 120 * s) / 2);
    canvas.scale(s);

    // Standing he is turned a little toward where he looks; walking, sideways.
    _yaw = p.yaw ?? (p.walking ? p.facing * 1.15 : p.facing * 0.18 + p.lookX * 0.25);
    final sit = p.sit.clamp(0.0, 1.0), air = p.air.clamp(0.0, 1.0);

    // ---- skeleton ----
    final stepUp = p.walking ? (cos(p.walk * 2)) * (0.9 + p.run) : 0.0;
    final drop = p.crouch * 9 + sit * 21 + (p.sleep ? 2 : 0) - stepUp - p.bob * 0.7;
    final lean = p.walking ? 2.5 + p.run * 6 : p.crouch * 5 + p.sword * 2.5;
    final hips = _P(0, 79 + drop, 0);
    final chest = _P(0, 60 + drop * 0.96, lean * 0.7);
    final neck = _P(0, 51.5 + drop * 0.95, lean);
    final head = _P(0, 34.5 + drop * 0.95 + (p.sleep ? 3 : 0), lean * 1.25 + (p.sleep ? 4 : 0));

    if (p.shadow) {
      // Soft at the edge; smaller and fainter the higher he is.
      const at = Offset(50, _ground + 1.5);
      final w = 38 * (1 - air * 0.45), h = 9.5 * (1 - air * 0.4);
      canvas.drawOval(
          Rect.fromCenter(center: at, width: w, height: h),
          MascotShade.round(at, w / 2, const [Color(0x4D000000), Color(0x3D000000), Color(0x00000000)], const [0, 0.55, 1], ry: h / 2)
            ..color = Colors.black.withValues(alpha: 1 - air * 0.6));
    }

    // Parts are collected with their depth, then drawn far to near.
    final parts = <(double, VoidCallback)>[];

    // ---- legs ----
    for (final side in const [-1.0, 1.0]) {
      final hip = hips + _P(5.2 * side, 0, 0);
      _P foot;
      if (p.walking) {
        final ph = p.walk + (side > 0 ? pi : 0);
        final reach = 9.5 + p.run * 6;
        foot = _P(3.8 * side, _ground - 3 - max(0.0, cos(ph)) * (5 + p.run * 7), sin(ph) * reach - 1);
      } else {
        final wide = 5.6 + p.sword * 4 + p.crouch * 2.5;
        foot = _P(wide * side, _ground - 3, side * p.sword * 4);
      }
      if (air > 0) foot = _lerp(foot, _P(5.5 * side, _ground - 14 - (side > 0 ? 6 : 0), side > 0 ? 6 : -7), air);
      if (sit > 0) foot = _lerp(foot, _P(6.5 * side, _ground - 1 + sin(p.wavePhase * 0.18 + side) * 0.8, 15), sit);
      foot = _reach(hip, foot, 34.5);
      final knee = _knee(hip, foot, 17.5, 17.5, _P(0.12 * side, 0, 1));
      final a = _proj(hip), b = _proj(knee), c = _proj(foot);
      final toe = _proj(foot + _P(0.6 * side, 1.4, 5.5));
      parts.add(((a.z + c.z) / 2 - 6, () {
        _tube(canvas, a, b, 5.2, 4.3, _leg);
        _tube(canvas, b, c, 4.2, 3.4, _boot);
        _tube(canvas, c, toe, 3.3, 2.7, _boot);
        // Shin wrap
        final wrap = Offset.lerp(b.at, c.at, 0.45)!;
        canvas.drawCircle(wrap, 1.1 * c.k, Paint()..color = Brand.crimson);
      }));
    }

    // ---- cape ----
    parts.add((_proj(const _P(0, 70, -8)).z, () => _cape(canvas, chest, drop)));

    // ---- body ----
    parts.add((0.5, () => _torso(canvas, hips, chest, neck, sit)));

    // ---- arms ----
    final shoulderL = chest + const _P(-9.6, -3.5, 0), shoulderR = chest + const _P(9.6, -3.5, 0);
    final swing = p.walking ? sin(p.walk) * (7 + p.run * 5) : 0.0;
    _P hangs(double side) => chest + _P(12.5 * side, 19 + p.bob * 0.4, 3 + swing * side + (p.walking ? 3 : 0));

    var left = hangs(-1);
    if (p.sword > 0) left = _lerp(left, chest + const _P(-14, 11, 9), p.sword);
    if (sit > 0) left = _lerp(left, hips + const _P(-9, 1, 9), sit);
    if (p.sleep) left = chest + const _P(-5, 14, 11);
    if (p.arms > 0) left = _lerp(left, chest + _P(-25, -22 + sin(p.wavePhase) * 1.5, 3), p.arms);

    // The right hand follows an angle in the picture plane for waves and
    // the sword, so those read the same whichever way he faces.
    var right = hangs(1);
    final active = max(max(p.wave, p.sword), p.slash > 0 ? 1.0 : 0.0).clamp(0.0, 1.0);
    final ang = p.armAngle();
    final flat = _P(-sin(ang), cos(ang), 0.35).unit;
    if (active > 0) right = _lerp(right, shoulderR + _turn(flat, -_yaw) * 25, active);
    if (sit > 0 && active == 0) right = _lerp(right, hips + const _P(9, 1, 9), sit);
    if (p.sleep) right = chest + const _P(5, 15, 11);
    if (p.arms > 0) right = _lerp(right, chest + _P(25, -22 - sin(p.wavePhase) * 1.5, 3), p.arms);
    _P? aim;
    if (p.point case final o? when o.distance > 0.01) {
      aim = _turn(_P(o.dx, o.dy, 0.25).unit, -_yaw);
      right = shoulderR + aim * 27;
    }

    for (final (root, target, side) in [(shoulderL, left, -1.0), (shoulderR, right, 1.0)]) {
      final hand = _reach(root, target, 27.2);
      final elbow = _knee(root, hand, 13.8, 13.8, _P(0.6 * side, 0.5, -1));
      final a = _proj(root), b = _proj(elbow), c = _proj(hand);
      final holds = side > 0 && (p.sword > 0.02 || p.slash > 0);
      parts.add(((a.z + b.z + c.z) / 3 + (side > 0 && (active > 0.3 || aim != null) ? 14 : 1), () {
        if (holds) _blade(canvas, hand, (hand - elbow).unit, max(p.sword, p.slash > 0 ? 1 : 0));
        _tube(canvas, a, b, 4.6, 3.8, _sleeve);
        _tube(canvas, b, c, 3.8, 3.0, _sleeve);
        _tube(canvas, _between(b, c, 0.45), _between(b, c, 0.85), 3.5, 3.3, _leather); // bracer
        _ball(canvas, c, 3.3, _boot);
        if (side > 0 && aim != null) _tube(canvas, c, _proj(hand + aim * 6), 1.4, 1.1, _boot); // pointing finger
      }));
    }

    if (p.slash > 0.24 && p.slash < 0.86) parts.add((60, () => _trail(canvas, shoulderR)));

    // ---- head ----
    parts.add((_proj(head).z + 9, () => _head(canvas, head, neck)));

    parts.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, draw) in parts) {
      draw();
    }
    canvas.restore();
  }

  static _P _lerp(_P a, _P b, double t) => a + (b - a) * t.clamp(0, 1);
  static _S _between(_S a, _S b, double t) => (at: Offset.lerp(a.at, b.at, t)!, k: a.k + (b.k - a.k) * t, z: a.z + (b.z - a.z) * t);

  /// Half-width of an elliptical ring (rx wide, rz deep) as seen now.
  double _seen(double rx, double rz) => sqrt(pow(rx * cos(_yaw), 2) + pow(rz * sin(_yaw), 2));

  void _torso(Canvas canvas, _P hips, _P chest, _P neck, double sit) {
    final n = _proj(neck), c = _proj(chest + const _P(0, -3, 0)), w = _proj(_lerp(chest, hips, 0.62)), h = _proj(hips + _P(0, 11 - sit * 6, sit * 5));
    final wc = _seen(11.8, 7.6), ww = _seen(8.6, 6.4), wh = _seen(12.4, 9.8) + (p.walking ? sin(p.walk).abs() * 1.6 : 0);
    final blow = p.sway * 2.2;
    final body = Path()
      ..moveTo(n.at.dx - 4, n.at.dy)
      ..quadraticBezierTo(c.at.dx - wc * 1.02, c.at.dy - 4, c.at.dx - wc, c.at.dy + 3)
      ..quadraticBezierTo(w.at.dx - ww * 1.02, w.at.dy - 5, w.at.dx - ww, w.at.dy)
      ..quadraticBezierTo(h.at.dx - wh * 0.9, w.at.dy + 6, h.at.dx - wh + blow, h.at.dy)
      ..quadraticBezierTo(h.at.dx + blow * 0.6, h.at.dy + 4.5, h.at.dx + wh + blow, h.at.dy)
      ..quadraticBezierTo(h.at.dx + wh * 0.9, w.at.dy + 6, w.at.dx + ww, w.at.dy)
      ..quadraticBezierTo(w.at.dx + ww * 1.02, w.at.dy - 5, c.at.dx + wc, c.at.dy + 3)
      ..quadraticBezierTo(c.at.dx + wc * 1.02, c.at.dy - 4, n.at.dx + 4, n.at.dy)
      ..close();
    canvas.drawPath(body, _lit(w.at, 21, _cloth));
    canvas.save();
    canvas.clipPath(body);
    // The front of the coat turns with him: seam, lapels and folds.
    if (cos(_yaw) > -0.15) {
      final front = Path();
      for (final (i, t) in const [(0, 0.0), (1, 0.35), (2, 0.65), (3, 1.0)]) {
        final at = _proj(_lerp(chest + const _P(0, -6, 7.4), hips + const _P(0, 13, 9.6), t)).at;
        i == 0 ? front.moveTo(at.dx, at.dy) : front.lineTo(at.dx, at.dy);
      }
      canvas.drawPath(
          front,
          Paint()
            ..color = _lo(_cloth, 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1);
      for (final side in const [-1.0, 1.0]) {
        final a = _proj(neck + _P(3.6 * side, 1, 4)).at, b = _proj(chest + const _P(0, 6, 7.6)).at;
        canvas.drawLine(
            a,
            b,
            Paint()
              ..color = Brand.crimson
              ..strokeWidth = 1.7
              ..strokeCap = StrokeCap.round);
      }
    }
    for (final x in const [-6.5, 6.5]) {
      canvas.drawLine(
          _proj(hips + _P(x, -3, 6)).at,
          _proj(hips + _P(x * 1.35, 12, 8)).at,
          Paint()
            ..color = _lo(_cloth, 0.22)
            ..strokeWidth = 1);
    }
    // Belt
    final belt = Rect.fromCenter(center: w.at + const Offset(0, 1.5), width: ww * 2 + 3, height: 4.4);
    canvas.drawRect(belt, _lit(belt.center, 8, _boot));
    canvas.restore();
    final buckle = _proj(_lerp(chest, hips, 0.62) + const _P(0, 1.2, 7));
    if (buckle.z > 0) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: buckle.at, width: 5.2 * max(0.35, cos(_yaw).abs()), height: 5.2), const Radius.circular(1.4)),
          _lit(buckle.at, 3.5, Brand.crimson));
    }
    // Dagger at the left hip
    final d0 = _proj(hips + const _P(-9.4, -7, 3)), d1 = _proj(hips + const _P(-11.5, 6, 1)), d2 = _proj(hips + const _P(-9, -11.5, 3.8));
    _tube(canvas, d0, d1, 1.9, 1.3, _boot);
    _tube(canvas, d0, d2, 1.2, 1.2, _leather);
    _ball(canvas, d2, 1.5, Brand.crimson);
  }

  void _cape(Canvas canvas, _P chest, double drop) {
    const rows = 7;
    final left = <Offset>[], right = <Offset>[];
    for (var i = 0; i <= rows; i++) {
      final t = i / rows;
      final wind = p.sway * 13 * t * t + sin(p.wavePhase * 0.22 - t * 3.2) * 1.3 * t;
      final back = -6.5 - 6 * t - p.lift * 26 * t * t;
      final y = chest.y - 5 + (41 - p.lift * 17 - drop * 0.75) * t;
      final half = 8.6 + 5.4 * t;
      // Wind blows across the screen, whichever way he faces.
      final a = _proj(_P(-half, y, back)), b = _proj(_P(half, y, back));
      left.add(a.at + Offset(wind, 0));
      right.add(b.at + Offset(wind, sin(t * 5 + p.wavePhase * 0.2) * t));
    }
    final path = Path()..moveTo(left.first.dx, left.first.dy);
    for (final o in left.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    path.quadraticBezierTo((left.last.dx + right.last.dx) / 2, max(left.last.dy, right.last.dy) + 3.5, right.last.dx, right.last.dy);
    for (final o in right.reversed.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    path.close();
    const base = Color(0xFFC22B38);
    final x0 = min(left.last.dx, right.last.dx), x1 = max(left.last.dx, right.last.dx);
    canvas.drawPath(
        path,
        MascotShade.line(Offset(x0, 0), Offset(max(x1, x0 + 1), 0), [_lo(base, 0.15), _hi(base, 0.12), _lo(base, 0.45), base, _lo(base, 0.5)],
            const [0, 0.25, 0.5, 0.72, 1]));
  }

  // ---- head ----

  double get _headYaw => (_yaw + p.lookX * 0.55).clamp(_yaw - 1.0, _yaw + 1.0);

  /// A point on the head's surface at [az]imuth and [el]evation (radians).
  _S _onHead(_P head, double r, double az, double el) {
    final tilt = -p.lookY * 0.30 - (p.sleep ? 0.45 : 0);
    // Tilt about the ears, then turn with the head.
    var d = _P(sin(az) * cos(el), -sin(el), cos(az) * cos(el));
    d = _P(d.x, d.y * cos(tilt) - d.z * sin(tilt), d.y * sin(tilt) + d.z * cos(tilt));
    final at = _turn(head, _yaw), q = _turn(d, _headYaw) * r;
    return _proj(at + q, 0);
  }

  void _head(Canvas canvas, _P head, _P neck) {
    const r = 18.5;
    // Scarf round the neck, with two tails that stream behind him.
    final n = _proj(neck + const _P(0, -1.5, 0));
    for (final (i, x) in const [(0, 4.0), (1, 6.5)]) {
      final from = _proj(neck + _P(x, 0, -6));
      final end = from.at + Offset(p.sway * (13 + i * 4) + (x - 1) * 0.8 * cos(_yaw), 17 + i * 5 - p.lift * 15) + Offset(sin(p.wavePhase * 0.3 + i) * 1.6, 0);
      final mid = Offset.lerp(from.at, end, 0.5)! + Offset(-p.sway * 2, -3 - p.lift * 3);
      canvas.drawPath(
          Path()
            ..moveTo(from.at.dx, from.at.dy)
            ..quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy),
          Paint()
            ..color = i == 0 ? const Color(0xFFA81F2C) : const Color(0xFFCB2E3C)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.2
            ..strokeCap = StrokeCap.round);
    }
    final scarf = RRect.fromRectAndRadius(Rect.fromCenter(center: n.at, width: _seen(10.5, 9.5) * 2, height: 8.6), const Radius.circular(4.3));
    canvas.drawRRect(scarf, _lit(n.at, 8, Brand.crimson));

    // Hood: a ball drawn up to a soft point that trails behind the head.
    final c = _proj(head);
    final rr = r * c.k;
    final tipSpace = _turn(head, _yaw) + _turn(_P(0, -r - 11, -7 - p.lift * 6), _headYaw) + _P(p.sway * 4, p.lift * 3, 0);
    final tip = _proj(tipSpace, 0).at;
    final hood = Path()
      ..moveTo(tip.dx, tip.dy)
      ..cubicTo(tip.dx + rr * 0.34, tip.dy + rr * 0.34, c.at.dx + rr * 0.98, c.at.dy - rr * 0.78, c.at.dx + rr, c.at.dy + rr * 0.05)
      ..cubicTo(c.at.dx + rr * 1.02, c.at.dy + rr * 0.72, c.at.dx + rr * 0.55, c.at.dy + rr * 1.0, c.at.dx, c.at.dy + rr)
      ..cubicTo(c.at.dx - rr * 0.55, c.at.dy + rr * 1.0, c.at.dx - rr * 1.02, c.at.dy + rr * 0.72, c.at.dx - rr, c.at.dy + rr * 0.05)
      ..cubicTo(c.at.dx - rr * 0.98, c.at.dy - rr * 0.78, tip.dx - rr * 0.34, tip.dy + rr * 0.34, tip.dx, tip.dy)
      ..close();
    canvas.drawPath(hood, MascotShade.round(c.at + _light * rr * 0.55, rr * 1.9, [Colors.white, _cloth, _lo(_cloth, 0.42)], const [0, 0.42, 1]));

    canvas.save();
    canvas.clipPath(hood);
    // The seam over the top, which shows how the head is turned.
    final seam = Path();
    for (var i = 0; i <= 8; i++) {
      final q = _onHead(head, r, 0, 0.75 + i * 0.16);
      i == 0 ? seam.moveTo(q.at.dx, q.at.dy) : seam.lineTo(q.at.dx, q.at.dy);
    }
    canvas.drawPath(
        seam,
        Paint()
          ..color = _lo(_cloth, 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);

    // The opening: an oval on the front of the ball. Seen from the side it
    // narrows by itself, and from behind it is gone.
    Path oval(double rx, double ry, double el, {double az = 0, double on = r}) {
      final path = Path();
      for (var i = 0; i < 30; i++) {
        final t = i / 30 * 2 * pi;
        var q = _onHead(head, on, az + cos(t) * rx, el + sin(t) * ry);
        final d = q.z - c.z;
        if (d < 0) {
          // Round the edge: keep it on the outline.
          final v = q.at - c.at;
          q = (at: c.at + v / max(v.distance, 0.01) * rr * 1.02, k: q.k, z: q.z);
        }
        i == 0 ? path.moveTo(q.at.dx, q.at.dy) : path.lineTo(q.at.dx, q.at.dy);
      }
      return path..close();
    }

    final faceOn = _onHead(head, r, 0, -0.05).z - c.z; // > 0: some of the face shows
    if (faceOn > -r * 0.45) {
      canvas.drawPath(oval(0.90, 0.86, -0.08), Paint()..color = _lo(_cloth, 0.30)); // rim, in shade
      final face = oval(0.79, 0.75, -0.10);
      final fc = _onHead(head, r, 0, -0.1).at;
      canvas.drawPath(face, MascotShade.round(fc, rr * 0.95, const [Color(0xFF2C2430), Color(0xFF15141C), Color(0xFF08080C)], const [0, 0.6, 1]));
      canvas.save();
      canvas.clipPath(face);
      _faceIn(canvas, head, r, oval);
      canvas.restore();
    }
    canvas.restore();
  }

  void _faceIn(Canvas canvas, _P head, double r, Path Function(double rx, double ry, double el, {double az, double on}) oval) {
    final fierce = (p.sword * (1 - p.surprise)).clamp(0.0, 1.0);
    final shut = p.sleep ? 1.0 : p.blink.clamp(0.0, 1.0);
    final open = max(0.07, (1 - shut) * (1 - fierce * 0.35));
    final big = 1 + p.surprise * 0.22;
    for (final side in const [-1.0, 1.0]) {
      final az = side * 0.335 + p.lookX * 0.10, el = 0.02 + p.lookY * -0.08;
      final eye = _onHead(head, r, az, el);
      if (eye.z - _proj(head).z < r * 0.12) continue; // turned away
      final ring = oval(0.205 * big, 0.205 * big * open, el, az: az);
      // The glow: wide faint lines under narrow ones, instead of a blur.
      for (final (w, a) in const [(10.0, 0.10), (7.4, 0.14), (5.0, 0.22)]) {
        canvas.drawPath(
            ring,
            Paint()
              ..color = const Color(0xFFFF4A58).withValues(alpha: a * (1 + fierce * 0.6))
              ..style = PaintingStyle.stroke
              ..strokeWidth = w);
      }
      canvas.drawPath(
          ring,
          Paint()
            ..color = const Color(0xFFFF4554)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.1 * eye.k);
      if (open > 0.3) {
        final pupil = _onHead(head, r, az + p.lookX * 0.09, el - p.lookY * 0.08).at;
        canvas.drawCircle(pupil, 1.75 * (1 - p.surprise * 0.25), Paint()..color = Colors.white);
      }
      if (fierce > 0.05) {
        final a = _onHead(head, r, az + side * 0.24, el + 0.40).at, b = _onHead(head, r, az - side * 0.20, el + 0.22).at;
        canvas.drawLine(
            a,
            b,
            Paint()
              ..color = const Color(0xFFFF4554).withValues(alpha: fierce)
              ..strokeWidth = 1.9
              ..strokeCap = StrokeCap.round);
      }
    }
    // Mouth
    final m = _onHead(head, r, p.lookX * 0.05, -0.50);
    if (p.sleep) {
      canvas.drawOval(Rect.fromCenter(center: m.at, width: 2.4, height: 2.2), Paint()..color = _cloth.withValues(alpha: 0.7));
    } else if (p.talk > 0.05) {
      canvas.drawPath(oval(0.10 + p.talk * 0.03, 0.03 + p.talk * 0.10, -0.50, az: p.lookX * 0.05), Paint()..color = _cloth);
    } else if (p.surprise > 0.3) {
      canvas.drawPath(oval(0.07, 0.085, -0.50), Paint()..color = _cloth);
    } else {
      final a = _onHead(head, r, -0.15, -0.46 - fierce * 0.03).at, b = _onHead(head, r, 0.15, -0.46 + fierce * 0.03).at;
      final low = _onHead(head, r, 0, -0.58 + fierce * 0.05).at;
      canvas.drawPath(
          Path()
            ..moveTo(a.dx, a.dy)
            ..quadraticBezierTo(low.dx, low.dy, b.dx, b.dy),
          Paint()
            ..color = _cloth
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round);
    }
  }

  // ---- sword ----

  void _blade(Canvas canvas, _P hand, _P dir, double out) {
    final len = 34 * Curves.easeOut.transform(out.clamp(0, 1));
    final guard = _proj(hand + dir * 4), tip = _proj(hand + dir * (5 + len)), pommel = _proj(hand - dir * 5);
    final v = tip.at - guard.at;
    if (v.distance < 0.5) return;
    final u = v / v.distance, n = Offset(-u.dy, u.dx);
    Path side(double s) => Path()
      ..moveTo(guard.at.dx, guard.at.dy)
      ..lineTo(guard.at.dx + n.dx * 1.9 * s, guard.at.dy + n.dy * 1.9 * s)
      ..lineTo(tip.at.dx - u.dx * 5 + n.dx * 1.5 * s, tip.at.dy - u.dy * 5 + n.dy * 1.5 * s)
      ..lineTo(tip.at.dx, tip.at.dy)
      ..close();
    // Two faces of the blade catch the light differently.
    canvas.drawPath(side(1), Paint()..color = const Color(0xFFF4F8FC));
    canvas.drawPath(side(-1), Paint()..color = const Color(0xFF9FB0C2));
    _tube(canvas, _proj(hand - dir * 4), guard, 1.3, 1.3, _leather);
    canvas.drawLine(
        guard.at + n * 5.2,
        guard.at - n * 5.2,
        Paint()
          ..color = Brand.crimson
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round);
    _ball(canvas, pommel, 1.6, Brand.crimson);
  }

  /// A white arc behind the blade's tip, thinning out.
  void _trail(Canvas canvas, _P shoulder) {
    final now = MascotPose.slashAngle(p.slash), from = MascotPose.slashAngle(max(0.22, p.slash - 0.25));
    final root = _turn(shoulder, _yaw);
    Offset tip(double a) => _proj(root + _P(-sin(a), cos(a), 0.35).unit * 62, 0).at;
    const steps = 16;
    for (var i = 0; i < steps; i++) {
      canvas.drawLine(
          tip(from + (now - from) * i / steps),
          tip(from + (now - from) * (i + 1) / steps),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.8 * (i + 1) / steps)
            ..strokeWidth = 1 + 5 * (i + 1) / steps
            ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(MascotPainter old) => old.p != p;
}
