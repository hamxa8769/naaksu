import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/sync.dart';
import 'call_push.dart';
import 'ringer.dart';
import '../l10n.dart';

enum CallPhase { ringingOut, ringingIn, connecting, active, ended }

class CallInfo {
  final String id;
  final String peerId;
  final bool video;
  final bool outgoing;
  final CallPhase phase;
  final DateTime? connectedAt;
  final bool muted;
  final bool cameraOff;
  final String? note; // shown under the name: "No mic found", "Busy" ...

  const CallInfo({
    required this.id,
    required this.peerId,
    required this.video,
    required this.outgoing,
    required this.phase,
    this.connectedAt,
    this.muted = false,
    this.cameraOff = false,
    this.note,
  });

  CallInfo copy({CallPhase? phase, DateTime? connectedAt, bool? muted, bool? cameraOff, String? note}) => CallInfo(
        id: id,
        peerId: peerId,
        video: video,
        outgoing: outgoing,
        phase: phase ?? this.phase,
        connectedAt: connectedAt ?? this.connectedAt,
        muted: muted ?? this.muted,
        cameraOff: cameraOff ?? this.cameraOff,
        note: note ?? this.note,
      );
}

/// One-to-one voice and video calls with WebRTC.
///
/// Media flows directly between the two phones (or through a TURN relay)
/// and is encrypted by WebRTC itself (DTLS-SRTP). The set-up messages (offer,
/// answer, network candidates) travel through Naaksu end-to-end encrypted,
/// so the server cannot swap in its own keys and listen in.
class CallManager {
  final SyncEngine sync;
  final AppDb db;
  final Ringer ringer;
  CallManager(this.sync, this.db, {Ringer? ringer}) : ringer = ringer ?? Ringer.instance {
    _sub = sync.callSignals.listen((s) {
      // One after another: candidates must not overtake their offer.
      _signals = _signals.then((_) => _onSignal(s)).catchError((Object e) => debugPrint('call: signal: $e'));
    });
    _actions = this.ringer.actions.listen(_onRingAction);
  }

  /// STUN finds our public address. A TURN relay (needed behind some
  /// strict networks) can be passed at build time.
  static const _turnUrl = String.fromEnvironment('TURN_URL');
  static const _turnUser = String.fromEnvironment('TURN_USER');
  static const _turnPass = String.fromEnvironment('TURN_PASS');
  static Map<String, dynamic> get _rtcConfig => {
        'iceServers': [
          {'urls': 'stun:stun.l.google.com:19302'},
          if (_turnUrl.isNotEmpty) {'urls': _turnUrl, 'username': _turnUser, 'credential': _turnPass},
        ],
        'sdpSemantics': 'unified-plan',
      };

  static const ringTimeout = Duration(seconds: 45);

  final call = ValueNotifier<CallInfo?>(null);
  final localRenderer = RTCVideoRenderer();
  final remoteRenderer = RTCVideoRenderer();
  bool _renderersReady = false;

  late final StreamSubscription<CallSignal> _sub;
  late final StreamSubscription<(RingAction, RingCall)> _actions;
  Future<void> _signals = Future.value();
  String? _answering; // accepted on the notification, set-up still on its way
  RTCPeerConnection? _pc;
  MediaStream? _local;
  Map<String, dynamic>? _pendingOffer;
  final _pendingIce = <Map<String, dynamic>>[];
  bool _remoteSet = false;
  Timer? _ringTimer;

  bool get busy => call.value != null && call.value!.phase != CallPhase.ended;

  Future<void> _initRenderers() async {
    if (_renderersReady) return;
    await localRenderer.initialize();
    await remoteRenderer.initialize();
    _renderersReady = true;
  }

  // ---------------- the phone's own call screen ----------------

  Future<RingCall> _ringCall(CallInfo c) async =>
      RingCall(id: c.id, peerId: c.peerId, name: (await db.contact(c.peerId))?.name ?? '', video: c.video);

  /// If the user accepted a call from the notification and that started the
  /// app, show it at once and answer as soon as its set-up arrives.
  Future<void> resumeAccepted() async {
    final c = await ringer.accepted();
    if (c != null) _acceptFromOutside(c);
  }

  void _acceptFromOutside(RingCall c) {
    final now = call.value;
    if (now?.id == c.id) {
      accept(); // does nothing unless it is still ringing
      return;
    }
    if (busy) return;
    ringer.overLockScreen(true);
    _answering = c.id;
    call.value = CallInfo(id: c.id, peerId: c.peerId, video: c.video, outgoing: false, phase: CallPhase.connecting);
    sync.kick();
    _ringTimer?.cancel();
    _ringTimer = Timer(const Duration(seconds: 20), () {
      if (_answering == c.id && call.value?.id == c.id) _finish('missed', note: tr('Call jor nahi saki', 'Could not connect the call'));
    });
  }

  Future<void> _onRingAction((RingAction, RingCall) e) async {
    final (action, c) = e;
    final mine = call.value?.id == c.id;
    switch (action) {
      case RingAction.accept:
        _acceptFromOutside(c);
      case RingAction.decline:
        if (mine) {
          decline();
        } else {
          // Its set-up has not reached us yet (no connection): tell the server.
          await CallPush.rememberDeclined(c.id);
          await sync.api.declineCall(c.id).catchError((Object e) => debugPrint('call: decline: $e'));
        }
      case RingAction.hangUp:
        if (mine) hangUp();
    }
  }

  // ---------------- outgoing ----------------

  Future<void> start(String peerId, {required bool video}) async {
    if (busy) return;
    final id = const Uuid().v4();
    call.value = CallInfo(id: id, peerId: peerId, video: video, outgoing: true, phase: CallPhase.ringingOut);
    try {
      await _initRenderers();
      await _setUp(video);
      if (call.value?.id != id || !busy) return await _release(); // hung up meanwhile
      ringer.overLockScreen(true);
      unawaited(_ringCall(call.value!).then(ringer.ongoing));
      final offer = await _pc!.createOffer({'offerToReceiveAudio': true, 'offerToReceiveVideo': video});
      await _pc!.setLocalDescription(offer);
      final ok = await sync.sendCallSignal(peerId, {'t': 'offer', 'call': id, 'sdp': offer.sdp, 'video': video},
          push: video ? 'video' : 'voice');
      if (!ok) {
        await _finish('failed', note: tr('Aap offline hain', 'You are offline'));
        return;
      }
      _ringTimer = Timer(ringTimeout, () {
        if (call.value?.phase == CallPhase.ringingOut) {
          _send('end');
          _finish('missed', note: tr('Jawab nahi mila', 'No answer'));
        }
      });
    } catch (e) {
      debugPrint('call: start failed: $e');
      _finish('failed', note: tr('Call shuru nahi ho saki', 'Could not start the call'));
    }
  }

  // ---------------- incoming ----------------

  Future<void> accept() async {
    final c = call.value;
    final offer = _pendingOffer;
    if (c == null || c.phase != CallPhase.ringingIn || offer == null) return;
    _ringTimer?.cancel();
    call.value = c.copy(phase: CallPhase.connecting);
    ringer.overLockScreen(true);
    try {
      await _initRenderers();
      await _setUp(c.video);
      if (call.value?.id != c.id || !busy) return await _release(); // the caller hung up meanwhile
      // Only now: Android lets a background call use the microphone only if
      // the permission was already given when this starts.
      unawaited(_ringCall(c).then(ringer.ongoing));
      await _pc!.setRemoteDescription(RTCSessionDescription(offer['sdp'] as String, 'offer'));
      _remoteSet = true;
      await _flushIce();
      final answer = await _pc!.createAnswer({});
      await _pc!.setLocalDescription(answer);
      _send('answer', {'sdp': answer.sdp});
    } catch (e) {
      debugPrint('call: accept failed: $e');
      _send('end');
      _finish('failed', note: tr('Call jor nahi saki', 'Could not connect the call'));
    }
  }

  void decline() {
    if (call.value?.phase != CallPhase.ringingIn) return;
    _send('decline');
    _finish('declined');
  }

  Future<void> hangUp() async {
    final c = call.value;
    if (c == null || c.phase == CallPhase.ended) return;
    _send('end');
    await _finish(c.phase == CallPhase.active ? 'answered' : (c.outgoing ? 'missed' : 'declined'));
  }

  // ---------------- controls ----------------

  void toggleMute() {
    final c = call.value;
    if (c == null) return;
    for (final t in _local?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = c.muted;
    }
    call.value = c.copy(muted: !c.muted);
  }

  void toggleCamera() {
    final c = call.value;
    if (c == null || !c.video) return;
    for (final t in _local?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = c.cameraOff;
    }
    call.value = c.copy(cameraOff: !c.cameraOff);
  }

  Future<void> switchCamera() async {
    final tracks = _local?.getVideoTracks() ?? [];
    if (tracks.isNotEmpty) await Helper.switchCamera(tracks.first);
  }

  // ---------------- plumbing ----------------

  Future<void> _setUp(bool video) async {
    final pc = await createPeerConnection(_rtcConfig);
    _pc = pc;
    _remoteSet = false;
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      _send('ice', {
        'c': {'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex},
      });
    };
    pc.onTrack = (e) {
      if (e.streams.isNotEmpty) remoteRenderer.srcObject = e.streams.first;
    };
    pc.onConnectionState = (s) {
      final c = call.value;
      if (c == null) return;
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected && c.phase != CallPhase.active) {
        _ringTimer?.cancel();
        call.value = c.copy(phase: CallPhase.active, connectedAt: DateTime.now());
        ringer.connected(c.id);
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _finish(c.connectedAt != null ? 'answered' : 'failed', note: tr('Connection toot gaya', 'Connection lost'));
      }
    };

    try {
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': video ? {'facingMode': 'user', 'width': 640, 'height': 480} : false,
      });
      localRenderer.srcObject = _local;
      for (final t in _local!.getTracks()) {
        await pc.addTrack(t, _local!);
      }
    } catch (e) {
      // No microphone/camera (or permission denied): still connect and
      // receive, so the call is not lost; say so on screen.
      debugPrint('call: no local media: $e');
      final c = call.value;
      if (c != null) call.value = c.copy(note: video ? tr('Camera/mic nahi mila', 'No camera or microphone') : tr('Mic nahi mila', 'No microphone'));
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      if (video) {
        await pc.addTransceiver(
          kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
          init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
        );
      }
    }
  }

  void _send(String type, [Map<String, dynamic> extra = const {}]) {
    final c = call.value;
    if (c == null) return;
    sync.sendCallSignal(c.peerId, {'t': type, 'call': c.id, ...extra}, push: switch (type) {
      'end' when c.outgoing && c.connectedAt == null => 'end', // stop their phone ringing
      'end' when !c.outgoing => 'done',
      'answer' || 'decline' => 'done',
      _ => 'none',
    });

  }

  Future<void> _flushIce() async {
    for (final c in List.of(_pendingIce)) {
      await _addIce(c);
    }
    _pendingIce.clear();
  }

  Future<void> _addIce(Map<String, dynamic> c) => _pc!.addCandidate(
        RTCIceCandidate(c['candidate'] as String?, c['sdpMid'] as String?, c['sdpMLineIndex'] as int?),
      );

  Future<void> _onSignal(CallSignal s) async {
    final d = s.data;
    final type = d['t'] as String?;
    final callId = d['call'] as String?;
    final c = call.value;

    if (type == 'offer') {
      // An offer that waited on the server while we were offline is stale.
      final age = sync.serverNow() - s.serverTs;
      if (age > ringTimeout.inMilliseconds) {
        if (_answering == callId) return _finish('missed', note: tr('Call khatam ho chuki', 'The call has already ended'));
        await _log(callId!, s.from, d['video'] == true, outgoing: false, result: 'missed');
        return;
      }
      if (_answering != null && _answering == callId && c?.peerId == s.from) {
        // Already accepted on the notification.
        _answering = null;
        _pendingOffer = d;
        _pendingIce.clear();
        call.value = c!.copy(phase: CallPhase.ringingIn);
        unawaited(accept());
        return;
      }
      if (await CallPush.wasDeclined(callId!)) {
        await _log(callId, s.from, d['video'] == true, outgoing: false, result: 'declined');
        return;
      }
      if (busy) {
        sync.sendCallSignal(s.from, {'t': 'busy', 'call': callId});
        await _log(callId, s.from, d['video'] == true, outgoing: false, result: 'missed');
        return;
      }
      _pendingOffer = d;
      _pendingIce.clear();
      call.value = CallInfo(
        id: callId,
        peerId: s.from,
        video: d['video'] == true,
        outgoing: false,
        phase: CallPhase.ringingIn,
      );
      _ringTimer = Timer(ringTimeout, () {
        if (call.value?.phase == CallPhase.ringingIn) _finish('missed');
      });
      unawaited(ringer.ring(await _ringCall(call.value!)));
      return;
    }

    // Everything else must belong to the current call, from the right person.
    if (c == null || c.id != callId || c.peerId != s.from) return;
    switch (type) {
      case 'answer':
        await _pc?.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'answer'));
        _remoteSet = true;
        await _flushIce();
        if (call.value?.phase == CallPhase.ringingOut) call.value = call.value!.copy(phase: CallPhase.connecting);
      case 'ice':
        final cand = (d['c'] as Map).cast<String, dynamic>();
        if (_pc != null && _remoteSet) {
          await _addIce(cand);
        } else {
          _pendingIce.add(cand);
        }
      case 'decline':
        _finish('declined', note: tr('Call reject kar di', 'Call declined'));
      case 'busy':
        _finish('missed', note: tr('Doosri call par hain', 'On another call'));
      case 'end':
        _finish(c.phase == CallPhase.active ? 'answered' : 'missed');
    }
  }

  /// Lets go of microphone, camera and connection.
  Future<void> _release() async {
    try {
      for (final t in _local?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _local?.dispose();
      await _pc?.close();
    } catch (_) {}
    _local = null;
    _pc = null;
    if (_renderersReady) {
      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
    }
  }

  Future<void> _finish(String result, {String? note}) async {
    final c = call.value;
    _ringTimer?.cancel();
    _pendingOffer = null;
    _answering = null;
    _pendingIce.clear();
    ringer.overLockScreen(false);
    if (c != null) unawaited(ringer.stop(c.id));
    await _release();
    if (c == null) return;
    call.value = c.copy(phase: CallPhase.ended, note: note);
    final seconds = c.connectedAt == null ? 0 : DateTime.now().difference(c.connectedAt!).inSeconds;
    await _log(c.id, c.peerId, c.video, outgoing: c.outgoing, result: result, seconds: seconds);
    // Leave "Call ended" on screen briefly, then clear.
    Timer(const Duration(milliseconds: 1500), () {
      if (call.value?.id == c.id && call.value?.phase == CallPhase.ended) call.value = null;
    });
  }

  Future<void> _log(String id, String peerId, bool video,
          {required bool outgoing, required String result, int seconds = 0}) =>
      db.saveCall(CallLogData(
        id: id,
        peerId: peerId,
        video: video,
        outgoing: outgoing,
        ts: DateTime.now().millisecondsSinceEpoch,
        seconds: seconds,
        result: result,
      ));

  Future<void> dispose() async {
    await _sub.cancel();
    await _actions.cancel();
    await hangUp();
    if (_renderersReady) {
      await localRenderer.dispose();
      await remoteRenderer.dispose();
    }
  }
}
