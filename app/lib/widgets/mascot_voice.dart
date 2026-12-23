import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../l10n.dart';

/// The mascot's voice: each line was recorded once with Gemini's speech
/// model (a playful cartoon voice, in Urdu and in English) and ships inside
/// the app, so it plays at signup with no internet and costs nothing per
/// user. Can be turned off; the choice is remembered.
class MascotVoice {
  static final enabled = ValueNotifier(true);
  static final speaking = ValueNotifier(false);
  static const _storage = FlutterSecureStorage();
  static const _key = 'naaksu.prefs.mascotVoice';
  static AudioPlayer? _player;
  static StreamSubscription<void>? _done;

  /// Lines with a recording: `assets/voice/<line>_<ur or en>.mp3`.
  static const lines = {'welcome', 'handle', 'code', 'profile', 'restore', 'error'};

  static Future<void> load() async {
    try {
      enabled.value = await _storage.read(key: _key) != 'off';
    } catch (_) {}
  }

  static Future<void> setEnabled(bool on) async {
    enabled.value = on;
    if (!on) await stop();
    try {
      await _storage.write(key: _key, value: on ? 'on' : 'off');
    } catch (_) {}
  }

  /// Plays [line] in the app's language, stopping whatever was playing.
  static Future<void> say(String line) async {
    if (!enabled.value || !lines.contains(line)) return;
    try {
      final p = _player ??= AudioPlayer();
      _done ??= p.onPlayerComplete.listen((_) => speaking.value = false);
      await p.stop();
      speaking.value = true;
      await p.play(AssetSource('voice/${line}_${L10n.lang.value == Lang.en ? 'en' : 'ur'}.mp3'));
    } catch (e) {
      // No sound on this device, or a browser that waits for a first tap.
      debugPrint('mascot voice: $e');
      speaking.value = false;
    }
  }

  static Future<void> stop() async {
    speaking.value = false;
    try {
      await _player?.stop();
    } catch (_) {}
  }
}
