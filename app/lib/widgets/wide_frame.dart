import 'package:material_ui/material_ui.dart';

/// On a computer or a big tablet, a secondary screen (settings, info, lists)
/// sits as a centred panel instead of stretching edge to edge, the way
/// desktop apps show such pages. On phones it changes nothing.
class WideFrame extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const WideFrame({super.key, required this.child, this.maxWidth = 760});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 900) return child;
        final theme = Theme.of(context);
        final dark = theme.brightness == Brightness.dark;
        return ColoredBox(
          color: dark ? const Color(0xFF101117) : const Color(0xFFEDE9E7),
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: box.maxHeight > 700 ? 28 : 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.45 : 0.10), blurRadius: 30, offset: const Offset(0, 10))],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: MediaQuery.removePadding(context: context, removeTop: true, removeBottom: true, child: child),
                  ),
                ),
              ),
            ),
          ),
        );
      });
}
