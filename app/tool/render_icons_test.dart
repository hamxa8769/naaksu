// Renders the Naaksu logo to PNGs for flutter_launcher_icons.
// Run with: flutter test tool/render_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/theme.dart';
import 'package:naaksu/widgets/logo.dart';

Future<void> render(WidgetTester t, Widget child, String path) async {
  final key = GlobalKey();
  await t.pumpWidget(Center(
    child: RepaintBoundary(
      key: key,
      child: SizedBox.square(dimension: 1024, child: child),
    ),
  ));
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await t.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!);
}

void main() {
  testWidgets('render icons', (t) async {
    t.view.physicalSize = const Size(1200, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    // Full-bleed square: iOS / Android legacy / web / Windows (the OS rounds corners).
    await render(
      t,
      const ColoredBox(color: Brand.charcoal, child: NaaksuLogo(size: 1024, tile: false)),
      'assets/icon/icon.png',
    );
    // Rounded tile, transparent corners: splash and in-app use.
    await render(t, const NaaksuLogo(size: 1024), 'assets/icon/icon_tile.png');
    // Android adaptive foreground: art kept inside the central safe zone.
    await render(
      t,
      const Center(child: NaaksuLogo(size: 640, tile: false)),
      'assets/icon/icon_fg.png',
    );
  });
}
