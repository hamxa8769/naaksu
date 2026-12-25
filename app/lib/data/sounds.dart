import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../calls/call_manager.dart';
import '../calls/group_call.dart';

/// The app's own sounds while it runs: message tones, ringing on platforms
/// without a system call screen, and what a caller hears. Made by
/// tool/make_sounds.py. (Notifications on a phone carry their own sound.)
class Sounds {
  /// Tests listen here; nothing is played then.
  @visibleForTesting
  static void Function(String what)? probe;

  static AudioPlayer? _shot, _loop;
  static String? _want, _looping;
  static Future<void> _last = Future.value();
  static DateTime _lastShot = DateTime(2000);

  static AudioContext _context({required bool call}) => AudioContext(
        android: AudioContextAndroid(
          contentType: AndroidContentType.sonification,
          // In a call: from wherever the call itself is heard. Otherwise as a
          // notification, so a silenced phone stays silent.
          usageType: call ? AndroidUsageType.voiceCommunicationSignalling : AndroidUsageType.notification,
          audioFocus: AndroidAudioFocus.none, // music goes on
        ),
        iOS: AudioContextIOS(category: call ? AVAudioSessionCategory.playAndRecord : AVAudioSessionCategory.ambient),
      );

  static Future<void> _start(AudioPlayer p, String name, {required bool call}) async {
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
      await p.setAudioContext(_context(call: call));
    }
    await p.play(AssetSource('sounds/$name.mp3'));
  }

  /// Plays a short one. Many messages at once make one sound.
  static Future<void> play(String name) async {
    final now = DateTime.now();
    if (now.difference(_lastShot) < const Duration(milliseconds: 250)) return;
    _lastShot = now;
    if (probe != null) return probe!(name);
    try {
      final p = _shot ??= AudioPlayer();
      await p.stop();
      await _start(p, name, call: false);
    } catch (e) {
      debugPrint('sound $name: $e'); // no speaker, or a browser waiting for a first tap
    }
  }

  /// Repeats [name] until told otherwise; null stops.
  static Future<void> loop(String? name) {
    if (_want == name) return _last;
    _want = name;
    if (probe != null) {
      probe!('loop $name');
      return _last;
    }
    // In order, and only the newest wish counts: a quick answer must not
    // leave the ring behind.
    return _last = _last.then((_) async {
      if (_want == _looping) return;
      try {
        final p = _loop ??= AudioPlayer();
        _looping = _want;
        await p.stop();
        if (_looping != null) {
          await p.setReleaseMode(ReleaseMode.loop);
          await _start(p, _looping!, call: _looping == 'ringback');
        }
      } catch (e) {
        debugPrint('sound loop: $e');
      }
    });
  }

  /// What should be heard for a call in this state.
  static String? forCall(CallInfo? c) => switch (c?.phase) {
        // Android rings through its own call notification.
        CallPhase.ringingIn => !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? null : 'ring',
        CallPhase.ringingOut when c!.ringing => 'ringback',
        _ => null,
      };

  /// Rings, sounds the ringback and the end of calls. Returns how to stop.
  static VoidCallback follow(ValueListenable<CallInfo?> call, ValueListenable<GroupCallState?> group) {
    var before = call.value;
    void update() {
      final c = call.value;
      loop(forCall(c) ?? (group.value?.phase == GroupCallPhase.invited ? 'ring' : null));
      final over = c?.phase == CallPhase.ended && before?.phase != CallPhase.ended;
      if (over && (c!.outgoing || before?.phase == CallPhase.active)) play('ended');
      before = c;
    }

    call.addListener(update);
    group.addListener(update);
    update();
    return () {
      call.removeListener(update);
      group.removeListener(update);
      loop(null);
    };
  }
}
