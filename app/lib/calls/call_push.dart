import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/api.dart';
import '../data/session.dart';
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

  static Future<void> handle(Map<String, dynamic> data, {Ringer? ringer}) async {
    final type = data['type'];
    if (type != 'call' && type != 'call_end') return;
    final session = await SessionStore.load();
    if (session == null) return;
    final api = Api()..token = session['token'];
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
      // Also when we never rang: the phone was off or without internet.
      await r.stop(now.call.id);
      await r.missed(now.call);
      return;
    }
    if (type == 'call') {
      _actions ??= r.actions.listen((e) {
        if (e.$1 == RingAction.decline) _decline(e.$2.id);
      });
      await r.ring(now.call);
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
