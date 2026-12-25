import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Room for the list and a chat side by side: a computer window, half of a
/// laptop's screen, a tablet. Not a phone on its side, which is too low.
bool twoPane(Size s) => s.width >= 660 && s.height >= 520;

/// On a computer or a big tablet, a secondary screen (settings, info, lists)
/// sits as a centred panel instead of stretching edge to edge, the way
/// desktop apps show such pages, and Esc closes it. On phones it changes nothing.
class WideFrame extends StatefulWidget {
  final Widget child;
  final double maxWidth;
  const WideFrame({super.key, required this.child, this.maxWidth = 760});

  @override
  State<WideFrame> createState() => _WideFrameState();
}

class _WideFrameState extends State<WideFrame> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  // Not a focus shortcut: that would take the cursor from the page's own fields.
  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape || !mounted) return false;
    final view = View.of(context);
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent || route.isFirst || view.physicalSize.width / view.devicePixelRatio < 900) return false;
    Navigator.of(context).maybePop();
    return true;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 900) return widget.child;
        final theme = Theme.of(context);
        final dark = theme.brightness == Brightness.dark;
        return ColoredBox(
          color: dark ? const Color(0xFF101117) : const Color(0xFFEDE9E7),
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: box.maxHeight > 700 ? 28 : 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.maxWidth),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.45 : 0.10), blurRadius: 30, offset: const Offset(0, 10))],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: MediaQuery.removePadding(context: context, removeTop: true, removeBottom: true, child: widget.child),
                  ),
                ),
              ),
            ),
          ),
        );
      });
}
