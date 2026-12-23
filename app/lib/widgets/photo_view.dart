import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';

/// A profile or group photo, full screen: pinch or double-tap to zoom.
void openPhoto(BuildContext context, String title, Future<Uint8List?> bytes) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(title)),
      body: FutureBuilder<Uint8List?>(
        future: bytes,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final b = snap.data;
          if (b == null) {
            return Center(child: Text(tr('Tasveer nahi mili', 'No photo'), style: const TextStyle(color: Colors.white70)));
          }
          return InteractiveViewer(minScale: 1, maxScale: 5, child: Center(child: Image.memory(b, fit: BoxFit.contain)));
        },
      ),
    ),
  ));
}

/// The popup a tap on a chat's picture shows: the photo big, its name, and
/// buttons. Tapping the photo opens it full screen.
Future<void> showPhotoPopup(
  BuildContext context, {
  required String title,
  required Future<Uint8List?> bytes,
  required Widget fallback,
  required List<(IconData, String, VoidCallback)> actions,
}) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.symmetric(horizontal: 48, vertical: 80),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(fit: StackFit.expand, children: [
                FutureBuilder<Uint8List?>(
                  future: bytes,
                  builder: (context, snap) => snap.data == null
                      ? ClipRect(child: Transform.scale(scale: 1.35, child: FittedBox(fit: BoxFit.cover, child: fallback)))
                      : GestureDetector(
                          onTap: () {
                            Navigator.pop(ctx);
                            openPhoto(context, title, bytes);
                          },
                          child: Image.memory(snap.data!, fit: BoxFit.cover),
                        ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [Color(0x99000000), Color(0x00000000)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                    ),
                    child: Text(title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final (icon, label, go) in actions)
                IconButton(
                  tooltip: label,
                  icon: Icon(icon, color: Theme.of(ctx).colorScheme.primary),
                  onPressed: () {
                    Navigator.pop(ctx);
                    go();
                  },
                ),
            ]),
          ]),
        ),
      ),
    );
