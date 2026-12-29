import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/l10n.dart';
import 'package:naaksu/screens/onboarding.dart';
import 'package:naaksu/theme.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    L10n.lang.value = Lang.ur;
  });

  test('the first guess: Roman Urdu in Pakistan or on an Urdu phone, else English', () {
    expect(L10n.guess(const Locale('en', 'PK')), Lang.ur);
    expect(L10n.guess(const Locale('ur')), Lang.ur);
    expect(L10n.guess(const Locale('en', 'US')), Lang.en);
  });

  test('stored notices and server messages follow the language, people\'s words do not', () {
    const joined = 'Ali ne aap ko group "Dost" mein shamil kiya';
    expect(L10n.known(joined), joined);
    expect(L10n.known('wrong or expired code'), 'Code ghalat hai ya purana ho gaya');
    L10n.lang.value = Lang.en;
    expect(L10n.known(joined), 'Ali added you to the group "Dost"');
    expect(L10n.known('wrong or expired code'), 'Wrong or expired code');
    expect(L10n.known('ye email Naaksu par nahi hai'), 'This email is not on Naaksu');
    expect(L10n.known('ye username kisi aur ka hai'), 'Someone else has this username');
    expect(L10n.known('Ali ne advanced chat privacy on ki'), 'Ali turned on advanced chat privacy');
    expect(L10n.known('🚫 Ye message delete kar diya gaya'), '🚫 This message was deleted');
    expect(L10n.known('kal milte hain'), 'kal milte hain');
    expect(L10n.known('Aap ne disappearing messages 7 din ke liye on kiye'), 'You turned on disappearing messages for 7 days');
    expect(L10n.known('Ali ne disappearing messages band kar diye'), 'Ali turned off disappearing messages');
    expect(L10n.known('Sara ne Aap, Ali ko add kiya'), 'Sara added you, Ali');
    expect(L10n.known('Sara ne aap ko group se nikal diya'), 'Sara removed you from the group');
    expect(L10n.known('Aap ne Ali ko admin banaya'), 'You made Ali a group admin');
    expect(L10n.known('Ab sirf admins message bhej sakte hain'), 'Only admins can send messages now');
    expect(L10n.known('Sara ne group video call shuru ki'), 'Sara started a group video call');
    expect(L10n.known('Ali ne aap ko group "Dost" mein add karna chaha. Aap ki privacy setting ki wajah se aap shamil nahi hue.'), 'Ali tried to add you to the group "Dost". You were not added because of your privacy setting.');
  });

  test('every text shows the same values in both languages', () {
    final literal = RegExp(r"'(?:[^'\\\n]|\\.)*'" r'|"(?:[^"\\\n]|\\.)*"');
    Set<String> values(String s) => {for (final m in RegExp(r'\$\{[^}]*\}|\$\w+').allMatches(s)) m[0]!};
    var seen = 0;
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      for (final m in RegExp('\\btr\\(\\s*((?:(?:${literal.pattern})\\s*)+),\\s*((?:(?:${literal.pattern})\\s*)+),?\\s*\\)').allMatches(src)) {
        seen++;
        expect(values(m[2]!), values(m[1]!), reason: '${f.path}: ${m[0]}');
      }
    }
    expect(seen, greaterThan(250));
  });

  for (final (name, size) in [
    ('small phone', const Size(320, 568)),
    ('phone', const Size(393, 852)),
    ('phone on its side', const Size(800, 360)),
    ('computer', const Size(1280, 720)),
  ]) {
    testWidgets('signup fits a $name and changes language in place', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: OnboardingScreen(onSignedIn: (_) {})));
      await t.pumpAndSettle();
      expect(find.text('Khush aamdeed'), findsOneWidget);

      await t.tap(find.text('English'));
      await t.pumpAndSettle();
      expect(find.text('Welcome'), findsOneWidget);
      expect(find.text('Khush aamdeed'), findsNothing);

      await t.ensureVisible(find.text('Get started'));
      await t.tap(find.text('Get started'));
      await t.pumpAndSettle();
      expect(find.text('Send code'), findsOneWidget);
      await t.ensureVisible(find.text('Send code'));
      await t.tap(find.text('Send code'));
      await t.pumpAndSettle();
      expect(find.text('Enter the full number with the country code'), findsOneWidget);

      // Half-typed input survives the change of language.
      await t.enterText(find.byType(TextField).first, '+92 300 12');
      await t.ensureVisible(find.text('Roman Urdu'));
      await t.tap(find.text('Roman Urdu'));
      await t.pumpAndSettle();
      expect(find.text('+92 300 12'), findsOneWidget);
      expect(find.text('Code bhejein'), findsOneWidget);
      expect(await const FlutterSecureStorage().read(key: 'naaksu.prefs.lang'), 'ur');

      await t.ensureVisible(find.byIcon(Icons.arrow_back_rounded));
      await t.tap(find.byIcon(Icons.arrow_back_rounded));
      await t.pumpAndSettle();
      expect(find.text('Khush aamdeed'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
