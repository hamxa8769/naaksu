import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

import '../data/db.dart';
import '../data/sync.dart';
import '../l10n.dart';
import '../data/db_chats.dart';
import '../data/prefs.dart';
import 'voice_fx.dart';
import 'call_audio.dart';
import 'call_push.dart';
import 'ringer.dart';

enum CallPhase { ringingOut, ringingIn, connecting, active, ended }

/// How well the connection carries the call right now.
enum CallQuality { good, weak, bad }

/// Someone else calling while a call is on.
class WaitingCall {
  final String id;
  final String peerId;
  final bool video;
  const WaitingCall(this.id, this.peerId, this.video);
}

class CallInfo {
  final String id;
  final String peerId;

  /// Started as a video call (decides the ringtone text and the log entry).
  final bool video;
  final bool outgoing;
  final CallPhase phase;
  final DateTime? connectedAt;
  final bool muted;

  /// My camera is sending.
  final bool camOn;

  /// Their camera is sending.
  final bool remoteVideo;
  final bool reconnecting;
  final CallQuality quality;
  final WaitingCall? waiting;
  final String? note; // shown under the name: "No mic found", "Busy" ...

  /// Magic voice on my side ("none" = my own voice).
  final String voiceFx;

  /// Their phone has the call and is ringing (outgoing calls).
  final bool ringing;

  /// I am showing my screen instead of my camera.
  final bool sharing;
  final bool remoteSharing; // they are showing their screen
  final bool frontCam; // my picture is mirrored only from the front camera

  const CallInfo({
    required this.id,
    required this.peerId,
    required this.video,
    required this.outgoing,
    required this.phase,
    this.connectedAt,
    this.muted = false,
    bool? camOn,
    this.frontCam = true,
    bool? remoteVideo,
    this.reconnecting = false,
    this.quality = CallQuality.good,
    this.waiting,
    this.note,
    this.voiceFx = 'none',
    this.ringing = false,
    this.sharing = false,
    this.remoteSharing = false,
  })  : camOn = camOn ?? video,
        remoteVideo = remoteVideo ?? video;

  /// Either side shows video: the screen is a video call.
  bool get showsVideo => camOn || remoteVideo || sharing;

  CallInfo copy({
    CallPhase? phase,
    DateTime? connectedAt,
    bool? muted,
    bool? camOn,
    bool? remoteVideo,
    bool? reconnecting,
    CallQuality? quality,
    Object? waiting = _keep,
    Object? note = _keep,
    String? voiceFx,
    bool? ringing,
    bool? sharing,
    bool? remoteSharing,
    bool? frontCam,
  }) =>
      CallInfo(
        id: id,
        peerId: peerId,
        video: video,
        outgoing: outgoing,
        phase: phase ?? this.phase,
        connectedAt: connectedAt ?? this.connectedAt,
        muted: muted ?? this.muted,
        camOn: camOn ?? this.camOn,
        remoteVideo: remoteVideo ?? this.remoteVideo,
        reconnecting: reconnecting ?? this.reconnecting,
        quality: quality ?? this.quality,
        waiting: identical(waiting, _keep) ? this.waiting : waiting as WaitingCall?,
        note: identical(note, _keep) ? this.note : note as String?,
        voiceFx: voiceFx ?? this.voiceFx,
        ringing: ringing ?? this.ringing,
        sharing: sharing ?? this.sharing,
        remoteSharing: remoteSharing ?? this.remoteSharing,
        frontCam: frontCam ?? this.frontCam,
      );

  static const _keep = Object();
}

/// One-to-one voice and video calls with WebRTC.
///
/// Media flows directly between the two phones (or through a TURN relay)
/// and is encrypted by WebRTC itself (DTLS-SRTP). The set-up messages (offer,
/// answer, network candidates) travel through Naaksu end-to-end encrypted,
/// so the server cannot swap in its own keys and listen in.
///
/// Signals, all inside the encrypted channel:
///   offer / answer / ice      set up the call
///   ringing                   the phone called has it and rings
///   reoffer / reanswer        change it while it runs (camera added, network
///                             changed and the connection is restarted)
///   cam {on}                  camera turned on or off
///   decline / busy / end      the call is over
class CallManager {
  final SyncEngine sync;
  final AppDb db;
  final Ringer ringer;
  final CallAudio audio;
  CallManager(this.sync, this.db, {Ringer? ringer, CallAudio? audio})
      : ringer = ringer ?? Ringer.instance,
        audio = audio ?? CallAudio() {
    _sub = sync.callSignals.listen((s) {
      // One after another: candidates must not overtake their offer.
      _signals = _signals.then((_) => _onSignal(s)).catchError((Object e) => debugPrint('call: signal: $e'));
    });
    _actions = this.ringer.actions.listen(_onRingAction);
    this.audio.route.addListener(_updateProximity);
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

  /// How long an answered call may take to connect.
  static const connectFor = Duration(seconds: 30);

  /// How long a broken connection may try to come back before the call ends.
  static const reconnectFor = Duration(seconds: 30);

  /// Settings → Calls: background noise suppression for the microphone.
  static bool noiseSuppression = true;

  final call = ValueNotifier<CallInfo?>(null);

  /// The call shown as a small bubble while the user does something else.
  final minimized = ValueNotifier(false);
  final localRenderer = RTCVideoRenderer();
  final remoteRenderer = RTCVideoRenderer();
  bool _renderersReady = false;

  late final StreamSubscription<CallSignal> _sub;
  late final StreamSubscription<(RingAction, RingCall)> _actions;
  Future<void> _signals = Future.value();
  String? _answering; // accepted on the notification, set-up still on its way
  RTCPeerConnection? _pc;
  MediaStream? _local;
  MediaStreamTrack? _camTrack;
  Map<String, dynamic>? _pendingOffer;
  final _pendingIce = <Map<String, dynamic>>[];
  bool _remoteSet = false;
  Timer? _ringTimer;

  // changing the call while it runs
  bool _makingOffer = false;
  bool _renegotiateAgain = false;
  bool _restartIce = false;

  // connection health
  Timer? _connectTimer;
  bool _triedAgain = false; // the first connection failed, a second is being tried
  Timer? _reconnectTimer;
  Timer? _giveUpTimer;
  Timer? _statsTimer;
  int _lostBefore = 0, _gotBefore = 0;

  // someone else calling meanwhile
  Map<String, dynamic>? _waitingOffer;
  final _waitingIce = <Map<String, dynamic>>[];
  Timer? _waitingTimer;
  Timer? _waitingBuzz;

  bool get busy => call.value != null && call.value!.phase != CallPhase.ended;

  void _set(CallInfo Function(CallInfo c) change) {
    final c = call.value;
    if (c != null) call.value = change(c);
  }

  @visibleForTesting
  void debugSetCall(CallInfo c) => call.value = c;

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
    minimized.value = false;
    call.value = CallInfo(id: id, peerId: peerId, video: video, outgoing: true, phase: CallPhase.ringingOut);
    sync.kick(); // finds a dead connection now, not when the call is sent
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
    _mustConnect();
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

  /// "Connecting…" never lasts forever: it connects, or the call ends.
  void _mustConnect() {
    _connectTimer?.cancel();
    _connectTimer = Timer(connectFor, () {
      if (call.value?.phase != CallPhase.connecting) return;
      _send('end');
      _finish('failed', note: tr('Connection nahi ban saka', 'Could not connect'));
    });
  }

  Future<void> hangUp() async {
    final c = call.value;
    if (c == null || c.phase == CallPhase.ended) return;
    _send('end');
    await _finish(c.phase == CallPhase.active ? 'answered' : (c.outgoing ? 'missed' : 'declined'));
  }

  // ---------------- someone else calls meanwhile ----------------

  /// Rejects the second call and keeps talking.
  void declineWaiting() {
    final w = call.value?.waiting;
    if (w == null) return;
    sync.sendCallSignal(w.peerId, {'t': 'decline', 'call': w.id}, push: 'done');
    _log(w.id, w.peerId, w.video, outgoing: false, result: 'declined');
    _clearWaiting();
  }

  /// Ends this call and answers the one waiting.
  Future<void> answerWaiting() async {
    final c = call.value;
    final w = c?.waiting;
    final offer = _waitingOffer;
    if (c == null || w == null || offer == null) return;
    final ice = List.of(_waitingIce);
    _clearWaiting();
    _send('end');
    await _finish(c.phase == CallPhase.active ? 'answered' : 'missed', linger: false);
    _pendingOffer = offer;
    _pendingIce
      ..clear()
      ..addAll(ice);
    minimized.value = false;
    call.value = CallInfo(id: w.id, peerId: w.peerId, video: w.video, outgoing: false, phase: CallPhase.ringingIn);
    await accept();
  }

  void _clearWaiting() {
    _waitingTimer?.cancel();
    _waitingBuzz?.cancel();
    _waitingOffer = null;
    _waitingIce.clear();
    _set((c) => c.copy(waiting: null));
  }

  void _startWaiting(CallSignal s) {
    final d = s.data;
    final w = WaitingCall(d['call'] as String, s.from, d['video'] == true);
    _waitingOffer = d;
    _waitingIce.clear();
    _set((c) => c.copy(waiting: w));
    sync.sendCallSignal(s.from, {'t': 'ringing', 'call': w.id});
    // A short buzz now and then, like call waiting on a phone.
    HapticFeedback.mediumImpact();
    _waitingBuzz = Timer.periodic(const Duration(seconds: 3), (_) => HapticFeedback.mediumImpact());
    _waitingTimer = Timer(ringTimeout, () {
      if (call.value?.waiting?.id != w.id) return;
      sync.sendCallSignal(w.peerId, {'t': 'busy', 'call': w.id});
      _log(w.id, w.peerId, w.video, outgoing: false, result: 'missed');
      _clearWaiting();
    });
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

  /// Camera on or off at any time: a voice call becomes a video call and back.
  Future<void> toggleCamera() async {
    final c = call.value;
    if (c == null || c.phase == CallPhase.ended) return;
    // The call has one picture from me: the screen or the camera.
    if (c.sharing) {
      _camBefore = true;
      return _stopSharing();
    }
    final on = !c.camOn;
    try {
      _set((c) => c.copy(camOn: on));
      if (on) {
        await _cameraOn();
      } else {
        await _cameraOff();
      }
      _send('cam', {'on': on});
      await audio.setVideo(call.value?.showsVideo ?? false);
      _updateProximity();
    } catch (e) {
      debugPrint('call: camera: $e');
      _set((c) => c.copy(camOn: false, note: tr('Camera nahi khula', 'Could not open the camera')));
    }
  }

  /// Magic voice: changes how I sound. Only my own screen shows that it is on.
  Future<void> setVoiceFx(String id) async {
    final c = call.value;
    if (c == null || c.phase == CallPhase.ended) return;
    final ok = await VoiceFx.apply(id);
    if (!ok) {
      _set((c) => c.copy(note: tr('Is device par magic voice abhi nahi chalti', 'Magic voice does not work on this device yet')));
      return;
    }
    _set((c) => c.copy(voiceFx: id));
    if (id == 'woman_ai') unawaited(_tellIfTooSlow());
  }

  /// Says so, on my screen only, if the plain voice took over from the AI one.
  Future<void> _tellIfTooSlow() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final c = call.value;
      if (c == null || c.phase == CallPhase.ended || c.voiceFx != 'woman_ai') return;
      if (await VoiceFx.aiTooSlow()) {
        _set((c) => c.copy(note: tr('Yeh phone AI awaaz ke liye slow hai, aam "Aurat" chal rahi hai', 'This phone is too slow for the AI voice; using the plain "Woman"')));
        return;
      }
    }
  }

  MediaStreamTrack? _screenTrack;

  /// Shows my screen instead of my camera, and back. [source]: which screen or
  /// window, on a computer.
  Future<void> toggleScreenShare({String? source}) async {
    final c = call.value;
    if (c == null || _pc == null || c.phase == CallPhase.ended) return;
    if (c.sharing) return _stopSharing();
    MediaStream? screen;
    try {
      // Android wants, in this order: the person's yes, the service, the capture.
      // The whole screen: Android 14 also offers a single app, and then nothing
      // is seen once that app is left.
      if (VoiceFx.supported && !await Helper.requestCapturePermission(fullScreenOnly: true)) return;
      await VoiceFx.screenService(true);
      screen = await navigator.mediaDevices.getDisplayMedia({
        'video': source == null ? true : {'deviceId': {'exact': source}, 'mandatory': {'frameRate': 15.0}},
        'audio': false,
      });
      final track = screen.getVideoTracks().first;
      _screenTrack = track;
      track.onEnded = () => _stopSharing();
      // The camera rests meanwhile: running both makes the phone slow. My own
      // screen is never drawn here, it would show itself inside itself.
      _camBefore = call.value?.camOn ?? false;
      if (_camBefore) await _cameraOff();
      final sender = await _sendVideo(track);
      if (sender != null) await _fitScreen(sender);
      _set((c) => c.copy(sharing: true, camOn: false));
      _send('cam', {'on': true});
      _send('share', {'on': true});
      await audio.setVideo(true);
      _updateProximity();
    } catch (e) {
      debugPrint('call: screen share: $e');
      _screenTrack = null;
      for (final t in screen?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await VoiceFx.screenService(false);
      if (_camBefore && _camTrack == null) await _cameraBack();
      _set((c) => c.copy(sharing: false, note: tr('Screen share shuru nahi ho saka', 'Could not share the screen')));
    }
  }

  bool _camBefore = false; // the camera was on when sharing began

  /// The camera again after sharing. Android refuses it while the app is not
  /// on screen; then it simply stays off.
  Future<void> _cameraBack() async {
    _camBefore = false;
    try {
      await _cameraOn();
      _set((c) => c.copy(camOn: true));
    } catch (e) {
      debugPrint('call: camera after sharing: $e');
      _set((c) => c.copy(camOn: false));
    }
  }

  /// Puts [track] on the call's video line, adding the line if there is none.
  /// It always belongs to my stream: a picture that belongs to none reached
  /// the other side and was never shown.
  Future<RTCRtpSender?> _sendVideo(MediaStreamTrack track) async {
    final pc = _pc;
    final local = _local;
    if (pc == null || local == null) return null;
    for (final t in await pc.getTransceivers()) {
      if (t.receiver.track?.kind != 'video' && t.sender.track?.kind != 'video') continue;
      await t.sender.replaceTrack(track);
      final dir = await t.getCurrentDirection();
      if (dir != TransceiverDirection.SendRecv && dir != TransceiverDirection.SendOnly) {
        await t.sender.setStreams([local]);
        await t.setDirection(TransceiverDirection.SendRecv);
        await _renegotiate();
      }
      return t.sender;
    }
    final sender = await pc.addTrack(track, local);
    await _renegotiate();
    return sender;
  }

  /// A phone's screen is far larger than a camera picture; sent whole, many
  /// phones cannot encode it in time and the other side sees nothing.
  /// [whole]: the camera again, at its own size.
  Future<void> _fitScreen(RTCRtpSender sender, {bool whole = false}) async {
    try {
      final size = WidgetsBinding.instance.platformDispatcher.views.first.display.size;
      final p = sender.parameters;
      for (final e in p.encodings ?? <RTCRtpEncoding>[]) {
        e.scaleResolutionDownBy = whole ? 1.0 : max(1.0, size.longestSide / (VoiceFx.supported ? 1440 : 1920));
        e.maxFramerate = whole ? 30 : 15;
        e.maxBitrate = whole ? 2500000 : 1800000;
      }
      await sender.setParameters(p);
    } catch (e) {
      debugPrint('call: screen size: $e');
    }
  }

  Future<void> _stopSharing() async {
    final track = _screenTrack;
    _screenTrack = null;
    if (track == null) return;
    for (final s in await _pc?.getSenders() ?? <RTCRtpSender>[]) {
      if (s.track?.id != track.id) continue;
      await s.replaceTrack(null);
      await _fitScreen(s, whole: true);
    }
    await track.stop();
    await VoiceFx.screenService(false);
    _set((c) => c.copy(sharing: false));
    if (_camBefore && _pc != null) await _cameraBack();
    _send('cam', {'on': call.value?.camOn ?? false});
    _send('share', {'on': false});
    await audio.setVideo(call.value?.showsVideo ?? false);
    _updateProximity();
  }

  /// Front and back on a phone; the next camera on a computer.
  Future<void> switchCamera() async {
    final t = _camTrack;
    if (t == null || _switching) return;
    _switching = true;
    try {
      if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
        final front = await Helper.switchCamera(t);
        _set((c) => c.copy(frontCam: front));
        return;
      }
      final cams = [for (final d in await navigator.mediaDevices.enumerateDevices()) if (d.kind == 'videoinput') d.deviceId];
      if (cams.length < 2) {
        _set((c) => c.copy(note: tr('Ek hi camera hai', 'There is only one camera')));
        return;
      }
      _camIndex = (_camIndex + 1) % cams.length;
      await _cameraOff();
      await _cameraOn(device: cams[_camIndex]);
    } catch (e) {
      debugPrint('call: switch camera: $e');
    } finally {
      _switching = false;
    }
  }

  bool _switching = false;
  int _camIndex = 0;

  Future<void> chooseAudio(AudioRoute r) => audio.choose(r);
  Future<void> toggleSpeaker() => audio.toggleSpeaker();

  Future<MediaStreamTrack> _openCamera(String? device) async {
    final s = await navigator.mediaDevices.getUserMedia({
      'audio': false,
      'video': {if (device == null) 'facingMode': 'user' else 'deviceId': device, 'width': 1280, 'height': 720},
    });
    return s.getVideoTracks().first;
  }

  Future<void> _cameraOn({String? device}) async {
    if (_pc == null) return;
    final track = await _openCamera(device);
    _camTrack = track;
    _set((c) => c.copy(frontCam: true));
    await _local?.addTrack(track);
    localRenderer.srcObject = _local;
    await _sendVideo(track);
  }

  Future<void> _cameraOff() async {
    final track = _camTrack;
    _camTrack = null;
    if (track == null) return;
    for (final s in await _pc?.getSenders() ?? <RTCRtpSender>[]) {
      if (s.track?.id == track.id) await s.replaceTrack(null);
    }
    await _local?.removeTrack(track);
    await track.stop();
  }

  // ---------------- plumbing ----------------

  /// Their picture came without a stream (older versions send it so).
  Future<void> _showLoose(MediaStreamTrack track) async {
    try {
      final s = await createLocalMediaStream('remote-video');
      await s.addTrack(track);
      remoteRenderer.srcObject = s;
    } catch (e) {
      debugPrint('call: remote video: $e');
    }
  }

  Future<void> _setUp(bool video) async {
    final pc = await createPeerConnection(_rtcConfig);
    _pc = pc;
    _remoteSet = false;
    _triedAgain = false;
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      _send('ice', {
        'c': {'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex},
      });
    };
    pc.onTrack = (e) {
      if (e.streams.isNotEmpty) {
        remoteRenderer.srcObject = e.streams.first;
      } else if (e.track.kind == 'video') {
        unawaited(_showLoose(e.track));
      }
    };
    pc.onConnectionState = (s) {
      final c = call.value;
      if (c == null) return;
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected && c.phase != CallPhase.active) {
        _ringTimer?.cancel();
        call.value = c.copy(phase: CallPhase.active, connectedAt: DateTime.now());
        ringer.connected(c.id);
        _startStats();
        _updateProximity();
      }
    };
    pc.onIceConnectionState = _onIceState;

    try {
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': noiseSuppression, 'autoGainControl': true},
        'video': video ? {'facingMode': 'user', 'width': 1280, 'height': 720} : false,
      });
      final cams = _local!.getVideoTracks();
      _camTrack = cams.isEmpty ? null : cams.first;
      // Settings → Calls → Magic voice: the default effect for every call.
      final fx = Prefs.voiceFx.value;
      if (fx != 'none' && await VoiceFx.apply(fx)) {
        _set((c) => c.copy(voiceFx: fx));
        if (fx == 'woman_ai') unawaited(_tellIfTooSlow());
      }
      localRenderer.srcObject = _local;
      for (final t in _local!.getTracks()) {
        await pc.addTrack(t, _local!);
      }
    } catch (e) {
      // No microphone/camera (or permission denied): still connect and
      // receive, so the call is not lost; say so on screen.
      debugPrint('call: no local media: $e');
      _set((c) => c.copy(camOn: false, note: video ? tr('Camera/mic nahi mila', 'No camera or microphone') : tr('Mic nahi mila', 'No microphone')));
      _local ??= await createLocalMediaStream('local');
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
    await audio.start(video: video);
  }

  /// Sends a new offer that describes the call as it is now. Two phones that
  /// change their call at the same moment are sorted out by [_onReoffer].
  Future<void> _renegotiate({bool restartIce = false}) async {
    final pc = _pc;
    final c = call.value;
    if (pc == null || c == null || c.phase == CallPhase.ended) return;
    _restartIce |= restartIce;
    if (_makingOffer || pc.signalingState != RTCSignalingState.RTCSignalingStateStable) {
      _renegotiateAgain = true;
      return;
    }
    _makingOffer = true;
    try {
      final offer = await pc.createOffer({if (_restartIce) 'iceRestart': true});
      _restartIce = false;
      await pc.setLocalDescription(offer);
      _send('reoffer', {'sdp': offer.sdp});
    } catch (e) {
      debugPrint('call: renegotiate: $e');
    } finally {
      _makingOffer = false;
    }
  }

  Future<void> _onReoffer(String sdp) async {
    final pc = _pc;
    final c = call.value;
    if (pc == null || c == null) return;
    final collision = _makingOffer || pc.signalingState != RTCSignalingState.RTCSignalingStateStable;
    if (collision) {
      // Both changed the call at once. The one who answered it gives way,
      // the caller's offer wins; the loser sends its change again afterwards.
      if (c.outgoing) return;
      await pc.setLocalDescription(RTCSessionDescription('', 'rollback'));
      _renegotiateAgain = true;
    }
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    _remoteSet = true;
    await _flushIce();
    final answer = await pc.createAnswer({});
    await pc.setLocalDescription(answer);
    _send('reanswer', {'sdp': answer.sdp});
    if (_renegotiateAgain) {
      _renegotiateAgain = false;
      await _renegotiate();
    }
  }

  Future<void> _onReanswer(String sdp) async {
    final pc = _pc;
    if (pc == null || pc.signalingState != RTCSignalingState.RTCSignalingStateHaveLocalOffer) return;
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
    if (_renegotiateAgain) {
      _renegotiateAgain = false;
      await _renegotiate();
    }
  }

  /// Networks change (WiFi to mobile data, a lift, a tunnel). Instead of
  /// ending the call, show "Reconnecting…" and let the caller restart the
  /// connection; give up only after [reconnectFor].
  void _onIceState(RTCIceConnectionState s) {
    final c = call.value;
    if (c == null || c.phase == CallPhase.ended) return;
    switch (s) {
      case RTCIceConnectionState.RTCIceConnectionStateConnected || RTCIceConnectionState.RTCIceConnectionStateCompleted:
        _reconnectTimer?.cancel();
        _giveUpTimer?.cancel();
        _giveUpTimer = null;
        if (c.reconnecting) call.value = c.copy(reconnecting: false);
      case RTCIceConnectionState.RTCIceConnectionStateDisconnected || RTCIceConnectionState.RTCIceConnectionStateFailed:
        if (c.phase != CallPhase.active) {
          // Try once more from scratch before giving up ([_mustConnect]).
          if (s == RTCIceConnectionState.RTCIceConnectionStateFailed && c.outgoing && !_triedAgain) {
            _triedAgain = true;
            _renegotiate(restartIce: true);
          }
          return;
        }
        if (!c.reconnecting) call.value = c.copy(reconnecting: true);
        final failed = s == RTCIceConnectionState.RTCIceConnectionStateFailed;
        _reconnectTimer?.cancel();
        _reconnectTimer = Timer(failed ? Duration.zero : const Duration(seconds: 3), () {
          if (call.value?.reconnecting == true && call.value!.outgoing) {
            sync.kick(); // our signalling connection may have died too
            _renegotiate(restartIce: true);
          }
        });
        _giveUpTimer ??= Timer(reconnectFor, () {
          if (call.value?.reconnecting == true) {
            _send('end');
            _finish('answered', note: tr('Connection toot gaya', 'Connection lost'));
          }
        });
      default:
    }
  }

  /// Round-trip time and lost packets, every two seconds, for the signal bars.
  void _startStats() {
    _statsTimer?.cancel();
    _lostBefore = 0;
    _gotBefore = 0;
    _statsTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final pc = _pc;
      if (pc == null || call.value?.phase != CallPhase.active) return;
      try {
        var rtt = 0.0;
        var lost = 0, got = 0;
        for (final r in await pc.getStats()) {
          final v = r.values;
          if (r.type == 'candidate-pair' && (v['nominated'] == true || v['state'] == 'succeeded')) {
            rtt = (v['currentRoundTripTime'] as num?)?.toDouble() ?? rtt;
          } else if (r.type == 'inbound-rtp' && v['kind'] == 'audio') {
            lost = (v['packetsLost'] as num?)?.toInt() ?? 0;
            got = (v['packetsReceived'] as num?)?.toInt() ?? 0;
          }
        }
        final dLost = lost - _lostBefore, dGot = got - _gotBefore;
        _lostBefore = lost;
        _gotBefore = got;
        final loss = dLost + dGot <= 0 ? 0.0 : dLost / (dLost + dGot);
        final q = qualityOf(rtt, loss);
        if (call.value?.quality != q) _set((c) => c.copy(quality: q));
      } catch (_) {}
    });
  }

  @visibleForTesting
  static CallQuality qualityOf(double rttSeconds, double loss) => rttSeconds > 0.6 || loss > 0.10
      ? CallQuality.bad
      : (rttSeconds > 0.3 || loss > 0.03 ? CallQuality.weak : CallQuality.good);

  /// Screen off at the ear: on a voice call through the earpiece.
  void _updateProximity() {
    final c = call.value;
    final on = c != null &&
        c.phase != CallPhase.ended &&
        c.phase != CallPhase.ringingIn &&
        !c.showsVideo &&
        audio.route.value == AudioRoute.earpiece;
    ringer.nearEar(on);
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

  /// Set by the group call manager: a group call is on, so I am busy.
  static bool Function() inGroupCall = () => false;

  Future<void> _onSignal(CallSignal s) async {
    final d = s.data;
    final type = d['t'] as String?;
    final callId = d['call'] as String?;
    final c = call.value;
    if (type == null || type.startsWith('g')) return; // group call signals
    if (type == 'offer' && inGroupCall()) {
      await sync.sendCallSignal(s.from, {'t': 'busy', 'call': callId});
      return;
    }

    if (type == 'offer') {
      // An offer that waited on the server while we were offline is stale.
      final age = sync.serverNow() - s.serverTs;
      if (age > ringTimeout.inMilliseconds) {
        if (_answering == callId) return _finish('missed', note: tr('Call khatam ho chuki', 'The call has already ended'));
        await _log(callId!, s.from, d['video'] == true, outgoing: false, result: 'missed', at: s.serverTs);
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
      if (Prefs.silenceUnknown.value && !(await db.knownIds()).contains(s.from)) {
        // Their phone rings until it gives up, as if nobody was there.
        await _log(callId, s.from, d['video'] == true, outgoing: false, result: 'missed');
        return;
      }
      if (busy) {
        // Talking already: let the user choose. While ringing or dialling,
        // or with a second call already waiting, say busy.
        final talking = c!.phase == CallPhase.active || (c.phase == CallPhase.connecting && _answering == null);
        if (talking && c.waiting == null && c.peerId != s.from && c.id != callId) return _startWaiting(s);
        sync.sendCallSignal(s.from, {'t': 'busy', 'call': callId});
        await _log(callId, s.from, d['video'] == true, outgoing: false, result: 'missed');
        return;
      }
      _pendingOffer = d;
      _pendingIce.clear();
      minimized.value = false;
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
      _send('ringing');
      unawaited(ringer.ring(await _ringCall(call.value!)));
      return;
    }

    // Signals for the call that is waiting.
    final w = c?.waiting;
    if (w != null && w.id == callId && w.peerId == s.from) {
      if (type == 'ice') _waitingIce.add((d['c'] as Map).cast<String, dynamic>());
      if (type == 'end') {
        await _log(w.id, w.peerId, w.video, outgoing: false, result: 'missed');
        _clearWaiting();
      }
      return;
    }

    // Everything else must belong to the current call, from the right person.
    if (c == null || c.id != callId || c.peerId != s.from) return;
    switch (type) {
      case 'answer':
        await _pc?.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'answer'));
        _remoteSet = true;
        await _flushIce();
        if (call.value?.phase == CallPhase.ringingOut) {
          _ringTimer?.cancel();
          call.value = call.value!.copy(phase: CallPhase.connecting);
          _mustConnect();
        }
      case 'ringing':
        _set((c) => c.copy(ringing: true));
      case 'reoffer':
        await _onReoffer(d['sdp'] as String);
      case 'reanswer':
        await _onReanswer(d['sdp'] as String);
      case 'share':
        _set((c) => c.copy(remoteSharing: d['on'] == true));
      case 'cam':
        _set((c) => c.copy(remoteVideo: d['on'] == true));
        await audio.setVideo(call.value?.showsVideo ?? false);
        _updateProximity();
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
    unawaited(VoiceFx.apply('none'));
    if (_screenTrack != null) {
      try {
        await _screenTrack!.stop();
      } catch (_) {}
      _screenTrack = null;
      unawaited(VoiceFx.screenService(false));
    }
    _statsTimer?.cancel();
    _connectTimer?.cancel();
    _reconnectTimer?.cancel();
    _giveUpTimer?.cancel();
    _giveUpTimer = null;
    _makingOffer = _renegotiateAgain = _restartIce = false;
    try {
      for (final t in _local?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _camTrack?.stop();
      await _local?.dispose();
      await _pc?.close();
    } catch (_) {}
    _local = null;
    _camTrack = null;
    _pc = null;
    await audio.stop();
    if (_renderersReady) {
      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
    }
  }

  Future<void> _finish(String result, {String? note, bool linger = true}) async {
    final c = call.value;
    _ringTimer?.cancel();
    _pendingOffer = null;
    _answering = null;
    _pendingIce.clear();
    if (c?.waiting != null && linger) {
      // The call they were waiting for is over; theirs can still be answered.
      sync.sendCallSignal(c!.waiting!.peerId, {'t': 'busy', 'call': c.waiting!.id});
      _clearWaiting();
    }
    ringer.overLockScreen(false);
    ringer.nearEar(false);
    if (c != null) unawaited(ringer.stop(c.id));
    await _release();
    if (c == null) return;
    call.value = c.copy(phase: CallPhase.ended, note: note, reconnecting: false, waiting: null);
    final seconds = c.connectedAt == null ? 0 : DateTime.now().difference(c.connectedAt!).inSeconds;
    await _log(c.id, c.peerId, c.video || c.camOn, outgoing: c.outgoing, result: result, seconds: seconds);
    if (!linger) {
      call.value = null;
      return;
    }
    // Leave "Call ended" on screen briefly, then clear.
    Timer(const Duration(milliseconds: 1500), () {
      if (call.value?.id == c.id && call.value?.phase == CallPhase.ended) {
        call.value = null;
        minimized.value = false;
      }
    });
  }

  Future<void> _log(String id, String peerId, bool video,
          {required bool outgoing, required String result, int seconds = 0, int? at}) =>
      db.addCall(CallLogData(
        id: id,
        peerId: peerId,
        video: video,
        outgoing: outgoing,
        ts: at ?? DateTime.now().millisecondsSinceEpoch,
        seconds: seconds,
        result: result,
      ));

  Future<void> dispose() async {
    await _sub.cancel();
    await _actions.cancel();
    audio.route.removeListener(_updateProximity);
    _waitingTimer?.cancel();
    _waitingBuzz?.cancel();
    await hangUp();
    if (_renderersReady) {
      await localRenderer.dispose();
      await remoteRenderer.dispose();
    }
  }
}
