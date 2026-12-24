import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Light and shade for Naaksu, worked out once and used for every frame.
///
/// A gradient made anew for each limb of each frame means over a thousand
/// textures a second on phones that draw with OpenGL: hot, slow, and enough
/// to bring down the Android emulator. Here each set of colours becomes one
/// small picture, which is then only moved and stretched.
class MascotShade {
  static const _n = 64;
  static final _made = <String, ui.Image?>{}; // null while being made

  /// Counts up when a picture is ready, so a figure standing still is redrawn.
  static final ready = ValueNotifier(0);

  /// How many different pictures there are: a handful, however long he moves.
  static int get count => _made.length;

  static ui.Image? _get(List<ui.Color> colors, List<double> stops, bool round) {
    final key = '$round ${colors.map((c) => c.toARGB32()).join(',')} ${stops.join(',')}';
    if (_made.containsKey(key)) return _made[key];
    _made[key] = null;
    final h = round ? _n : 1;
    final px = Uint8List(_n * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < _n; x++) {
        final t = round ? sqrt(pow(x + 0.5 - _n / 2, 2) + pow(y + 0.5 - _n / 2, 2)) / (_n / 2 - 1) : x / (_n - 1);
        final c = at(colors, stops, t);
        final i = (y * _n + x) * 4;
        px[i] = (c.r * c.a * 255).round();
        px[i + 1] = (c.g * c.a * 255).round();
        px[i + 2] = (c.b * c.a * 255).round();
        px[i + 3] = (c.a * 255).round();
      }
    }
    ui.decodeImageFromPixels(px, _n, h, ui.PixelFormat.rgba8888, (image) {
      _made[key] = image;
      ready.value++;
    });
    return null;
  }

  /// The colour at [t] (0 to 1) along the stops.
  static ui.Color at(List<ui.Color> colors, List<double> stops, double t) {
    if (t <= stops.first) return colors.first;
    for (var i = 1; i < stops.length; i++) {
      if (t <= stops[i]) return ui.Color.lerp(colors[i - 1], colors[i], (t - stops[i - 1]) / (stops[i] - stops[i - 1]))!;
    }
    return colors.last;
  }

  static ui.Paint _paint(ui.Image? image, ui.Color plain, Float64List matrix) {
    final p = ui.Paint();
    if (image == null) return p..color = plain; // for a frame or two
    return p..shader = ui.ImageShader(image, ui.TileMode.clamp, ui.TileMode.clamp, matrix, filterQuality: ui.FilterQuality.low);
  }

  static Float64List _matrix(double a, double b, double c, double d, double x, double y) =>
      Float64List.fromList([a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, x, y, 0, 1]);

  /// Colours running in a line from [from] to [to].
  static ui.Paint line(ui.Offset from, ui.Offset to, List<ui.Color> colors, List<double> stops) {
    final u = (to - from) / _n.toDouble();
    return _paint(_get(colors, stops, false), colors[colors.length ~/ 2], _matrix(u.dx, u.dy, -u.dy, u.dx, from.dx, from.dy));
  }

  /// Colours running outward from [center]; [ry] squashes the circle.
  static ui.Paint round(ui.Offset center, double r, List<ui.Color> colors, List<double> stops, {double? ry}) {
    final h = ry ?? r;
    return _paint(_get(colors, stops, true), colors[colors.length ~/ 2], _matrix(r * 2 / _n, 0, 0, h * 2 / _n, center.dx - r, center.dy - h));
  }
}
