import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/sync.dart';
import '../l10n.dart';
import 'call_audio.dart';
import 'call_manager.dart';
import 'voice_fx.dart';

enum GroupCallPhase { invited, joining, active, ended }

/// One other member in a group call: their own connection and video.
class GroupPeer {
  final String userId;
  RTCPeerConnection? pc;
  final RTCVideoRenderer renderer = RTCVideoRenderer();
  bool rendererReady = false;
  bool video = false;
  bool connected = false;
  bool remoteSet = false;
  final pending = <Map<String, dynamic>>[];
  GroupPeer(this.userId);
}

class GroupCallState {
  final String id, groupId, invitedBy;
  final bool video;
  final GroupCallPhase phase;
  final bool muted, camOn;
  final String voiceFx;
  final List<String> members; // everyone invited
  final String? note;
  const GroupCallState({
    required this.id,
    required this.groupId,
    required this.invitedBy,
    required this.video,
    required this.phase,
    required this.members,
    this.muted = false,
    this.camOn = false,
    this.voiceFx = 'none',
    this.note,
  });

  GroupCallState copy({GroupCallPhase? phase, bool? muted, bool? camOn, String? voiceFx, String? note}) => GroupCallState(
        id: id,
        groupId: groupId,
        invitedBy: invitedBy,
        video: video,
        phase: phase ?? this.phase,
        members: members,
        muted: muted ?? this.muted,
        camOn: camOn ?? this.camOn,
        voiceFx: voiceFx ?? this.voiceFx,
        note: note ?? this.note,
      );
}

/// Group voice and video calls for small groups (up to [maxPeople]).
///
/// Every member connects directly to every other member ("mesh"), so the
/// server only passes the encrypted set-up messages along, exactly as for a
/// one-to-one call. Mesh is fine for a handful of people; bigger calls would
/// need a media server.
///
/// Signals, inside the encrypted channel ("call" kind, never stored):
///   ginvite {members, group, video}   someone started a call
///   gjoin                              I am in: those already in offer to me
///   goffer / ganswer / gice            set up one pair
///   gcam {on} / gleave                 camera changed / I left
class GroupCallManager {
  static const maxPeople = 8;
  static const inviteFor = Duration(seconds: 60);

  final SyncEngine sync;
  final AppDb db;
  final CallManager oneToOne;
  final CallAudio audio = CallAudio();

  final state = ValueNotifier<GroupCallState?>(null);
  final peers = ValueNotifier<Map<String, GroupPeer>>({});
  final localRenderer = RTCVideoRenderer();
  bool _localReady = false;
  MediaStream? _local;
  StreamSubscription<CallSignal>? _sub;
  Future<void> _chain = Future.value();
  Timer? _inviteTimer;

  GroupCallManager(this.sync, this.db, this.oneToOne) {
    CallManager.inGroupCall = () => state.value != null && state.value!.phase != GroupCallPhase.ended && state.value!.phase != GroupCallPhase.invited;
    _sub = sync.callSignals.listen((s) {
      final t = s.data['t'];
      if (t is! String || !t.startsWith('g')) return;
      _chain = _chain.then((_) => _onSignal(s)).catchError((Object e) => debugPrint('group call: $e'));
    });
  }

  String get myId => sync.myId;

  // ---------------- starting, joining, leaving ----------------

  /// Starts a call in a group. Returns why it could not start, or null.
  Future<String?> start(String groupId, {required bool video}) async {
    if (state.value != null || oneToOne.busy) return tr('Pehle se call chal rahi hai', 'A call is already on');
    final members = await db.groupMemberIds(groupId);
    if (!members.contains(myId)) return tr('Aap is group mein nahi', 'You are not in this group');
    if (members.length > maxPeople) return tr('Group calls abhi $maxPeople logon tak', 'Group calls are for up to $maxPeople people for now');
    final id = const Uuid().v4();
    state.value = GroupCallState(id: id, groupId: groupId, invitedBy: myId, video: video, phase: GroupCallPhase.joining, members: members, camOn: video);
    await _openMedia(video);
    state.value = state.value!.copy(phase: GroupCallPhase.active);
    for (final u in members) {
      if (u != myId) await sync.sendCallSignal(u, {'t': 'ginvite', 'call': id, 'group': groupId, 'video': video, 'members': members});
    }
    await db.addSystem(groupId, video ? 'Aap ne group video call shuru ki' : 'Aap ne group call shuru ki');
    return null;
  }

  Future<void> join() async {
    final s = state.value;
    if (s == null || s.phase != GroupCallPhase.invited) return;
    _inviteTimer?.cancel();
    state.value = s.copy(phase: GroupCallPhase.joining, camOn: s.video);
    await _openMedia(s.video);
    state.value = state.value!.copy(phase: GroupCallPhase.active);
    for (final u in s.members) {
      if (u != myId) await sync.sendCallSignal(u, {'t': 'gjoin', 'call': s.id});
    }
  }

  Future<void> decline() async {
    _inviteTimer?.cancel();
    state.value = null;
  }

  Future<void> leave() async {
    final s = state.value;
    if (s == null) return;
    for (final u in peers.value.keys) {
      await sync.sendCallSignal(u, {'t': 'gleave', 'call': s.id});
    }
    await _release();
    state.value = s.copy(phase: GroupCallPhase.ended);
    Timer(const Duration(milliseconds: 1200), () {
      if (state.value?.id == s.id) state.value = null;
    });
  }

  void toggleMute() {
    final s = state.value;
    if (s == null) return;
    for (final t in _local?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = s.muted;
    }
    state.value = s.copy(muted: !s.muted);
  }

  Future<void> toggleCamera() async {
    final s = state.value;
    if (s == null) return;
    final on = !s.camOn;
    for (final t in _local?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = on;
    }
    state.value = s.copy(camOn: on);
    for (final u in peers.value.keys) {
      await sync.sendCallSignal(u, {'t': 'gcam', 'call': s.id, 'on': on});
    }
  }

  Future<void> setVoiceFx(String id) async {
    if (await VoiceFx.apply(id)) state.value = state.value?.copy(voiceFx: id);
  }

  // ---------------- signals ----------------

  Future<void> _onSignal(CallSignal sig) async {
    final d = sig.data;
    final t = d['t'] as String;
    final callId = d['call'] as String?;
    final s = state.value;
    switch (t) {
      case 'ginvite':
        final groupId = d['group'] as String? ?? '';
        final members = (d['members'] as List? ?? const []).cast<String>();
        // Only from a member of a group I am in, and not a stale one.
        final mine = await db.groupMemberIds(groupId);
        if (!mine.contains(sig.from) || !mine.contains(myId) || !members.contains(myId)) return;
        if (sync.serverNow() - sig.serverTs > inviteFor.inMilliseconds) return;
        final name = await _name(sig.from);
        await db.addSystem(groupId, '$name ne ${d['video'] == true ? 'group video call' : 'group call'} shuru ki', ts: sig.serverTs);
        if (s != null || oneToOne.busy) return; // already in a call
        state.value = GroupCallState(
          id: callId!,
          groupId: groupId,
          invitedBy: sig.from,
          video: d['video'] == true,
          phase: GroupCallPhase.invited,
          members: [for (final m in members) if (mine.contains(m)) m],
        );
        _inviteTimer = Timer(inviteFor, () {
          if (state.value?.id == callId && state.value?.phase == GroupCallPhase.invited) state.value = null;
        });
      case 'gjoin':
        if (s == null || s.id != callId || s.phase != GroupCallPhase.active || !s.members.contains(sig.from)) return;
        if (peers.value.containsKey(sig.from)) return;
        // I was here first: I make the offer.
        final p = await _peer(sig.from);
        final offer = await p.pc!.createOffer();
        await p.pc!.setLocalDescription(offer);
        await sync.sendCallSignal(sig.from, {'t': 'goffer', 'call': s.id, 'sdp': offer.sdp, 'video': s.camOn});
      case 'goffer':
        if (s == null || s.id != callId || s.phase == GroupCallPhase.ended || !s.members.contains(sig.from)) return;
        final p = peers.value[sig.from] ?? await _peer(sig.from);
        p.video = d['video'] == true;
        await p.pc!.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'offer'));
        p.remoteSet = true;
        final answer = await p.pc!.createAnswer();
        await p.pc!.setLocalDescription(answer);
        await sync.sendCallSignal(sig.from, {'t': 'ganswer', 'call': s.id, 'sdp': answer.sdp, 'video': s.camOn});
        await _flush(p);
      case 'ganswer':
        final p = peers.value[sig.from];
        if (s == null || s.id != callId || p == null) return;
        p.video = d['video'] == true;
        await p.pc!.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'answer'));
        p.remoteSet = true;
        await _flush(p);
        _touch();
      case 'gice':
        final p = peers.value[sig.from];
        if (s == null || s.id != callId || p == null) return;
        final c = (d['c'] as Map).cast<String, dynamic>();
        if (p.remoteSet) {
          await p.pc!.addCandidate(RTCIceCandidate(c['candidate'] as String?, c['sdpMid'] as String?, c['sdpMLineIndex'] as int?));
        } else {
          p.pending.add(c);
        }
      case 'gcam':
        final p = peers.value[sig.from];
        if (s == null || s.id != callId || p == null) return;
        p.video = d['on'] == true;
        _touch();
      case 'gleave':
        if (s == null || s.id != callId) return;
        await _drop(sig.from);
    }
  }

  // ---------------- plumbing ----------------

  Future<void> _openMedia(bool video) async {
    if (!_localReady) {
      await localRenderer.initialize();
      _localReady = true;
    }
    try {
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': CallManager.noiseSuppression, 'autoGainControl': true},
        'video': video ? {'facingMode': 'user', 'width': 480, 'height': 360} : false,
      });
    } catch (e) {
      debugPrint('group call: no media: $e');
      _local = await createLocalMediaStream('local');
      state.value = state.value?.copy(note: tr('Mic/camera nahi mila', 'No microphone or camera'), camOn: false);
    }
    localRenderer.srcObject = _local;
    await audio.start(video: video);
  }

  Future<GroupPeer> _peer(String userId) async {
    final p = GroupPeer(userId);
    await p.renderer.initialize();
    p.rendererReady = true;
    final pc = await createPeerConnection(_rtcConfig);
    p.pc = pc;
    for (final t in _local?.getTracks() ?? <MediaStreamTrack>[]) {
      await pc.addTrack(t, _local!);
    }
    // Always ready to receive video, even when joining with the camera off.
    if ((_local?.getVideoTracks() ?? const []).isEmpty) {
      await pc.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeVideo, init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly));
    }
    pc.onIceCandidate = (c) {
      final s = state.value;
      if (c.candidate == null || s == null) return;
      sync.sendCallSignal(userId, {
        't': 'gice',
        'call': s.id,
        'c': {'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex},
      });
    };
    pc.onTrack = (e) {
      if (e.streams.isNotEmpty) p.renderer.srcObject = e.streams.first;
      _touch();
    };
    pc.onConnectionState = (st) {
      p.connected = st == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      if (st == RTCPeerConnectionState.RTCPeerConnectionStateFailed) _drop(userId);
      _touch();
    };
    peers.value = {...peers.value, userId: p};
    return p;
  }

  Future<void> _flush(GroupPeer p) async {
    for (final c in List.of(p.pending)) {
      await p.pc!.addCandidate(RTCIceCandidate(c['candidate'] as String?, c['sdpMid'] as String?, c['sdpMLineIndex'] as int?));
    }
    p.pending.clear();
  }

  Future<void> _drop(String userId) async {
    final p = peers.value[userId];
    if (p == null) return;
    peers.value = Map.of(peers.value)..remove(userId);
    try {
      await p.pc?.close();
      if (p.rendererReady) {
        p.renderer.srcObject = null;
        await p.renderer.dispose();
      }
    } catch (_) {}
  }

  void _touch() => peers.value = Map.of(peers.value);

  Future<void> _release() async {
    _inviteTimer?.cancel();
    for (final id in List.of(peers.value.keys)) {
      await _drop(id);
    }
    try {
      for (final t in _local?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _local?.dispose();
    } catch (_) {}
    _local = null;
    if (_localReady) localRenderer.srcObject = null;
    await audio.stop();
    unawaited(VoiceFx.apply('none'));
  }

  Future<String> _name(String id) async {
    final c = await db.contact(id);
    return (c?.name.isNotEmpty ?? false) ? c!.name : 'Koi';
  }

  static Map<String, dynamic> get _rtcConfig => {
        'iceServers': [
          {'urls': 'stun:stun.l.google.com:19302'},
          if (const String.fromEnvironment('TURN_URL').isNotEmpty)
            {
              'urls': const String.fromEnvironment('TURN_URL'),
              'username': const String.fromEnvironment('TURN_USER'),
              'credential': const String.fromEnvironment('TURN_PASS'),
            },
        ],
        'sdpSemantics': 'unified-plan',
      };

  Future<void> dispose() async {
    await _sub?.cancel();
    await _release();
    if (_localReady) await localRenderer.dispose();
  }
}
