import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../data/db.dart';
import '../data/prefs.dart';
import '../data/rich.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import 'naaksu_stickers.dart';
import 'rich_widgets.dart' show TextSticker;
import 'sticker_maker.dart';

/// Emoji and stickers under the message box, in the keyboard's place: search,
/// recent ones, categories, skin tones (hold an emoji), and sticker packs.
class EmojiPanel extends StatefulWidget {
  final TextEditingController controller; // emoji go in at the cursor
  final VoidCallback onChanged;
  final ValueChanged<Sticker> onSticker;
  final ValueChanged<Uint8List> onPhotoSticker;
  const EmojiPanel({super.key, required this.controller, required this.onChanged, required this.onSticker, required this.onPhotoSticker});

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  static bool _stickers = false; // opens where it was left

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).extension<ChatColors>()!.inputBar;
    return Container(
      height: (MediaQuery.sizeOf(context).height * 0.42).clamp(160.0, 360.0),
      color: bg,
      child: SafeArea(
        top: false,
        child: _stickers
                ? Column(children: [
                    Expanded(child: StickerGrid(onPick: widget.onSticker, onPhoto: widget.onPhotoSticker)),
                    _bar(),
                  ])
                : EmojiPicker(
                    textEditingController: widget.controller,
                    onEmojiSelected: (_, _) => widget.onChanged(),
                    onBackspacePressed: widget.onChanged,
                    config: emojiConfig(context, bg, bar: (config, state, search) => _bar(search: search, erase: state.onBackspacePressed)),
                  ),
      ),
    );
  }

  /// One bar under both: search, Emoji | Stickers, backspace.
  Widget _bar({VoidCallback? search, VoidCallback? erase}) {
    final theme = Theme.of(context);
    Widget half(bool stickers, IconData icon, String label) {
      final on = _stickers == stickers;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() => _stickers = stickers),
          child: Container(
            width: 56,
            height: 32,
            decoration: BoxDecoration(color: on ? theme.hintColor.withValues(alpha: 0.25) : null, borderRadius: BorderRadius.circular(18)),
            child: Icon(icon, size: 21, color: on ? theme.colorScheme.onSurface : theme.hintColor),
          ),
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: Row(children: [
        SizedBox(
          width: 52,
          child: search == null ? null : IconButton(tooltip: tr('Emoji talash karein', 'Search emoji'), icon: Icon(Icons.search_rounded, color: theme.hintColor), onPressed: search),
        ),
        const Spacer(),
        Container(
          decoration: BoxDecoration(color: theme.hintColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(18)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            half(false, Icons.emoji_emotions_outlined, 'Emoji'),
            half(true, Icons.sticky_note_2_outlined, 'Stickers'),
          ]),
        ),
        const Spacer(),
        SizedBox(
          width: 52,
          child: erase == null ? null : IconButton(tooltip: tr('Mitayein', 'Delete'), icon: Icon(Icons.backspace_outlined, size: 21, color: theme.hintColor), onPressed: erase),
        ),
      ]),
    );
  }
}

Config emojiConfig(BuildContext context, Color bg, {bool backspace = true, BottomActionBarBuilder? bar}) {
  final theme = Theme.of(context);
  final hint = theme.hintColor;
  return Config(
    height: double.infinity,
    // Asking the phone which emoji it can draw only exists on Android.
    checkPlatformCompatibility: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
    emojiViewConfig: EmojiViewConfig(
      columns: (MediaQuery.sizeOf(context).width / 46).floor().clamp(8, 16),
      emojiSizeMax: 28,
      backgroundColor: bg,
      recentsLimit: 40,
      noRecents: Text(tr('Abhi koi emoji istemal nahi hua', 'No recent emoji yet'), style: TextStyle(color: hint)),
    ),
    skinToneConfig: SkinToneConfig(dialogBackgroundColor: theme.colorScheme.surfaceContainerHighest, indicatorColor: hint, rememberSkinTone: true),
    categoryViewConfig: CategoryViewConfig(
      initCategory: Category.SMILEYS,
      backgroundColor: bg,
      indicatorColor: Brand.crimson,
      iconColor: hint,
      iconColorSelected: Brand.crimson,
      backspaceColor: hint,
      dividerColor: theme.dividerColor.withValues(alpha: 0.2),
    ),
    bottomActionBarConfig: BottomActionBarConfig(showBackspaceButton: backspace, backgroundColor: bg, buttonColor: Colors.transparent, buttonIconColor: hint, customBottomActionBar: bar),
    searchViewConfig: SearchViewConfig(
      backgroundColor: bg,
      buttonIconColor: hint,
      hintText: tr('Emoji talash karein (English)', 'Search emoji'),
      hintTextStyle: TextStyle(color: hint),
      inputTextStyle: TextStyle(color: theme.colorScheme.onSurface),
    ),
  );
}

class _TextStickerDialog extends StatefulWidget {
  const _TextStickerDialog();

  @override
  State<_TextStickerDialog> createState() => _TextStickerDialogState();
}

class _TextStickerDialogState extends State<_TextStickerDialog> {
  final _text = TextEditingController();
  int _color = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _text.text.trim();
    return AlertDialog(
      title: Text(tr('Likh kar sticker', 'Text sticker')),
      content: SizedBox(
        width: 320,
        child: ListView(shrinkWrap: true, children: [
          SizedBox(height: 150, child: Center(child: TextSticker(text: t.isEmpty ? 'Naaksu' : t, color: _color))),
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            for (var i = 0; i < TextSticker.colors.length; i++)
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => _color = i),
                child: CircleAvatar(radius: 16, backgroundColor: TextSticker.colors[i], child: i == _color ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null),
              ),
          ]),
          TextField(controller: _text, autofocus: true, maxLength: Sticker.maxText, decoration: InputDecoration(hintText: tr('Kuch likhein', 'Write something')), onChanged: (_) => setState(() {})),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Rehne dein', 'Cancel'))),
        FilledButton(onPressed: t.isEmpty ? null : () => Navigator.pop(context, Sticker.ofText(t, _color)), child: Text(tr('Bhejein', 'Send'))),
      ],
    );
  }
}

/// Stickers, WhatsApp style: a row of packs on top, the chosen one below.
/// "Mine" begins with making a new one from a photo.
class StickerGrid extends StatefulWidget {
  final ValueChanged<Sticker> onPick;
  final ValueChanged<Uint8List> onPhoto; // one of my own, as a PNG
  const StickerGrid({super.key, required this.onPick, required this.onPhoto});

  @override
  State<StickerGrid> createState() => _StickerGridState();
}

class _StickerGridState extends State<StickerGrid> {
  static String? _pack; // stays where it was left

  AppDb get _db => Services.of(context).db;

  Future<void> _make() async {
    final png = await makeSticker(context);
    if (png == null || !mounted) return;
    await saveSticker(_db, png);
    if (mounted) setState(() => _pack = 'mine');
  }

  Future<void> _write() async {
    final st = await showDialog<Sticker>(context: context, builder: (_) => const _TextStickerDialog());
    if (st != null) widget.onPick(st);
  }

  Future<void> _remove(String key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Yeh sticker hata dein?', 'Remove this sticker?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Rehne dein', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Hata dein', 'Remove'))),
        ],
      ),
    );
    if (ok == true) await Prefs.setMySticker(key, on: false);
  }

  Widget _tile(String code) {
    if (code.startsWith('p:')) {
      final key = code.substring(2);
      return FutureBuilder<Uint8List?>(
        key: ValueKey(code),
        future: _MySticker.load(_db, key),
        builder: (context, snap) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: snap.data == null
              ? null
              : () {
                  Prefs.addRecentSticker(code);
                  widget.onPhoto(snap.data!);
                },
          onLongPress: () => _remove(key),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: snap.data == null ? const SizedBox() : Image.memory(snap.data!, fit: BoxFit.contain, cacheWidth: 240, gaplessPlayback: true),
          ),
        ),
      );
    }
    final own = code.startsWith('n:');
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        Prefs.addRecentSticker(code);
        widget.onPick(own ? Sticker.ofNaaksu(code.substring(2)) : Sticker(code));
      },
      child: Center(
        child: own ? IgnorePointer(child: NaaksuStickerView(id: code.substring(2), size: 72)) : Text(code, style: const TextStyle(fontSize: 48)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Prefs.recentStickers, Prefs.myStickers]),
        builder: (context, _) {
          final hint = Theme.of(context).hintColor;
          final recent = Prefs.recentStickers.value;
          final packs = <(String, String, Widget, List<String>)>[
            if (recent.isNotEmpty) ('recent', tr('Haal hi mein', 'Recent'), Icon(Icons.schedule_rounded, color: hint), recent),
            ('mine', tr('Mere stickers', 'My stickers'), Icon(Icons.add_photo_alternate_outlined, color: hint), [for (final k in Prefs.myStickers.value) 'p:$k']),
            ('naaksu', 'Naaksu', const EmojiView('n:salam', size: 24), [for (final id in Sticker.naaksuPack.keys) 'n:$id']),
            for (final p in Sticker.packs.entries) (p.key, p.key, Text(p.value.first, style: const TextStyle(fontSize: 22)), p.value),
          ];
          final now = packs.firstWhere((p) => p.$1 == _pack, orElse: () => packs.firstWhere((p) => p.$4.isNotEmpty)); // not an empty "mine"
          return Column(children: [
            SizedBox(
              height: 46,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 6), children: [
                for (final p in packs)
                  Tooltip(
                    message: p.$2,
                    child: InkWell(
                      onTap: () => setState(() => _pack = p.$1),
                      child: Container(
                        width: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(width: 2.5, color: p.$1 == now.$1 ? Brand.crimson : Colors.transparent)),
                        ),
                        child: p.$3,
                      ),
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: GridView.extent(
                key: PageStorageKey(now.$1),
                maxCrossAxisExtent: 96,
                padding: const EdgeInsets.all(8),
                children: [
                  if (now.$1 == 'mine' || now.$1 == 'recent')
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _make,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const CircleAvatar(radius: 24, backgroundColor: Brand.crimson, child: Icon(Icons.add_rounded, color: Colors.white, size: 28)),
                        const SizedBox(height: 4),
                        Text(tr('Banayein', 'Create'), style: const TextStyle(fontSize: 12.5)),
                      ]),
                    ),
                  if (now.$1 == 'mine' || now.$1 == 'recent')
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _write,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const CircleAvatar(radius: 24, backgroundColor: Brand.mint, child: Text('Aa', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900))),
                        const SizedBox(height: 4),
                        Text(tr('Likh kar', 'Text'), style: const TextStyle(fontSize: 12.5)),
                      ]),
                    ),
                  for (final code in now.$4) _tile(code),
                ],
              ),
            ),
          ]);
        },
      );
}

class _MySticker {
  static final _loaded = <String, Future<Uint8List?>>{};
  static Future<Uint8List?> load(AppDb db, String key) => _loaded[key] ??= db.cachedMedia(key).then((m) => m?.bytes);
}

/// Adds a picture to "My stickers" on this phone.
Future<void> saveSticker(AppDb db, Uint8List png) async {
  final key = 'sticker-${const Uuid().v4()}';
  await db.cacheMedia(key, 'image/png', png);
  await Prefs.setMySticker(key, on: true);
}

/// Any emoji as a reaction, Naaksu's own first.
Future<String?> pickReaction(BuildContext context) => showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final bg = Theme.of(ctx).colorScheme.surfaceContainerLow;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SizedBox(
            height: 400,
            child: Column(children: [
              SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final id in Sticker.naaksuPack.keys)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => Navigator.pop(ctx, 'n:$id'),
                        child: SizedBox(width: 52, child: Center(child: EmojiView('n:$id', size: 38))),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: EmojiPicker(onEmojiSelected: (_, e) => Navigator.pop(ctx, e.emoji), config: emojiConfig(ctx, bg, backspace: false)),
              ),
            ]),
          ),
        );
      },
    );
