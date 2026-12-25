import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/data/media.dart';
import 'package:naaksu/data/rich.dart';
import 'package:naaksu/theme.dart';
import 'package:naaksu/widgets/common.dart';
import 'package:naaksu/widgets/hold_button.dart';
import 'package:naaksu/widgets/rich_widgets.dart';
import 'package:naaksu/widgets/sticker_maker.dart';

void main() {
  testWidgets('holding the mic records until the finger is up; a tap is only a tap', (tester) async {
    final log = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: HoldButton(
            icon: Icons.mic_rounded,
            label: 'mic',
            onTap: () => log.add('tap'),
            onHold: () => log.add('hold'),
            onMove: (d) => log.add('move ${d.dx.round()}'),
            onRelease: () => log.add('up'),
          ),
        ),
      ),
    ));
    await tester.tap(find.byType(HoldButton));
    await tester.pump(const Duration(milliseconds: 500));
    expect(log, ['up', 'tap']);
    log.clear();
    final finger = await tester.startGesture(tester.getCenter(find.byType(HoldButton)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(log, ['hold']);
    await finger.moveBy(const Offset(-130, 0));
    expect(log.last, 'move -130');
    await finger.up();
    await tester.pumpAndSettle();
    expect(log.last, 'up');
    expect(log, isNot(contains('tap')));
    // Android's permission question takes the finger away.
    log.clear();
    final taken = await tester.startGesture(tester.getCenter(find.byType(HoldButton)));
    await tester.pump(const Duration(milliseconds: 300));
    await taken.cancel();
    expect(log, ['hold', 'up']);
  });

  testWidgets('holding send offers times to send later', (tester) async {
    DateTime? at;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => TextButton(onPressed: () async => at = await askWhen(context), child: const Text('go'))),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.wb_sunny_outlined));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    expect(at, DateTime(now.year, now.month, now.day + 1, 9));
  });

  test('a photo sticker keeps its file, and older apps still show an emoji', () {
    const ref = MediaRef(blob: 'b1', key: 'k1', mime: 'image/png', size: 9, name: MediaRef.stickerName);
    final body = ref.encode(forWire: true);
    expect((jsonDecode(body) as Map)['e'], '🖼️');
    final s = Sticker.tryParse(body)!;
    expect((s.photo!.blob, s.photo!.key), ('b1', 'k1'));
    expect(Sticker.tryParse(const Sticker('😂').encode())!.photo, isNull);
  });

  testWidgets('sticker maker: draw around it, and get a cut-out with a clear background', (tester) async {
    await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 80, 60), Paint()..color = const Color(0xFF00AA00));
      final image = await rec.endRecording().toImage(80, 60);
      final d = StickerDraft(image);
      expect(d.ready, isFalse, reason: 'nothing cut out yet');
      d
        ..line = [const Offset(0.3, 0.3), const Offset(0.7, 0.3), const Offset(0.7, 0.7), const Offset(0.3, 0.7)]
        ..closed = true;
      Future<ByteData> pixels(Uint8List png) async {
        final img = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
        expect((img.width, img.height), (100, 100));
        return (await img.toByteData())!;
      }

      final px = await pixels(await d.render(100));
      int alpha(ByteData b, int x, int y) => b.getUint8((y * 100 + x) * 4 + 3);
      expect(alpha(px, 0, 0), 0, reason: 'outside the line');
      expect(alpha(px, 50, 50), 255);
      expect(px.getUint8((50 * 100 + 50) * 4 + 1), 0xAA);
      for (final cut in [StickerCut.circle, StickerCut.rounded, StickerCut.whole]) {
        d.cut = cut;
        d.text = 'Salam';
        expect(alpha(await pixels(await d.render(100)), 50, 50), 255, reason: '$cut');
      }
    });
  });

  testWidgets('the maker page cuts along the finger', (tester) async {
    late ui.Image image;
    await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 80, 80), Paint()..color = const Color(0xFF00AA00));
      image = await rec.endRecording().toImage(80, 80);
    });
    await tester.pumpWidget(MaterialApp(home: StickerMakerPage(image: image)));
    FilledButton done() => tester.widget(find.ancestor(of: find.byIcon(Icons.check_rounded), matching: find.bySubtype<FilledButton>()));
    expect(done().onPressed, isNull);
    final paint = find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_MakerPainter');
    final c = tester.getCenter(paint);
    final g = await tester.startGesture(c + const Offset(-80, -80));
    for (final to in [const Offset(80, -80), const Offset(80, 80), const Offset(-80, 80), const Offset(-80, -70)]) {
      for (var i = 0; i < 4; i++) {
        final at = await Future.value(to);
        await g.moveTo(c + at * ((i + 1) / 4) + Offset(i.toDouble(), 0));
        await tester.pump();
      }
    }
    await g.up();
    await tester.pump();
    expect(done().onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the dotted wallpaper paints', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: const ChatWallpaper(child: SizedBox.expand())));
    expect(tester.takeException(), isNull);
  });
}
