import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naaksu/calls/call_manager.dart';
import 'package:naaksu/calls/group_call.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/sounds.dart';
import 'package:naaksu/screens/chat.dart';
import 'package:naaksu/theme.dart';

void main() {
  test('a call rings, the caller hears it ringing, and the end is heard', () {
    final log = <String>[];
    final old = Sounds.probe;
    Sounds.probe = log.add;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() {
      Sounds.probe = old;
      debugDefaultTargetPlatformOverride = null;
    });
    final call = ValueNotifier<CallInfo?>(null);
    final group = ValueNotifier<GroupCallState?>(null);
    final stop = Sounds.follow(call, group);

    call.value = const CallInfo(id: '1', peerId: 'bob', video: false, outgoing: false, phase: CallPhase.ringingIn);
    call.value = call.value!.copy(phase: CallPhase.connecting);
    expect(log, ['loop ring', 'loop null']);
    log.clear();
    call.value = null;

    // The caller hears nothing until the other phone really rings.
    call.value = const CallInfo(id: '2', peerId: 'bob', video: false, outgoing: true, phase: CallPhase.ringingOut);
    expect(log, isEmpty);
    call.value = call.value!.copy(ringing: true);
    call.value = call.value!.copy(phase: CallPhase.ended);
    expect(log, ['loop ringback', 'loop null', 'ended']);
    log.clear();

    group.value = const GroupCallState(id: 'g', groupId: 'g1', invitedBy: 'bob', video: false, phase: GroupCallPhase.invited, members: ['bob', 'me']);
    stop();
    expect(log, ['loop ring', 'loop null']);

    // Android rings through its own call notification: not twice.
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(Sounds.forCall(const CallInfo(id: '3', peerId: 'b', video: false, outgoing: false, phase: CallPhase.ringingIn)), null);
  });

  testWidgets('the whole row of a message works: reply beside it, reactions on it', (t) async {
    t.view.physicalSize = const Size(400, 600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final log = <String>[];
    Message m(String kind, String body) => Message(
        id: 'm', chatId: 'bob', fromMe: false, body: body, kind: kind, ts: 1, serverTs: 1, status: MsgStatus.delivered,
        readByMe: true, readReceiptSent: true, editedAt: 0, starred: false, forwarded: false, expiresAt: 0, preview: '');
    Future<void> show(Message m, {bool canReply = true}) => t.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => log.add('list'),
              child: ListView(children: [messageRow(m, onReply: canReply ? () => log.add('reply') : null, onHold: () => log.add('hold'))]),
            ),
          ),
        ));
    Future<void> twice(Offset at) async {
      await t.tapAt(at);
      await t.pump(const Duration(milliseconds: 80));
      await t.tapAt(at);
      await t.pumpAndSettle();
    }

    await show(m('text', 'salam'));
    final bubble = t.getCenter(find.textContaining('salam', findRichText: true));
    final beside = Offset(370, bubble.dy);

    await t.dragFrom(beside - const Offset(150, 0), const Offset(120, 0));
    await t.pumpAndSettle();
    expect(log, ['reply'], reason: 'a swipe on the empty part of the row');
    log.clear();
    await twice(beside);
    expect(log, ['reply']);
    log.clear();
    await t.longPressAt(beside);
    await t.tapAt(beside, buttons: kSecondaryButton);
    await t.pumpAndSettle();
    expect(log, ['hold', 'hold']);
    log.clear();
    await twice(bubble);
    expect(log, ['hold'], reason: 'a double tap on the message opens the reactions');
    log.clear();

    // While choosing messages: a tap beside one still reaches the list.
    await show(m('text', 'salam'), canReply: false);
    await t.tapAt(beside);
    await t.pumpAndSettle();
    expect(log, ['list']);
  });
}
