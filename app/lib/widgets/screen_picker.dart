import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme.dart';

/// Which screen or window to share, on a computer. Null when cancelled.
Future<String?> pickScreen(BuildContext context) => showDialog<String>(context: context, builder: (_) => const _ScreenPicker());

class _ScreenPicker extends StatefulWidget {
  const _ScreenPicker();

  @override
  State<_ScreenPicker> createState() => _ScreenPickerState();
}

class _ScreenPickerState extends State<_ScreenPicker> {
  late Future<List<DesktopCapturerSource>> _sources = _load();

  Future<List<DesktopCapturerSource>> _load() => desktopCapturer.getSources(types: [SourceType.Screen, SourceType.Window], thumbnailSize: ThumbnailSize(320, 200));

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Kya dikhana hai?', 'What do you want to share?')),
        content: SizedBox(
          width: 640,
          height: 420,
          child: FutureBuilder<List<DesktopCapturerSource>>(
            future: _sources,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(() => _sources = _load()),
                    child: Text(tr('List nahi mili. Dobara koshish karein', 'Could not list your screens. Try again')),
                  ),
                );
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final all = snap.data!;
              return ListView(children: [
                for (final (type, label) in [(SourceType.Screen, tr('Poori screen', 'Entire screen')), (SourceType.Window, tr('Ek window', 'A window'))]) ...[
                  Padding(padding: const EdgeInsets.only(top: 8, bottom: 8), child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final s in all.where((s) => s.type == type))
                      SizedBox(
                        width: 196,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.pop(context, s.id),
                          child: Column(children: [
                            Container(
                              height: 118,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(color: Brand.charcoal, borderRadius: BorderRadius.circular(12)),
                              alignment: Alignment.center,
                              child: s.thumbnail == null || s.thumbnail!.isEmpty
                                  ? const Icon(Icons.desktop_windows_rounded, color: Colors.white54, size: 34)
                                  : Image.memory(s.thumbnail!, fit: BoxFit.contain, gaplessPlayback: true),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ],
              ]);
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Rehne dein', 'Cancel')))],
      );
}
