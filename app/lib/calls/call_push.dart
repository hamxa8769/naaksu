import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config.dart';
import '../data/api.dart';
import '../data/prefs.dart';
import '../data/notify.dart';
import '../data/session.dart';
import '../l10n.dart';
import 'ringer.dart';

/// Handles call pushes while the app is closed or in the background.
///
/// Runs in a separate isolate without the chat database or encryption keys.
/// The push itself says only "there is a call"; who it is comes from our own
/// server, over our own connection.
class CallPush {
  static const _storage = FlutterSecureStorage();
  static const _declinedKey = 'naaksu.declinedCall';
  static StreamSubscription<(RingAction, RingCall)>? _actions;

  static Timer? _watch;

  /// "Call over" pushes can get lost: Firebase counts the full-screen call as
  /// the app being open, and hands them to an app that is not running. So the
  /// ringing phone also asks.
  static void _watchRinging(Api api, Ringer r, String id, Duration every) {
    _watch?.cancel();
    _watch = Timer.periodic(every, (t) async {
      if (every * t.tick > AndroidRinger.ringFor) return t.cancel();
      try {
        final now = await api.ringing();
        if (!identical(t, _watch) || !t.isActive) return;
        if (now != null && now.call.id == id && !now.ended) return; // still ringing
        t.cancel();
        if (now != null && now.call.id == id) {
          await r.stop(id);
          await r.missed(now.call);
        }
      } catch (_) {} // no internet for a moment: ask again
    });
  }

  static Future<void> handle(Map<String, dynamic> data, {Ringer? ringer, Api? server, Duration checkEvery = const Duration(seconds: 3)}) async {
    final type = data['type'];
    if (type != 'call' && type != 'call_end') return;
    final session = await SessionStore.load();
    if (session == null) return;
    await Config.load(); // this runs apart from the app
    await L10n.load();
    await NotifyPrefs.load(); // which ringtone
    final api = (server ?? Api())..token = session['token'];
    final r = ringer ?? Ringer.instance;

    final ({RingCall call, bool ended})? now;
    try {
      now = await api.ringing();
    } catch (e) {
      debugPrint('call push: $e');
      return;
    }
    if (now == null) return; // answered or declined meanwhile
    if (now.ended) {
      _watch?.cancel();
      // Also when we never rang: the phone was off or without internet.
      await r.stop(now.call.id);
      await r.missed(now.call);
      return;
    }
    if (type == 'call') {
      await Prefs.load();
      if (Prefs.silenceUnknown.value && !Prefs.knows(now.call.peerId)) return; // stays in the call list
      _actions ??= r.actions.listen((e) {
        if (e.$1 == RingAction.decline) _decline(e.$2.id);
      });
      await r.ring(now.call);
      _watchRinging(api, r, now.call.id, checkEvery);
    }
  }

  static Future<void> _decline(String id) async {
    await rememberDeclined(id);
    final session = await SessionStore.load();
    if (session == null) return;
    try {
      await (Api()..token = session['token']).declineCall(id);
    } catch (e) {
      debugPrint('call push: decline: $e'); // the caller's phone gives up by itself
    }
  }

  /// The encrypted call set-up still waits on the server; the app must not
  /// ring for it again when it is opened a moment later.
  static Future<void> rememberDeclined(String id) => _storage.write(key: _declinedKey, value: id);

  static Future<bool> wasDeclined(String id) async {
    try {
      return await _storage.read(key: _declinedKey) == id;
    } catch (_) {
      return false;
    }
  }
}
