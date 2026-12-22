import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Where the other person's voice comes out.
enum AudioRoute { earpiece, speaker, bluetooth, wired }

/// Picks the audio output during a call, like a phone call does:
///
/// * a Bluetooth or wired headset wins, also when it is connected mid-call;
/// * otherwise the earpiece for voice calls and the speaker for video;
/// * a choice the user makes stays until that device goes away.
///
/// Phones only; on a computer the system's own output is used.
class CallAudio {
  CallAudio({CallAudioBackend? backend}) : _io = backend ?? CallAudioBackend.native();

  final CallAudioBackend _io;
  final routes = ValueNotifier<Set<AudioRoute>>(const {});
  final route = ValueNotifier<AudioRoute?>(null);

  bool _video = false;
  bool _on = false;
  AudioRoute? _chosen;

  bool get supported => _io.supported;

  Future<void> start({required bool video}) async {
    if (!supported) return;
    _video = video;
    _chosen = null;
    _on = true;
    _io.onChange = _refresh;
    await _refresh(first: true);
  }

  /// A voice call became a video call (or back): move between earpiece and
  /// speaker unless the user picked something.
  Future<void> setVideo(bool video) async {
    if (!_on || _video == video) return;
    _video = video;
    await _apply();
  }

  Future<void> choose(AudioRoute r) async {
    if (!_on || !routes.value.contains(r)) return;
    _chosen = r;
    await _apply();
  }

  /// Speaker on or off: the button for when there is no headset.
  Future<void> toggleSpeaker() => choose(route.value == AudioRoute.speaker ? AudioRoute.earpiece : AudioRoute.speaker);

  Future<void> stop() async {
    if (!_on) return;
    _on = false;
    _io.onChange = null;
    _chosen = null;
    routes.value = const {};
    route.value = null;
  }

  Future<void> _refresh({bool first = false}) async {
    if (!_on) return;
    final before = routes.value;
    final now = await _io.available();
    if (!_on) return;
    routes.value = now;
    // A headset that just appeared takes over, as on any phone call.
    final added = now.difference(before);
    if (!first && (added.contains(AudioRoute.bluetooth) || added.contains(AudioRoute.wired))) _chosen = null;
    if (_chosen != null && !now.contains(_chosen)) _chosen = null;
    await _apply();
  }

  AudioRoute _best() {
    final r = routes.value;
    if (_chosen != null) return _chosen!;
    if (r.contains(AudioRoute.bluetooth)) return AudioRoute.bluetooth;
    if (r.contains(AudioRoute.wired)) return AudioRoute.wired;
    if (_video || !r.contains(AudioRoute.earpiece)) return AudioRoute.speaker;
    return AudioRoute.earpiece;
  }

  Future<void> _apply() async {
    final want = _best();
    try {
      await _io.select(want, speakerFirst: _video);
      route.value = want;
    } catch (e) {
      debugPrint('call audio: $e');
    }
  }
}

/// The phone's audio system, behind a seam so the choosing can be tested.
abstract class CallAudioBackend {
  bool get supported;
  Future<void> Function()? onChange;
  Future<Set<AudioRoute>> available();
  Future<void> select(AudioRoute r, {required bool speakerFirst});

  factory CallAudioBackend.native() = _NativeAudio;
}

class _NativeAudio implements CallAudioBackend {
  @override
  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> Function()? _onChange;
  @override
  Future<void> Function()? get onChange => _onChange;
  @override
  set onChange(Future<void> Function()? f) {
    _onChange = f;
    navigator.mediaDevices.ondevicechange = f == null ? null : (_) => f();
  }

  /// Android names outputs by kind ("bluetooth", "speaker"...); iPhone by port.
  static AudioRoute? _kind(MediaDeviceInfo d) {
    final s = '${d.deviceId} ${d.label}'.toLowerCase();
    if (s.contains('bluetooth') || s.contains('airpods') || s.contains('hfp') || s.contains('a2dp')) return AudioRoute.bluetooth;
    if (s.contains('wired') || s.contains('headphone') || s.contains('headset')) return AudioRoute.wired;
    if (s.contains('speaker')) return AudioRoute.speaker;
    if (s.contains('earpiece') || s.contains('receiver')) return AudioRoute.earpiece;
    return null;
  }

  @override
  Future<Set<AudioRoute>> available() async {
    final found = <AudioRoute>{AudioRoute.speaker};
    if (defaultTargetPlatform == TargetPlatform.iOS) found.add(AudioRoute.earpiece);
    for (final d in await Helper.audiooutputs) {
      final k = _kind(d);
      if (k != null) found.add(k);
    }
    return found;
  }

  @override
  Future<void> select(AudioRoute r, {required bool speakerFirst}) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      // The preference order decides what happens when a device comes and goes.
      await Helper.setSpeakerphoneOn(r == AudioRoute.speaker || (speakerFirst && r != AudioRoute.earpiece));
      await Helper.selectAudioOutput(switch (r) {
        AudioRoute.bluetooth => 'bluetooth',
        AudioRoute.wired => 'wired-headset',
        AudioRoute.speaker => 'speaker',
        AudioRoute.earpiece => 'earpiece',
      });
    } else {
      await Helper.setSpeakerphoneOn(r == AudioRoute.speaker);
      if (r == AudioRoute.bluetooth || r == AudioRoute.wired) {
        for (final d in await Helper.audiooutputs) {
          if (_kind(d) == r) return Helper.selectAudioOutput(d.deviceId);
        }
      }
    }
  }
}
