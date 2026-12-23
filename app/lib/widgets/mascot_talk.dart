import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import '../data/api.dart';
import '../l10n.dart';
import 'mascot_voice.dart';

enum TalkState { off, listening, thinking, speaking }

/// Talking with the mascot, hands free: he listens until you stop speaking,
/// sends what you said to the server (which asks Gemini), says the answer in
/// his voice, and listens again. It ends when you stop it, or when nobody
/// speaks for a few seconds.
class MascotTalk {
  final Api api;
  final String Function() topic; // the screen the person is on
  MascotTalk(this.api, this.topic);

  final state = ValueNotifier(TalkState.off);
  final line = ValueNotifier(''); // what the bubble shows
  final level = ValueNotifier(0.0); // microphone loudness, 0 to 1
  final _history = <Map<String, String>>[];
  AudioRecorder? _rec;
  StreamSubscription<Uint8List>? _mic;
  AudioPlayer? _player;
  int _run = 0; // a new start or a stop ends the loop that was running

  static const _rate = 16000;

  bool get active => state.value != TalkState.off;

  Future<void> start() async {
    final run = ++_run;
    _rec ??= AudioRecorder();
    if (!await _rec!.hasPermission()) {
      line.value = tr('Mic ki ijazat nahi mili. Settings mein Naaksu ko microphone ki ijazat dein.', 'No microphone permission. Allow Naaksu to use the microphone in Settings.');
      return;
    }
    await MascotVoice.stop();
    var quiet = 0;
    while (run == _run) {
      final said = await _listen(run);
      if (run != _run) return;
      if (said == null) {
        // Nobody spoke: once is fine (he asks), twice ends the conversation.
        if (++quiet >= 2) break;
        line.value = tr('Kuch suna nahi... phir se boliye?', 'I didn\'t catch that... say it again?');
        continue;
      }
      quiet = 0;
      if (!await _answer(run, said)) break;
    }
    if (run == _run) await stop(silent: true);
  }

  Future<void> stop({bool silent = false}) async {
    _run++;
    await _mic?.cancel();
    _mic = null;
    try {
      if (await _rec?.isRecording() ?? false) await _rec!.stop();
    } catch (_) {}
    try {
      await _player?.stop();
    } catch (_) {}
    level.value = 0;
    state.value = TalkState.off;
    if (!silent) line.value = '';
  }

  /// Records until the person has spoken and then gone quiet. Null when
  /// they said nothing.
  Future<Uint8List?> _listen(int run) async {
    state.value = TalkState.listening;
    if (line.value.isEmpty || _history.isEmpty) line.value = tr('Boliye, main sun raha hoon...', 'Go on, I\'m listening...');
    final pcm = BytesBuilder(copy: false);
    final done = Completer<bool>();
    var spoke = false;
    var silentMs = 0, totalMs = 0;
    final stream = await _rec!.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: _rate, numChannels: 1));
    _mic = stream.listen((chunk) {
      pcm.add(chunk);
      final ms = chunk.length ~/ 2 * 1000 ~/ _rate;
      totalMs += ms;
      final loud = _loudness(chunk);
      level.value = min(1, loud * 6);
      if (loud > 0.04) {
        spoke = true;
        silentMs = 0;
      } else {
        silentMs += ms;
      }
      if ((spoke && silentMs > 1300) || totalMs > 15000 || (!spoke && totalMs > 7000)) {
        if (!done.isCompleted) done.complete(spoke);
      }
    }, onError: (Object e) {
      if (!done.isCompleted) done.complete(false);
    });
    final ok = await done.future;
    await _mic?.cancel();
    _mic = null;
    try {
      await _rec!.stop();
    } catch (_) {}
    level.value = 0;
    if (run != _run || !ok) return null;
    return _wav(pcm.takeBytes());
  }

  /// Sends what was said, then says the answer. False when the
  /// conversation should end (an error that will not go away by itself).
  Future<bool> _answer(int run, Uint8List wav) async {
    state.value = TalkState.thinking;
    line.value = tr('Hmm, soch raha hoon...', 'Hmm, let me think...');
    final lang = L10n.lang.value == Lang.en ? 'en' : 'ur';
    Map<String, dynamic> r;
    try {
      r = await api.mascotTalk(audio: base64Encode(wav), mime: 'audio/wav', lang: lang, topic: topic(), history: _history);
    } on ApiException catch (e) {
      if (run == _run) line.value = e.message;
      return false;
    } catch (_) {
      if (run == _run) line.value = tr('Server se baat nahi ho saki. Internet ya server check karein.', 'Could not reach the server. Check the internet or the server.');
      return false;
    }
    if (run != _run) return false;
    final heard = (r['heard'] as String? ?? '').trim();
    final reply = (r['reply'] as String? ?? '').trim();
    if (heard.isNotEmpty) _history.add({'role': 'user', 'text': heard});
    _history.add({'role': 'model', 'text': reply});
    while (_history.length > 10) {
      _history.removeAt(0);
    }
    line.value = reply;
    final audio = r['audio'] as String?;
    if (audio == null || audio.isEmpty || !MascotVoice.enabled.value) {
      // No voice: give them time to read it.
      state.value = TalkState.speaking;
      await Future<void>.delayed(Duration(milliseconds: 1500 + reply.length * 45));
      return run == _run;
    }
    state.value = TalkState.speaking;
    try {
      final p = _player ??= AudioPlayer();
      final finished = Completer<void>();
      final sub = p.onPlayerComplete.listen((_) {
        if (!finished.isCompleted) finished.complete();
      });
      await p.play(BytesSource(base64Decode(audio), mimeType: r['mime'] as String? ?? 'audio/wav'));
      await finished.future.timeout(const Duration(seconds: 60), onTimeout: () {});
      await sub.cancel();
    } catch (e) {
      debugPrint('mascot talk: $e');
      await Future<void>.delayed(Duration(milliseconds: 1500 + reply.length * 45));
    }
    return run == _run;
  }

  /// Loudness of 16-bit little-endian samples, 0 to 1 (root mean square).
  static double _loudness(Uint8List b) {
    final d = ByteData.sublistView(b);
    var sum = 0.0;
    final n = b.length ~/ 2;
    if (n == 0) return 0;
    for (var i = 0; i < n; i++) {
      final s = d.getInt16(i * 2, Endian.little) / 32768;
      sum += s * s;
    }
    return sqrt(sum / n);
  }

  /// 16-bit mono PCM wrapped as a WAV file.
  static Uint8List _wav(Uint8List pcm) {
    final h = ByteData(44);
    void ascii(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        h.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    h.setUint32(4, 36 + pcm.length, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    h.setUint32(16, 16, Endian.little);
    h.setUint16(20, 1, Endian.little); // PCM
    h.setUint16(22, 1, Endian.little); // mono
    h.setUint32(24, _rate, Endian.little);
    h.setUint32(28, _rate * 2, Endian.little);
    h.setUint16(32, 2, Endian.little);
    h.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    h.setUint32(40, pcm.length, Endian.little);
    return (BytesBuilder(copy: false)
          ..add(h.buffer.asUint8List())
          ..add(pcm))
        .takeBytes();
  }

  void dispose() {
    stop(silent: true);
    _rec?.dispose();
    _player?.dispose();
  }
}
