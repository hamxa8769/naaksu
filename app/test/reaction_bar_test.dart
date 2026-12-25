import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/widgets/reaction_bar.dart';
import 'package:naaksu/widgets/wide_frame.dart';

void main() {
  testWidgets('reactions sit right by the chosen message, also while scrolling and in a narrow window', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final area = GlobalKey(), scroll = ScrollController();
    final keys = [for (var i = 0; i < 40; i++) GlobalKey()];
    String? got;
    Future<void> show(int i, Size size, {bool mine = true}) async {
      t.view.physicalSize = size;
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Stack(key: area, children: [
            ListView.builder(controller: scroll, reverse: true, itemCount: 40, itemBuilder: (_, n) => SizedBox(key: keys[n], height: 60, child: Text('m$n'))),
            Positioned.fill(child: ReactionBar(key: ValueKey(i), message: keys[i], area: area, scroll: scroll, mine: mine, onPick: (e) => got = e, onMore: () {})),
          ]),
        ),
      ));
      await t.pumpAndSettle();
    }

    Rect bar() => t.getRect(find.descendant(of: find.byType(ReactionBar), matching: find.byType(Material)).first);
    double top(int i) => t.getTopLeft(find.byKey(keys[i])).dy;

    await show(2, const Size(400, 800));
    expect(top(2) - bar().bottom, inInclusiveRange(0, 6));
    expect(400 - bar().right, 8);
    await t.tap(find.text('😂'));
    expect(got, '😂');

    scroll.jumpTo(100);
    await t.pump();
    expect(top(2) - bar().bottom, inInclusiveRange(0, 6), reason: 'it moves with the message');
    scroll.jumpTo(0);

    // No room above the topmost message: right below it.
    await show(12, const Size(400, 800), mine: false);
    expect(bar().top - (top(12) + 60), inInclusiveRange(0, 6));
    expect(bar().left, 8);

    await show(2, const Size(220, 300));
    expect(t.takeException(), null);
    expect(bar().width, lessThanOrEqualTo(204));
    expect(top(2) - bar().bottom, inInclusiveRange(0, 6));
  });

  test('list and chat side by side in half a laptop screen, not on a phone on its side', () {
    expect(twoPane(const Size(683, 728)), true);
    expect(twoPane(const Size(915, 412)), false);
    expect(twoPane(const Size(400, 850)), false);
  });
}
