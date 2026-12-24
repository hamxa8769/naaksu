import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';

/// Magic voice: my voice in a call sounds like a child, a woman, a man, a
/// giant, or a big robot. For fun; only my own screen shows it.
/// It runs on the phone (Android) before the voice is encrypted. 'woman_ai' is
/// a small neural network; a phone too slow for it uses 'woman' by itself.
class VoiceFx {
  static const _ch = MethodChannel('naaksu/media');

  static List<(String, String, String)> get all => [
        ('none', tr('Asli awaaz', 'Normal'), '🙂'),
        ('kid', tr('Bachcha', 'Kid'), '🧒'),
        ('woman_ai', tr('Aurat (AI)', 'Woman (AI)'), '✨'),
        ('girl', tr('Larki', 'Girl'), '👧'),
        ('woman', tr('Aurat', 'Woman'), '👩'),
        ('boy', tr('Larka', 'Boy'), '👦'),
        ('man', tr('Mard', 'Man'), '👨'),
        ('deep', tr('Bhaari', 'Deep'), '🧔'),
        ('robot', tr('Bhaari robot', 'Big robot'), '🤖'),
      ];

  static String label(String id) => all.firstWhere((e) => e.$1 == id, orElse: () => all.first).$2;
  static String emoji(String id) => all.firstWhere((e) => e.$1 == id, orElse: () => all.first).$3;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Applies [id] to the microphone. False if this device cannot.
  static Future<bool> apply(String id) async {
    if (!supported) return id == 'none';
    try {
      return await _ch.invokeMethod<bool>('voiceFx', id) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// True once this phone turned out too slow for the AI voice; the plain
  /// "woman" is speaking instead.
  static Future<bool> aiTooSlow() async {
    if (!supported) return false;
    try {
      return await _ch.invokeMethod<bool>('aiVoiceTooSlow') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Android shows "your screen is being shared" while sharing.
  static Future<void> screenService(bool on) async {
    if (!supported) return;
    try {
      await _ch.invokeMethod('screenShare', on);
    } catch (_) {}
  }
}
