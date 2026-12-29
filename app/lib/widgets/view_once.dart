import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../data/media.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import 'files_io.dart' if (dart.library.js_interop) 'files_web.dart';
import 'media_viewer.dart';
import 'media_widgets.dart';

/// The line of a view-once message in the chat: waiting, or already seen.
class OnceTile extends StatelessWidget {
  final Message m;
  final MediaRef media;
  final Color color, meta;
  const OnceTile({super.key, required this.m, required this.media, required this.color, required this.meta});

  @override
  Widget build(BuildContext context) {
    final kind = switch (media.mime.split('/').first) {
      'video' => 'Video',
      'audio' => 'Voice message',
      _ => 'Photo',
    };
    final open = !m.fromMe && !media.gone;
    return InkWell(
      onTap: open ? () => openOnce(context, m, media) : null,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: open ? Brand.mint : meta, width: 2)),
            child: media.gone ? Icon(Icons.check_rounded, size: 15, color: meta) : Text('1', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: open ? Brand.mint : meta)),
          ),
          const SizedBox(width: 10),
          Text(media.gone ? tr('Dekh liya gaya', 'Opened') : kind, style: TextStyle(fontSize: 15.5, fontWeight: open ? FontWeight.w700 : FontWeight.w500, color: media.gone ? meta : color)),
        ]),
      ),
    );
  }
}

const _window = MethodChannel('naaksu/window');

/// Android: no screenshots or recordings while it is open.
Future<void> _secure(bool on) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _window.invokeMethod('secure', on);
  } catch (_) {}
}

/// Shows it this once. It counts as seen as soon as it is here in full: with
/// no internet it can still be opened later.
Future<void> openOnce(BuildContext context, Message m, MediaRef media) async {
  final s = Services.of(context);
  final nav = Navigator.of(context, rootNavigator: true);
  final toast = ScaffoldMessenger.of(context);
  try {
    await s.sync.media.bytes(media);
  } catch (e) {
    toast.showSnackBar(SnackBar(content: Text('$e')));
    return;
  }
  // Tapped twice, or taken back meanwhile.
  final now = await s.db.messageById(m.id);
  if (now == null || now.kind != 'once' || (MediaRef.tryParse(now.body)?.gone ?? true)) return;
  await _secure(true);
  await s.sync.onceOpened(now);
  try {
    await nav.push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => _OncePage(media: media)));
  } finally {
    await s.sync.media.forget(media);
    await dropTempFile(media.cacheKey);
    await _secure(false);
  }
}

class _OncePage extends StatelessWidget {
  final MediaRef media;
  const _OncePage({required this.media});

  @override
  Widget build(BuildContext context) {
    final kind = media.mime.split('/').first;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(tr('Ek baar dekhne wala', 'View once'), style: const TextStyle(color: Colors.white, fontSize: 18))),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: switch (kind) {
              'video' => OnceVideo(media: media),
              'audio' => Center(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                    child: VoiceNote(media: media, color: Brand.crimson, meta: Colors.black54),
                  ),
                ),
              _ => InteractiveViewer(
                  maxScale: 5,
                  child: SizedBox.expand(
                    child: FutureBuilder<Uint8List>(
                      future: Services.of(context).sync.media.bytes(media),
                      builder: (_, snap) => snap.hasData ? Image.memory(snap.data!, fit: BoxFit.contain) : const SizedBox(),
                    ),
                  ),
                ),
            },
          ),
          if (media.caption.isNotEmpty)
            Padding(padding: const EdgeInsets.all(16), child: Text(media.caption, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16))),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
            child: Text(tr('Band karte hi yeh hamesha ke liye chala jayega.', 'It is gone for good when you close this.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, fontSize: 13)),
          ),
        ]),
      ),
    );
  }
}
