import 'package:material_ui/material_ui.dart';

import '../l10n.dart';

const quickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// The quick reactions, right above the chosen message (below it when there
/// is no room above), and moving with it as the chat scrolls. Fills the
/// message list; only the bar itself takes taps.
class ReactionBar extends StatelessWidget {
  final GlobalKey message; // the chosen message
  final GlobalKey area; // what this fills: the message list
  final ScrollController scroll;
  final bool mine; // my messages sit on the right
  final void Function(String) onPick;
  final VoidCallback onMore;
  const ReactionBar({super.key, required this.message, required this.area, required this.scroll, required this.mine, required this.onPick, required this.onMore});

  @override
  Widget build(BuildContext context) => Flow(
        delegate: _ByMessage(message: message, area: area, mine: mine, scroll: scroll),
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, alignment: mine ? Alignment.bottomRight : Alignment.bottomLeft, child: child),
            child: FittedBox(
              fit: BoxFit.scaleDown, // a narrow split window
              child: Material(
                elevation: 6,
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(30),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final e in quickReactions)
                      InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => onPick(e),
                        child: Padding(padding: const EdgeInsets.all(7), child: Text(e, style: const TextStyle(fontSize: 26))),
                      ),
                    IconButton(tooltip: tr('Aur emoji', 'More emoji'), onPressed: onMore, icon: const Icon(Icons.add_rounded)),
                  ]),
                ),
              ),
            ),
          ),
        ],
      );
}

/// Placed while painting, when the list has already settled: never a frame behind.
class _ByMessage extends FlowDelegate {
  final GlobalKey message, area;
  final bool mine;
  _ByMessage({required this.message, required this.area, required this.mine, required ScrollController scroll}) : super(repaint: scroll);

  static const _gap = 3.0, _side = 8.0;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints c) => BoxConstraints(maxWidth: (c.maxWidth - 2 * _side).clamp(0, double.infinity), maxHeight: c.maxHeight);

  @override
  void paintChildren(FlowPaintingContext context) {
    final m = message.currentContext?.findRenderObject(), a = area.currentContext?.findRenderObject();
    if (m is! RenderBox || a is! RenderBox || !m.attached || !m.hasSize) return;
    final top = m.localToGlobal(Offset.zero, ancestor: a).dy;
    final bottom = top + m.size.height;
    if (bottom <= 0 || top >= context.size.height) return; // scrolled away
    final bar = context.getChildSize(0)!;
    var y = top - bar.height - _gap;
    if (y < _gap) y = bottom + _gap;
    if (y + bar.height > context.size.height) y = _gap; // a message taller than the screen
    context.paintChild(0, transform: Matrix4.translationValues(mine ? context.size.width - bar.width - _side : _side, y, 0));
  }

  @override
  bool shouldRepaint(_ByMessage old) => true;
}
