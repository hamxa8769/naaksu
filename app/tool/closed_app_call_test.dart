// Calls a phone whose app is closed. Runs on the computer, as the caller, and
// drives an Android emulator over adb. See closed_app_call_test.sh.
//
// Only Google's delivery of the push is imitated (the same broadcast, sent
// with adb); everything after it is the real release build.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/api.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/e2e.dart';
import 'package:naaksu/data/sync.dart';

const app = 'com.naaksu.naaksu';
const sdp = 'v=0\r\no=- 4611731400430051336 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\na=group:BUNDLE 0\r\n'
    'a=msid-semantic: WMS s\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\nc=IN IP4 0.0.0.0\r\na=rtcp:9 IN IP4 0.0.0.0\r\n'
    'a=ice-ufrag:abcd\r\na=ice-pwd:abcdefghijklmnopqrstuvwx\r\na=ice-options:trickle\r\n'
    'a=fingerprint:sha-256 12:34:56:78:9A:BC:DE:F0:12:34:56:78:9A:BC:DE:F0:12:34:56:78:9A:BC:DE:F0:12:34:56:78:9A:BC:DE:F0\r\n'
    'a=setup:actpass\r\na=mid:0\r\na=sendrecv\r\na=msid:s t\r\na=rtcp-mux\r\na=rtpmap:111 opus/48000/2\r\n'
    'a=fmtp:111 minptime=10;useinbandfec=1\r\na=ssrc:1234 cname:c\r\n';

Future<String> adb(List<String> args) async {
  final r = await Process.run('adb', args);
  return '${r.stdout}${r.stderr}';
}

Future<String> shell(String cmd) => adb(['shell', cmd]);

Future<void> until(String what, Future<bool> Function() ok, {int seconds = 30}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end)) {
    if (await ok()) return;
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }
  await shot('failed');
  fail('timed out: $what');
}

Future<void> shot(String name) async {
  final r = await Process.run('adb', ['exec-out', 'screencap', '-p'], stdoutEncoding: null);
  await Directory('build/call-shots').create(recursive: true);
  await File('build/call-shots/$name.png').writeAsBytes(r.stdout as List<int>);
}

/// Taps the first thing on screen whose text matches.
Future<bool> tap(RegExp label, {String? shotName}) async {
  await shell('uiautomator dump /sdcard/w.xml');
  final xml = await shell('cat /sdcard/w.xml');
  for (final node in RegExp(r'<node [^>]*>').allMatches(xml)) {
    final n = node[0]!;
    final text = RegExp(r' text="([^"]*)"').firstMatch(n)?[1] ?? '';
    final desc = RegExp(r' content-desc="([^"]*)"').firstMatch(n)?[1] ?? '';
    final b = RegExp(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"').firstMatch(n);
    if (b == null || !(label.hasMatch(text) || label.hasMatch(desc))) continue;
    int at(int i) => int.parse(b[i]!);
    if (shotName != null) await shot(shotName);
    await shell('input tap ${(at(1) + at(3)) ~/ 2} ${(at(2) + at(4)) ~/ 2}');
    return true;
  }
  return false;
}

/// Android removes a closed app from memory; "am kill" does the same.
Future<void> closeApp() async {
  await shell('input keyevent HOME');
  await until('app closed', () async {
    await shell('am kill $app');
    return (await shell('pidof $app')).trim().isEmpty;
  });
}

Future<void> push(String type) => shell(
    'am broadcast -a com.google.android.c2dm.intent.RECEIVE '
    '-n $app/io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingReceiver '
    '--es type $type --es from 123456789012 --es google.message_id m${DateTime.now().microsecondsSinceEpoch} '
    '--es google.delivered_priority high --es google.original_priority high');

Future<String> _notifications() => shell('dumpsys notification --noredact');
Future<bool> ringing() async {
  final n = await _notifications();
  return n.contains('category=call ') && n.contains('Alice');
}

Future<int> missedCalls() async => 'android.subText=String (Missed call)'.allMatches(await _notifications()).length;
Future<bool> callService() async =>
    RegExp(r'isForeground=true').hasMatch(await shell('dumpsys activity services $app/com.hiennv.flutter_callkit_incoming.CallkitNotificationService'));

void main() {
  late SyncEngine alice;
  late String bob;
  final signals = <CallSignal>[];

  setUpAll(() async {
    final api = Api();
    final otp = await api.requestOtp('+923009990002');
    final (token, user, _) = await api.verify('+923009990002', otp.devCode!, name: 'Alice');
    api.token = token;
    final db = AppDb.forTesting(NativeDatabase.memory());
    alice = SyncEngine(db: db, api: api, e2e: E2E(db, api), myId: user.id, token: token)..start();
    alice.callSignals.listen(signals.add);
    await until('phone signed in', () async {
      try {
        bob = (await api.lookup('+923009990001')).id;
        await api.fetchBundle(bob);
        return alice.isOnline;
      } catch (_) {
        return false;
      }
    }, seconds: 90);
    await until('push handler saved', () async {
      final prefs = await shell('cat /data/data/$app/shared_prefs/io.flutter.firebase.messaging.callback.xml');
      return prefs.contains('callback_handle');
    });
    await shot('0-home');
  });

  Future<void> call(String id) => alice.sendCallSignal(bob, {'t': 'offer', 'call': id, 'sdp': sdp, 'video': false}, push: 'voice');
  bool got(String type, String id) => signals.any((s) => s.data['t'] == type && s.data['call'] == id);

  test('phone was off: the call shows as missed', () async {
    await closeApp();
    await call('c0');
    await alice.sendCallSignal(bob, {'t': 'end', 'call': 'c0'}, push: 'end');
    await Future<void>.delayed(const Duration(seconds: 1));
    // Android 14 itself drops an app's first notification if it comes while
    // the system is still settling after the install ("Cannot fix
    // notification"), so this one, and only this one, may be sent again.
    for (var i = 0; i < 3 && await missedCalls() == 0; i++) {
      await push('call');
      for (var j = 0; j < 20 && await missedCalls() == 0; j++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    expect(await missedCalls(), 1);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('closed app: rings with the name, reject reaches the caller', () async {
    await closeApp();
    await call('c1');
    await push('call');
    await until('ringing', ringing);
    await Future<void>.delayed(const Duration(milliseconds: 1500)); // slides in
    await shot('1-ringing');
    await shell('cmd statusbar expand-notifications');
    await until('reject button', () => tap(RegExp(r'^(decline|reject)$', caseSensitive: false), shotName: '1-notification'));
    await until('caller told', () async => got('decline', 'c1'));
    await shell('cmd statusbar collapse');
    expect(await shell('dumpsys activity activities'), isNot(contains('topResumedActivity=ActivityRecord{$app')));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('closed app: answering opens the call, and it survives the background', () async {
    await closeApp();
    await call('c2');
    await push('call');
    await until('ringing', ringing);
    await shell('cmd statusbar expand-notifications');
    await until('answer button', () => tap(RegExp(r'^(answer|uthayein)$', caseSensitive: false)));
    await until('encrypted answer', () async => got('answer', 'c2'), seconds: 45);
    await shot('2-answered');
    await until('call service', callService);
    await shell('input keyevent HOME');
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(await callService(), isTrue, reason: 'call dropped in the background');
    await alice.sendCallSignal(bob, {'t': 'end', 'call': 'c2'});
    await until('call service gone', () async => !await callService());
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('locked phone: full screen, and a given-up call becomes missed', () async {
    await closeApp();
    await shell('input keyevent SLEEP');
    await until('asleep', () async => !(await shell('dumpsys power')).contains('mWakefulness=Awake'));
    final before = await missedCalls();
    await call('c3');
    await push('call');
    await until('full-screen call', () async {
      final a = await shell('dumpsys activity activities');
      return RegExp(r'ResumedActivity.*CallkitIncomingActivity').hasMatch(a) &&
          (await shell('dumpsys power')).contains('mWakefulness=Awake');
    });
    await Future<void>.delayed(const Duration(seconds: 1));
    await shot('3-locked');
    await alice.sendCallSignal(bob, {'t': 'end', 'call': 'c3'}, push: 'end');
    // Without the "call over" push: it may be lost, the phone must notice anyway.
    await until('missed call shown', () async => await missedCalls() > before);
    await until('call screen gone',
        () async => !RegExp(r'ResumedActivity.*CallkitIncomingActivity').hasMatch(await shell('dumpsys activity activities')));
    await shot('4-missed');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
