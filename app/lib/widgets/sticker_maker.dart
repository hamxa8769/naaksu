import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme.dart';
import 'media_picker.dart';

/// A sticker from a photo: choose one, cut it out, add words. Returns a PNG
/// with a see-through background, or null.
Future<Uint8List?> makeSticker(BuildContext context) async {
  final photo = await pickOnePhoto(context);
  if (photo == null || !context.mounted) return null;
  final ui.Image image;
  try {
    image = await _decode(photo);
  } catch (e) {
    debugPrint('sticker: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Yeh photo nahi khul saki', 'Could not open this photo'))));
    }
    return null;
  }
  if (!context.mounted) return null;
  return Navigator.of(context).push<Uint8List>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => StickerMakerPage(image: image)));
}

/// At most 1200 pixels wide or high: plenty for a sticker, light on memory.
Future<ui.Image> _decode(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
    final k = min(1.0, 1200 / max(w, h));
    return ui.TargetImageSize(width: max(1, (w * k).round()), height: max(1, (h * k).round()));
  });
  return (await codec.getNextFrame()).image;
}

enum StickerCut { free, circle, rounded, whole }

/// What is being made. Everything is in units of a square with side 1.
class StickerDraft {
  final ui.Image image;
  StickerDraft(this.image);

  StickerCut cut = StickerCut.free;
  double zoom = 1;
  Offset shift = Offset.zero;
  List<Offset> line = []; // the finger's way round the subject
  bool closed = false;
  bool border = true;
  String text = '';
  Offset textAt = const Offset(0.5, 0.86);

  Rect get photo {
    final w = image.width.toDouble(), h = image.height.toDouble();
    final k = zoom / (cut == StickerCut.whole || cut == StickerCut.free ? max(w, h) : min(w, h));
    return Rect.fromCenter(center: const Offset(0.5, 0.5) + shift, width: w * k, height: h * k);
  }

  Path? get shape {
    switch (cut) {
      case StickerCut.circle:
        return Path()..addOval(const Rect.fromLTWH(0.06, 0.06, 0.88, 0.88));
      case StickerCut.rounded:
        return Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0.06, 0.06, 0.88, 0.88), const Radius.circular(0.16)));
      case StickerCut.whole:
        return Path()..addRRect(RRect.fromRectAndRadius(photo, const Radius.circular(0.04)));
      case StickerCut.free:
        if (!closed || line.length < 3) return null;
        // Smooth, not the corners of single finger positions.
        final p = Path()..moveTo((line.last.dx + line.first.dx) / 2, (line.last.dy + line.first.dy) / 2);
        for (var i = 0; i < line.length; i++) {
          final a = line[i], b = line[(i + 1) % line.length];
          p.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
        }
        return p..close();
    }
  }

  bool get ready => shape != null;

  TextPainter? words() {
    if (text.isEmpty) return null;
    TextPainter make(Paint p) => TextPainter(
          text: TextSpan(text: text, style: TextStyle(fontSize: 11, height: 1.1, fontWeight: FontWeight.w900, foreground: p)),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 92);
    _outline = make(Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.black);
    return make(Paint()..color = Colors.white);
  }

  TextPainter? _outline;

  Rect get textRect {
    final t = words();
    return t == null ? Rect.zero : Rect.fromCenter(center: textAt, width: t.width / 100, height: t.height / 100);
  }

  /// The finished sticker on a canvas whose unit is the square's side.
  void paint(Canvas canvas) {
    final s = shape;
    if (s != null) {
      if (border) {
        canvas.drawPath(
          s,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.05
            ..strokeJoin = StrokeJoin.round
            ..color = Colors.white,
        );
      }
      canvas.save();
      canvas.clipPath(s);
      _photo(canvas);
      canvas.restore();
    }
    final t = words();
    if (t != null) {
      canvas.save();
      canvas.translate(textAt.dx, textAt.dy);
      canvas.scale(0.01); // text is laid out at a readable size, then shrunk
      final at = Offset(-t.width / 2, -t.height / 2);
      _outline!.paint(canvas, at);
      t.paint(canvas, at);
      canvas.restore();
    }
  }

  void _photo(Canvas canvas, [Color? dim]) {
    final p = Paint()..filterQuality = FilterQuality.medium;
    if (dim != null) p.colorFilter = ColorFilter.mode(dim, BlendMode.srcATop);
    canvas.drawImageRect(image, Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()), photo, p);
  }

  /// A square PNG, filled by what was cut out.
  Future<Uint8List> render([int size = 400]) async {
    var r = shape!.getBounds().inflate(border ? 0.03 : 0.005);
    if (cut != StickerCut.whole && cut != StickerCut.free) r = r.intersect(photo.inflate(0.03));
    if (text.isNotEmpty) r = r.expandToInclude(textRect.inflate(0.02));
    final side = max(r.width, r.height);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)
      ..scale(size / side)
      ..translate(side / 2 - r.center.dx, side / 2 - r.center.dy);
    paint(canvas);
    final img = await rec.endRecording().toImage(size, size);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }
}

class StickerMakerPage extends StatefulWidget {
  final ui.Image image;
  const StickerMakerPage({super.key, required this.image});

  @override
  State<StickerMakerPage> createState() => _StickerMakerPageState();
}

class _StickerMakerPageState extends State<StickerMakerPage> {
  late final _d = StickerDraft(widget.image);
  bool _busy = false;

  // The gesture under way.
  bool _onText = false, _drawing = false;
  double _zoom0 = 1;

  void _start(ScaleStartDetails e, double side) {
    final at = e.localFocalPoint / side;
    _zoom0 = _d.zoom;
    _onText = _d.text.isNotEmpty && _d.textRect.inflate(0.05).contains(at);
    _drawing = !_onText && _d.cut == StickerCut.free && !_d.closed && e.pointerCount == 1;
    if (_drawing) setState(() => _d.line = [at]);
  }

  void _update(ScaleUpdateDetails e, double side) => setState(() {
        final by = e.focalPointDelta / side;
        if (_onText) {
          final t = _d.textAt + by;
          _d.textAt = Offset(t.dx.clamp(0.0, 1.0), t.dy.clamp(0.0, 1.0));
        } else if (_drawing && e.pointerCount == 1) {
          final at = e.localFocalPoint / side;
          if ((at - _d.line.last).distance > 0.008) _d.line.add(at);
        } else {
          if (_drawing) _d.line = [];
          _drawing = false;
          _d.zoom = (_zoom0 * e.scale).clamp(0.5, 5.0);
          _d.shift += by;
        }
      });

  void _end() {
    if (!_drawing) return;
    _drawing = false;
    final xs = _d.line.map((p) => p.dx), ys = _d.line.map((p) => p.dy);
    // A tap or a tiny scratch is not a cut-out.
    final big = _d.line.length > 8 && xs.reduce(max) - xs.reduce(min) > 0.1 && ys.reduce(max) - ys.reduce(min) > 0.1;
    setState(() => big ? _d.closed = true : _d.line = []);
  }

  Future<void> _words() async {
    final c = TextEditingController(text: _d.text);
    final t = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Sticker par likhein', 'Text on the sticker')),
        content: TextField(controller: c, autofocus: true, maxLength: 40, onSubmitted: (v) => Navigator.pop(ctx, v)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Rehne dein', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('Theek hai', 'OK'))),
        ],
      ),
    );
    if (t != null && mounted) setState(() => _d.text = t.trim());
  }

  Future<void> _done() async {
    setState(() => _busy = true);
    try {
      final png = await _d.render();
      if (mounted) Navigator.pop(context, png);
    } catch (e) {
      debugPrint('sticker: $e');
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Sticker nahi ban saka', 'Could not make the sticker'))));
      }
    }
  }

  @override
  void dispose() {
    widget.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hint = switch (_d.cut) {
      StickerCut.free when !_d.closed => tr('Jo cheez rakhni hai us ke gird ungli se daira banayein', 'Draw around what you want to keep'),
      _ => tr('Photo ko khiskayein, do ungliyon se bara karein', 'Drag the photo, pinch to zoom'),
    };
    Widget option(StickerCut cut, IconData icon, String label) => ChoiceChip(
          avatar: Icon(icon, size: 18),
          label: Text(label),
          showCheckmark: false,
          selected: _d.cut == cut,
          onSelected: (_) => setState(() {
            _d
              ..cut = cut
              ..zoom = 1
              ..shift = Offset.zero
              ..line = []
              ..closed = false;
          }),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Sticker banayein', 'Create sticker')),
        actions: [
          IconButton(
            tooltip: tr('Dobara kaatein', 'Cut again'),
            onPressed: _d.line.isEmpty
                ? null
                : () => setState(() {
                      _d.line = [];
                      _d.closed = false;
                    }),
            icon: const Icon(Icons.undo_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(padding: const EdgeInsets.all(12), child: Text(hint, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor))),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(builder: (context, box) {
                  final side = box.maxWidth;
                  return GestureDetector(
                    onScaleStart: (e) => _start(e, side),
                    onScaleUpdate: (e) => _update(e, side),
                    onScaleEnd: (_) => _end(),
                    child: ClipRect(child: CustomPaint(size: Size.square(side), painter: _MakerPainter(_d))),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.center, children: [
            option(StickerCut.free, Icons.content_cut_rounded, tr('Haath se', 'Freehand')),
            option(StickerCut.circle, Icons.circle_outlined, tr('Gol', 'Circle')),
            option(StickerCut.rounded, Icons.crop_square_rounded, tr('Chokor', 'Square')),
            option(StickerCut.whole, Icons.photo_outlined, tr('Poori photo', 'Whole photo')),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: Row(children: [
              IconButton.filledTonal(tooltip: tr('Likhein', 'Add text'), onPressed: _words, icon: const Icon(Icons.title_rounded)),
              const SizedBox(width: 8),
              FilterChip(label: Text(tr('Safed kinara', 'White edge')), selected: _d.border, onSelected: (v) => setState(() => _d.border = v)),
              const Spacer(),
              FilledButton.icon(
                onPressed: _d.ready && !_busy ? _done : null,
                icon: const Icon(Icons.check_rounded),
                label: Text(tr('Bana dein', 'Done')),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _MakerPainter extends CustomPainter {
  final StickerDraft d;
  _MakerPainter(this.d);

  @override
  void paint(Canvas canvas, Size size) {
    // Squares, as everywhere, for "see-through".
    final light = Paint()..color = const Color(0xFFDADCE0), dark = Paint()..color = const Color(0xFFC3C6CC);
    canvas.drawRect(Offset.zero & size, light);
    final q = size.width / 20;
    for (var y = 0; y < 20; y++) {
      for (var x = y % 2; x < 20; x += 2) {
        canvas.drawRect(Rect.fromLTWH(x * q, y * q, q, q), dark);
      }
    }
    canvas.scale(size.width);
    // What is cut away stays faintly visible while working.
    d._photo(canvas, d.ready ? const Color(0xA6000000) : null);
    d.paint(canvas);
    if (d.cut == StickerCut.free && !d.closed && d.line.length > 1) {
      final p = Path()..addPolygon(d.line, false);
      for (final (w, c) in [(0.016, Colors.white), (0.008, Brand.crimson)]) {
        canvas.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = c,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MakerPainter old) => true;
}
