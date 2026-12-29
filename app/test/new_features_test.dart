import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/data/api.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/db_chats.dart';
import 'package:naaksu/data/media.dart';
import 'package:naaksu/data/prefs.dart';
import 'package:naaksu/data/rich.dart';
import 'package:naaksu/data/scam.dart';
import 'package:naaksu/widgets/confetti.dart';
import 'package:naaksu/widgets/rich_widgets.dart';
import 'package:naaksu/widgets/text_format.dart';

String plain(String t) => TextSpan(children: formatted(t, (s) => [TextSpan(text: s)])).toPlainText();
TextSpan first(String t) => formatted(t, (s) => [TextSpan(text: s)]).whereType<TextSpan>().first;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('text styles: marks go, words stay, and ordinary text is left alone', () {
    expect(plain('*salam* _dost_ ~purana~ `x*y`'), 'salam dost purana x*y');
    expect(first('*salam*').style!.fontWeight, FontWeight.w700);
    expect(first('_dost_').style!.fontStyle, FontStyle.italic);
    expect(first('~purana~').style!.decoration, TextDecoration.lineThrough);
    for (final same in ['2*3*4', 'my_file_name', '* akela', 'https://a.pk/x_y_z', '**', 'a * b * c']) {
      if (same == '* akela') continue; // a list
      expect(plain(same), same);
    }
    expect(plain('*bold _dono_*'), 'bold dono');
    expect(plain('- doodh\n- anday\n> kaha tha'), '•  doodh\n•  anday\n▎ kaha tha');
  });

  test('scam signs: two together or a code, not ordinary talk', () {
    bool scam(String t) => looksLikeScam(scamSigns([t]));
    expect(scam('Mubarak! Aap ne lucky draw jeeta. Registration fee easypaisa karein'), true);
    expect(scam('Please send me the code you got'), true);
    expect(scam('Urgent: your account will be blocked, open http://bit.ly/abc'), true);
    expect(scam('Salam, main Ali hoon. Kal college aaoge?'), false);
    expect(scam('Mera bank account number bhej doon?'), false);
    expect(scam('Itna urgent nahi hai, araam se karo'), false);
  });

  test('events, polls and text stickers survive the trip; old ones still read', () {
    final e = ChatEvent.tryParse(const ChatEvent('Shaadi', 1800000000000, place: 'Lahore').encode())!;
    expect((e.name, e.at, e.place, e.details), ('Shaadi', 1800000000000, 'Lahore', ''));
    expect(ChatEvent.tryParse('{"n":""}'), null);
    final p = Poll.tryParse(const Poll('Kab?', ['Aaj', 'Kal'], endsAt: 100, secret: true).encode())!;
    expect((p.over(99), p.over(100), p.secret), (false, true, true));
    final old = Poll.tryParse('{"q":"Kab?","options":["Aaj","Kal"],"multi":false}')!;
    expect((old.over(), old.secret), (false, false));
    expect(answersOf('event', e.encode()), 4);
    expect(answersOf('poll', p.encode()), 2);
    expect(answersOf('text', 'x'), null);
    final s = Sticker.tryParse(const Sticker.ofText('Wah bhai', 2).encode())!;
    expect((s.text, s.color), ('Wah bhai', 2));
  });

  test('a view-once message says only what it is, and nothing is left after', () async {
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    const ref = MediaRef(mime: 'image/jpeg', size: 5, blob: 'b1', key: 'k', caption: 'raaz');
    final m = await db.addOutgoing(id: 'm', chatId: 'ali', kind: 'once', body: ref.encode());
    expect(AppDb.previewOf(m), '① Photo');
    final seen = MediaRef.tryParse(ref.seen.encode())!;
    expect((ref.gone, seen.gone, seen.mime, seen.caption, seen.key), (false, true, 'image/jpeg', '', null));
  });

  test('knownIds: only people I wrote to', () async {
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.addOutgoing(id: 'a', chatId: 'ali', kind: 'text', body: 'salam');
    await db.addOutgoing(id: 'g', chatId: 'g_1', kind: 'text', body: 'salam');
    await db.ensureChat('stranger');
    expect(await db.knownIds(), ['ali']);
  });

  test('tags and guarded chats are kept', () async {
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.setTag('g_1', 'ali', 'Coach');
    await db.setTag('g_1', 'ali', 'Captain');
    expect(await db.watchTags('g_1').first, {'ali': 'Captain'});
    await db.setTag('g_1', 'ali', '');
    expect(await db.tagOf('g_1', 'ali'), '');
    await db.ensureChat('ali');
    await db.setGuarded('ali', true);
    expect(await db.isGuarded('ali'), true);
  });

  test('usernames: told apart from numbers and emails, and shown when nothing else is', () {
    expect(const Handle('@ali.khan').isUsername, true);
    expect(const Handle('ali_khan').isUsername, true);
    expect(const Handle('ali@x.pk').isUsername, false);
    expect(const Handle('+92 300 1234567').isUsername, false);
    expect(RemoteUser.fromJson({'id': '1', 'username': 'ali'}).handle, '@ali');
    expect(RemoteUser.fromJson({'id': '1', 'username': 'ali', 'phone': '+92300'}).handle, '+92300');
  });

  test('chat lists are kept on this device', () async {
    await Prefs.setChatLists({'Family': ['ali', 'g_1']});
    Prefs.chatLists.value = {};
    await Prefs.load();
    expect(Prefs.chatLists.value, {'Family': ['ali', 'g_1']});
  });

  testWidgets('confetti ends by itself and leaves nothing behind', (t) async {
    late BuildContext c;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      c = context;
      return const Column(children: [Text('chat'), TextSticker(text: 'Wah', color: 1)]);
    })));
    throwConfetti(c);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), null);
    final during = find.byType(CustomPaint).evaluate().length;
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(find.byType(CustomPaint).evaluate().length, lessThan(during));
  });
}

