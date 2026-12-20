import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/config.dart';
import 'package:naaksu/l10n.dart';
import 'package:naaksu/screens/onboarding.dart';
import 'package:naaksu/widgets/brand.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    L10n.lang.value = Lang.en;
  });

  test('addresses people type', () {
    const good = {
      'localhost:8080': 'http://localhost:8080',
      ' 192.168.1.12 ': 'http://192.168.1.12:8080',
      '192.168.1.12:9000': 'http://192.168.1.12:9000',
      'http://10.0.2.2:8080/': 'http://10.0.2.2:8080',
      'naaksu.duckdns.org': 'https://naaksu.duckdns.org',
      'https://chat.example.com:8443/x': 'https://chat.example.com:8443',
    };
    good.forEach((typed, want) => expect(Config.parseServer(typed), want, reason: typed));
    // Never an unencrypted login over the internet.
    for (final bad in ['', 'http://example.com', 'http://8.8.8.8:8080', 'http://172.32.0.1', 'ftp://localhost', 'a b', 'http://me@localhost']) {
      expect(Config.parseServer(bad), isNull, reason: bad);
    }
  });

  test('the choice is remembered, and can be undone', () async {
    await Config.setServer('http://192.168.1.12:8080');
    await Config.load();
    expect(Config.api('/healthz').toString(), 'http://192.168.1.12:8080/healthz');
    expect(Config.ws('t').toString(), 'ws://192.168.1.12:8080/v1/ws?token=t');
    await Config.setServer(null);
    await Config.load();
    expect(Config.isBuiltInServer, isTrue);
  });

  testWidgets('a long press on the logo asks for the server', (t) async {
    await t.pumpWidget(MaterialApp(home: OnboardingScreen(onSignedIn: (_) {})));
    await t.pumpAndSettle();
    await t.longPress(find.byType(LinkingLogo));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'http://example.com');
    await t.tap(find.text('Connect'));
    await t.pumpAndSettle();
    expect(find.textContaining('does not look right'), findsOneWidget);
    // Tests have no network, so a fair address is "not found" and not saved.
    await t.enterText(find.byType(TextField), 'localhost:8080');
    await t.tap(find.text('Connect'));
    await t.pumpAndSettle();
    expect(find.textContaining('localhost does not work on a phone'), findsOneWidget);
    await t.enterText(find.byType(TextField), '192.168.1.12:8080');
    await t.tap(find.text('Connect'));
    await t.pumpAndSettle();
    expect(find.textContaining('No Naaksu server found'), findsOneWidget);
    expect(Config.isBuiltInServer, isTrue);
    await t.pumpWidget(const SizedBox());
  });
}
