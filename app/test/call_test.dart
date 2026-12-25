import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/calls/call_manager.dart';
import 'package:naaksu/calls/call_push.dart';
import 'package:naaksu/calls/ringer.dart';
import 'package:naaksu/data/api.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/db_social.dart';
import 'package:naaksu/data/sync.dart';

class FakeApi extends Fake implements Api {
  ({RingCall call, bool ended})? now;
  @override
  String? token;
  @override
  Future<({RingCall call, bool ended})?> ringing() async => now;
  final declined = <String>[];
  @override
  Future<void> declineCall(String id) async => declined.add(id);
}

class FakeSync extends Fake implements SyncEngine {
  final signals = StreamController<CallSignal>.broadcast();
  final sent = <(String, String)>[]; // type, push hint
  int skew = 0, kicks = 0;
  @override
  final FakeApi api = FakeApi();
  @override
  Stream<CallSignal> get callSignals => signals.stream;
  @override
  int serverNow() => DateTime.now().millisecondsSinceEpoch + skew;
  @override
  void kick() => kicks++;
  @override
  Future<bool> sendCallSignal(String to, Map<String, dynamic> data, {String push = 'none'}) async {
    sent.add((data['t'] as String, push));
    return true;
  }

  void offer(String id, {int ageMs = 0}) =>
      signals.add(CallSignal('bob', {'t': 'offer', 'call': id, 'sdp': 'v=0', 'video': false}, serverNow() - ageMs));
}

class FakeRinger extends Ringer {
  final pressed = StreamController<(RingAction, RingCall)>.broadcast();
  final log = <String>[];
  RingCall? startedBy;
  @override
  Stream<(RingAction, RingCall)> get actions => pressed.stream;
  @override
  Future<RingCall?> accepted() async => startedBy;
  @override
  Future<void> ring(RingCall c) async => log.add('ring ${c.name}');
  @override
  Future<void> stop(String id) async => log.add('stop $id');
  @override
  Future<void> missed(RingCall c) async => log.add('missed ${c.name}');
  @override
  Future<void> overLockScreen(bool on) async => log.add('lock $on');
  @override
  Future<void> nearEar(bool on) async {}
}

const ali = RingCall(id: 'c1', peerId: 'bob', name: 'Bob', video: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDb db;
  late FakeSync sync;
  late FakeRinger ringer;
  late CallManager calls;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    db = AppDb.forTesting(NativeDatabase.memory());
    await db.upsertContact('bob', '+92', 'Bob');
    sync = FakeSync();
    ringer = FakeRinger();
    calls = CallManager(sync, db, ringer: ringer);
  });
  tearDown(() async {
    await calls.dispose();
    await db.close();
  });
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

  test('an offer rings with the contact name; reject stops it and tells both sides', () async {
    sync.offer('c1');
    await settle();
    expect(calls.call.value!.phase, CallPhase.ringingIn);
    expect(ringer.log, ['ring Bob']);
    ringer.pressed.add((RingAction.decline, ali));
    await settle();
    expect(sync.sent, [('ringing', 'none'), ('decline', 'done')]);
    expect(ringer.log, ['ring Bob', 'lock false', 'stop c1']);
    expect(calls.call.value!.phase, CallPhase.ended);
  });

  test('closed app: a push rings, and the phone notices by itself when the caller gives up', () async {
    FlutterSecureStorage.setMockInitialValues({'naaksu.default.token': 't', 'naaksu.default.id': 'me'});
    final api = FakeApi()..now = (call: ali, ended: false);
    Future<void> push(String type) =>
        CallPush.handle({'type': type}, ringer: ringer, server: api, checkEvery: const Duration(milliseconds: 20));
    await push('message');
    expect(ringer.log, isEmpty);
    await push('call');
    await settle();
    expect(ringer.log, ['ring Bob']);
    api.now = (call: ali, ended: true);
    await settle();
    expect(ringer.log, ['ring Bob', 'stop c1', 'missed Bob']);
    // A push that arrives after the call is over shows it as missed, no ring.
    ringer.log.clear();
    await push('call');
    expect(ringer.log, ['stop c1', 'missed Bob']);
    // Answered or declined: nothing to show.
    ringer.log.clear();
    api.now = null;
    await push('call_end');
    expect(ringer.log, isEmpty);
  });

  test('a second call while talking waits for a choice instead of a busy tone', () async {
    calls.debugSetCall(const CallInfo(id: 'c1', peerId: 'bob', video: false, outgoing: true, phase: CallPhase.active));
    sync.signals.add(CallSignal('eve', {'t': 'offer', 'call': 'c2', 'sdp': 'v=0', 'video': true}, sync.serverNow()));
    sync.signals.add(CallSignal('eve', {'t': 'ice', 'call': 'c2', 'c': {'candidate': 'x', 'sdpMid': '0', 'sdpMLineIndex': 0}}, 0));
    await settle();
    final w = calls.call.value!.waiting!;
    expect((w.id, w.peerId, w.video), ('c2', 'eve', true));
    expect(sync.sent, [('ringing', 'none')], reason: 'eve sees ringing, not busy');
    // A third caller gets busy.
    sync.signals.add(CallSignal('zed', {'t': 'offer', 'call': 'c3', 'sdp': 'v=0'}, sync.serverNow()));
    await settle();
    expect(sync.sent.last, ('busy', 'none'));
    calls.declineWaiting();
    await settle();
    expect(calls.call.value!.waiting, isNull);
    expect(sync.sent.last, ('decline', 'done'));
    expect(calls.call.value!.phase, CallPhase.active, reason: 'the first call goes on');
  });

  test('the waiting caller giving up clears the banner', () async {
    calls.debugSetCall(const CallInfo(id: 'c1', peerId: 'bob', video: false, outgoing: true, phase: CallPhase.active));
    sync.signals.add(CallSignal('eve', {'t': 'offer', 'call': 'c2', 'sdp': 'v=0'}, sync.serverNow()));
    sync.signals.add(CallSignal('eve', {'t': 'end', 'call': 'c2'}, 0));
    await settle();
    expect(calls.call.value!.waiting, isNull);
    expect((await db.watchCalls().first).single.result, 'missed');
  });

  test('their camera going on and off shows on screen', () async {
    calls.debugSetCall(const CallInfo(id: 'c1', peerId: 'bob', video: false, outgoing: true, phase: CallPhase.active));
    expect(calls.call.value!.showsVideo, isFalse);
    sync.signals.add(CallSignal('bob', {'t': 'cam', 'call': 'c1', 'on': true}, 0));
    await settle();
    expect(calls.call.value!.remoteVideo, isTrue);
    sync.signals.add(CallSignal('eve', {'t': 'cam', 'call': 'c1', 'on': false}, 0));
    await settle();
    expect(calls.call.value!.remoteVideo, isTrue, reason: 'only bob can say so');
  });

  test('"Calling" until their phone has it, then "Ringing"', () async {
    calls.debugSetCall(const CallInfo(id: 'c1', peerId: 'bob', video: false, outgoing: true, phase: CallPhase.ringingOut));
    expect(calls.call.value!.ringing, isFalse);
    sync.signals.add(CallSignal('bob', {'t': 'ringing', 'call': 'other'}, 0));
    await settle();
    expect(calls.call.value!.ringing, isFalse, reason: 'another call');
    sync.signals.add(CallSignal('bob', {'t': 'ringing', 'call': 'c1'}, 0));
    await settle();
    expect(calls.call.value!.ringing, isTrue);
  });

  test('signal bars from round-trip time and lost packets', () {
    expect(CallManager.qualityOf(0.08, 0), CallQuality.good);
    expect(CallManager.qualityOf(0.4, 0.01), CallQuality.weak);
    expect(CallManager.qualityOf(0.1, 0.05), CallQuality.weak);
    expect(CallManager.qualityOf(0.9, 0), CallQuality.bad);
  });

  test('the caller giving up stops the ring', () async {
    sync.offer('c1');
    sync.signals.add(CallSignal('bob', {'t': 'end', 'call': 'c1'}, 0));
    await settle();
    expect(ringer.log.last, 'stop c1');
    expect((await db.watchCalls().first).single.result, 'missed');
  });

  test('a phone with a wrong clock still rings; an old offer does not', () async {
    sync.skew = const Duration(minutes: 10).inMilliseconds;
    sync.offer('old', ageMs: 60000);
    await settle();
    expect(calls.call.value, isNull);
    sync.offer('c1');
    await settle();
    expect(calls.call.value!.phase, CallPhase.ringingIn);
  });

  test('rejected before the offer arrived: the server is told, and it does not ring again', () async {
    ringer.pressed.add((RingAction.decline, ali));
    await settle();
    expect(sync.api.declined, ['c1']);
    sync.offer('c1');
    await settle();
    expect(calls.call.value, isNull);
    expect(ringer.log, isEmpty);
    expect((await db.watchCalls().first).single.result, 'declined');
  });

  test('opened by accepting: the call shows at once, and a dead call ends', () async {
    ringer.startedBy = ali;
    await calls.resumeAccepted();
    expect(calls.call.value!.phase, CallPhase.connecting);
    expect(ringer.log, ['lock true']);
    expect(sync.kicks, 1);
    // Someone else's offer does not take its place.
    sync.signals.add(CallSignal('eve', {'t': 'offer', 'call': 'c1', 'sdp': 'v=0'}, sync.serverNow()));
    await settle();
    expect(calls.call.value!.peerId, 'bob');
    expect(sync.sent.single.$1, 'busy');
    sync.offer('c1', ageMs: 60000); // too late
    await settle();
    expect(calls.call.value!.phase, CallPhase.ended);
    expect(listEquals(ringer.log, ['lock true', 'lock false', 'stop c1']), isTrue);
  });
}
