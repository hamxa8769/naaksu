import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:material_ui/material_ui.dart';

import '../data/prefs.dart';
import '../data/rich.dart';
import '../l10n.dart';
import '../theme.dart';
import 'naaksu_stickers.dart';

/// Emoji and stickers under the message box, in the keyboard's place: search,
/// recent ones, categories, skin tones (hold an emoji), and sticker packs.
class EmojiPanel extends StatefulWidget {
  final TextEditingController controller; // emoji go in at the cursor
  final VoidCallback onChanged;
  final ValueChanged<Sticker> onSticker;
  const EmojiPanel({super.key, required this.controller, required this.onChanged, required this.onSticker});

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  static bool _stickers = false; // opens where it was left

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).extension<ChatColors>()!.inputBar;
    return Container(
      height: (MediaQuery.sizeOf(context).height * 0.42).clamp(240.0, 360.0),
      color: bg,
      child: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: _stickers
                ? StickerGrid(onPick: widget.onSticker)
                : EmojiPicker(
                    textEditingController: widget.controller,
                    onEmojiSelected: (_, _) => widget.onChanged(),
                    onBackspacePressed: widget.onChanged,
                    config: emojiConfig(context, bg),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                const ButtonSegment(value: false, icon: Icon(Icons.emoji_emotions_outlined, size: 18), label: Text('Emoji')),
                ButtonSegment(value: true, icon: const Icon(Icons.sticky_note_2_outlined, size: 18), label: Text(tr('Stickers', 'Stickers'))),
              ],
              selected: {_stickers},
              onSelectionChanged: (s) => setState(() => _stickers = s.first),
            ),
          ),
        ]),
      ),
    );
  }
}

Config emojiConfig(BuildContext context, Color bg, {bool backspace = true}) {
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
    bottomActionBarConfig: BottomActionBarConfig(showBackspaceButton: backspace, backgroundColor: bg, buttonColor: Colors.transparent, buttonIconColor: hint),
    searchViewConfig: SearchViewConfig(
      backgroundColor: bg,
      buttonIconColor: hint,
      hintText: tr('Emoji talash karein (English)', 'Search emoji'),
      hintTextStyle: TextStyle(color: hint),
      inputTextStyle: TextStyle(color: theme.colorScheme.onSurface),
    ),
  );
}

/// Every sticker pack, with the ones used last on top.
class StickerGrid extends StatelessWidget {
  final ValueChanged<Sticker> onPick;
  const StickerGrid({super.key, required this.onPick});

  static Sticker _of(String code) => code.startsWith('n:') ? Sticker.ofNaaksu(code.substring(2)) : Sticker(code);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Prefs.recentStickers,
        builder: (context, recent, _) => CustomScrollView(slivers: [
          for (final (name, codes) in [
            if (recent.isNotEmpty) (tr('Haal hi mein', 'Recent'), recent),
            ('Naaksu', [for (final id in Sticker.naaksuPack.keys) 'n:$id']),
            for (final p in Sticker.packs.entries) (p.key, p.value),
          ]) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(name, style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600, fontSize: 13)),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              sliver: SliverGrid.extent(
                maxCrossAxisExtent: 92,
                children: [
                  for (final code in codes)
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Prefs.addRecentSticker(code);
                        onPick(_of(code));
                      },
                      child: Center(
                        child: code.startsWith('n:')
                            ? IgnorePointer(child: NaaksuStickerView(id: code.substring(2), size: 72))
                            : Text(code, style: const TextStyle(fontSize: 44)),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
        ]),
      );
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
