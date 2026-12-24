import 'dart:convert';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/agent/tasks.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/db_chats.dart';
import 'package:naaksu/data/group_rules.dart';
import 'package:naaksu/data/rich.dart';
import 'package:naaksu/widgets/companion.dart';
import 'package:naaksu/widgets/mascot.dart';
import 'package:naaksu/widgets/mascot_shade.dart';
import 'package:naaksu/widgets/naaksu_stickers.dart';

void main() {
  test('a repeating task keeps its hour, and never lands in the past', () {
    final at = DateTime(2026, 12, 20, 17, 30);
    final now = DateTime(2026, 12, 24, 18);
    expect(AgentTasks.next(at, 'none', now), null);
    expect(AgentTasks.next(at, 'daily', now), DateTime(2026, 12, 25, 17, 30));
    expect(AgentTasks.next(at, 'weekly', now), DateTime(2026, 12, 27, 17, 30));
  });

  test('one to three emoji alone are shown big', () {
    for (final yes in ['😀', '❤️', '👍🏽', '🇵🇰', '😀 😀😀']) {
      expect(emojiOnly(yes), true, reason: yes);
    }
    for (final no in ['', 'salam', '😀 ok', '123', '😀😀😀😀', '...']) {
      expect(emojiOnly(no), false, reason: no);
    }
  });

  test('stickers of Naaksu carry a plain emoji for older apps', () {
    final s = Sticker.ofNaaksu('love');
    expect((jsonDecode(s.encode()) as Map)['e'], '❤️');
    expect(Sticker.tryParse(s.encode())!.naaksu, 'love');
    expect(Sticker.tryParse('{"e":"🙂","n":"unknown"}')!.naaksu, null);
    expect(Sticker.naaksuId('n:love'), 'love');
    expect(Sticker.naaksuId('n:evil'), null);
  });

  test('a call leaves one line in its chat, and is not an unread message', () async {
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    CallLogData call(String result, int s) => CallLogData(id: 'c1', peerId: 'ali', video: true, outgoing: false, result: result, ts: 1000, seconds: s);
    await db.addCall(call('missed', 0));
    final m = (await db.messageById('call-c1'))!;
    expect(CallNote.tryParse(m.body)!.title(m.fromMe), 'Missed video call');
    expect((await db.chat('ali'))!.unread, 0);
    // The same call told again changes the line, it does not add another.
    await db.addCall(call('answered', 65));
    final all = await db.select(db.messages).get();
    expect(all.length, 1);
    expect((CallNote.tryParse(all.single.body)!.title(false), CallNote.tryParse(all.single.body)!.seconds), ('Video call', 65));
  });

  test('delete for everyone: keeping what others delete is the choice of each phone; in groups the admins may delete', () async {
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.ensureChat('ali');
    expect(await db.mayDeleteForAll('ali', 'me'), true);
    expect(await db.keepsDeleted('ali'), false);
    await db.setKeep('ali', true);
    expect(await db.keepsDeleted('ali'), true);
    expect(await db.mayDeleteForAll('ali', 'me'), true);
    // Groups from before this setting: everyone may.
    expect(GroupPerms.parse('{"edit":"all","send":"admins","add":"all"}').del, 'all');
    expect(GroupPerms.parse(const GroupPerms(del: 'admins').encode()).del, 'admins');
  });

  for (final (name, size) in const [('phone', Size(393, 852)), ('small phone', Size(320, 568)), ('computer', Size(1280, 760))]) {
    testWidgets('Naaksu gets about a $name without trouble', (t) async {
      NaaksuGuide.still = false;
      MascotCompanion.seed = 7;
      addTearDown(() => NaaksuGuide.still = true);
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      MascotHub.topic.value = 'chats';
      var pressed = 0;
      await t.pumpWidget(MaterialApp(
        navigatorObservers: [MascotTopics()],
        builder: (_, child) => MascotCompanion(child: child!),
        home: Scaffold(
          body: Column(children: [
            const SizedBox(height: 90),
            const MascotPerch(id: 'filters', child: SizedBox(height: 40, width: double.infinity)),
            Expanded(child: ListView(children: [for (var i = 0; i < 40; i++) SizedBox(height: 60, child: Text('row $i'))])),
          ]),
          floatingActionButton: MascotPerch(id: 'new_chat', child: FloatingActionButton(onPressed: () => pressed++)),
        ),
      ));
      final him = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is MascotPainter);
      final places = <Offset>{};
      // Two minutes of his life: somewhere on (or peeking into) the screen at every moment.
      for (var i = 0; i < 1200; i++) {
        await t.pump(const Duration(milliseconds: 100));
        if (i % 150 == 20) await t.drag(find.byType(ListView), const Offset(0, -200));
        if (i % 10 == 0) {
          final at = t.getCenter(him);
          expect(at.dy, inInclusiveRange(-20, size.height + 40), reason: 'height at ${i / 10}s');
          expect(at.dx, inInclusiveRange(-60, size.width + 90), reason: 'side at ${i / 10}s');
          places.add(Offset((at.dx / 40).roundToDouble(), (at.dy / 40).roundToDouble()));
        }
      }
      expect(places.length, greaterThan(8), reason: 'he should move about');
      expect(places.map((p) => p.dy).toSet().length, greaterThan(2), reason: 'up and down too');

      // A dialog opens: he steps aside, and comes back after.
      final ctx = t.element(find.byType(ListView));
      showDialog<void>(context: ctx, builder: (_) => const Text('hi', textDirection: TextDirection.ltr));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(him, findsNothing);
      Navigator.of(ctx, rootNavigator: true).pop();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(him, findsOneWidget);

      // Left alone he falls asleep, and then draws no more frames.
      for (var i = 0; i < 1300 && t.binding.hasScheduledFrame; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.binding.hasScheduledFrame, false, reason: 'asleep he must not use the battery');
      final g = await t.createGesture(kind: PointerDeviceKind.touch);
      await g.down(const Offset(150, 300));
      await t.pump();
      expect(t.binding.hasScheduledFrame, true, reason: 'a touch wakes him');
      await g.up();
      await t.pumpWidget(const SizedBox());
    });
  }

  test('moving about makes no new shading pictures', () {
    void draw(double t) {
      final r = ui.PictureRecorder();
      MascotPainter(MascotPose(walking: t % 2 < 1, walk: t, yaw: t, sword: (t / 9) % 1, slash: (t / 7) % 1, air: (t / 5) % 1, sway: (t / 3) % 1, wavePhase: t))
          .paint(Canvas(r), const Size(100, 120));
      r.endRecording().dispose();
    }

    for (var i = 0; i < 40; i++) {
      draw(i * 0.37);
    }
    final made = MascotShade.count;
    expect(made, lessThan(20));
    for (var i = 0; i < 2000; i++) {
      draw(i * 0.113);
    }
    expect(MascotShade.count, made);
  });

  testWidgets('with animations turned off he stands still, and still answers a tap', (t) async {
    NaaksuGuide.still = false;
    addTearDown(() => NaaksuGuide.still = true);
    MascotHub.topic.value = 'chats';
    await t.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: MascotCompanion(child: child!)),
      home: const Scaffold(body: SizedBox.expand()),
    ));
    final him = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is MascotPainter);
    await t.pump(const Duration(seconds: 1));
    final at = t.getCenter(him);
    await t.pump(const Duration(seconds: 30));
    expect(t.getCenter(him), at);
    expect(t.binding.hasScheduledFrame, false);
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('chats'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('every sticker draws', (t) async {
    await t.pumpWidget(MaterialApp(home: Wrap(children: [for (final id in Sticker.naaksuPack.keys) ...[NaaksuStickerView(id: id, size: 60), EmojiView('n:$id')]])));
    expect(t.takeException(), null);
  });
}
