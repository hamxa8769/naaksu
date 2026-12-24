import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/screens/call_screen.dart';

/// After a call closes, pages and menus of the app must still open. The call
/// has a navigator of its own ([OverlayHost]) next to the app's.
void main() {
  testWidgets('pages and menus open during and after a call', (tester) async {
    final inCall = ValueNotifier(false);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      home: const Scaffold(body: Text('home')),
      builder: (context, child) => ValueListenableBuilder(
        valueListenable: inCall,
        builder: (context, on, _) => Stack(children: [
          child!,
          if (on) const Positioned.fill(child: OverlayHost(child: Text('call'))),
        ]),
      ),
    ));
    for (var i = 0; i < 2; i++) {
      inCall.value = true;
      await tester.pumpAndSettle();
      expect(find.text('call'), findsOneWidget);
      inCall.value = false;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('page'))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('page'), findsOneWidget);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    }
  });
}
