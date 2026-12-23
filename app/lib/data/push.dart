import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../calls/call_push.dart';
import 'api.dart';
import 'bg_sync.dart';

/// Android starts this in the background when a push arrives while the app is
/// closed, so a call can ring.
@pragma('vm:entry-point')
Future<void> onBackgroundPush(RemoteMessage m) async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  if (m.data['type'] == 'message') return BgSync.fetch(); // fetch, decrypt, notify
  await CallPush.handle(m.data);
}

/// Push notifications (Firebase Cloud Messaging; APNs on iPhone).
///
/// The server sends only a wake-up ("there are messages", or "there is a
/// call"). On Android the app then fetches and decrypts the messages itself
/// and writes the notification; the push never carries any of it.
/// Without google-services.json (or on web/desktop) this does nothing.
class Push {
  static bool _firebaseReady = false;
  static StreamSubscription<String>? _refresh;
  static StreamSubscription<RemoteMessage>? _foreground;
  static String? _token;

  static bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static String get _platform => defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  /// Asks for permission (Android 13+), gets the device token and tells the
  /// server. Safe to call on every app start. [onWake] runs when a push arrives
  /// while the app is open: normally the connection already told us, but it may
  /// have died unnoticed.
  static Future<void> register(Api api, {VoidCallback? onWake}) async {
    if (!_supported) return;
    try {
      if (!_firebaseReady) {
        await Firebase.initializeApp();
        _firebaseReady = true;
        FirebaseMessaging.onBackgroundMessage(onBackgroundPush);
      }
      await _foreground?.cancel();
      _foreground = FirebaseMessaging.onMessage.listen((_) => onWake?.call());
      final fm = FirebaseMessaging.instance;
      final perm = await fm.requestPermission(alert: true, badge: true, sound: true);
      if (perm.authorizationStatus == AuthorizationStatus.denied) return;
      // The token API is deprecated in favour of FID registration, but it is
      // what the server's FCM v1 "token" target uses and it still works.
      // ignore: deprecated_member_use
      final token = await fm.getToken();
      if (token != null) {
        _token = token;
        await api.registerPush(token, platform: _platform);
      }
      await _refresh?.cancel();
      // ignore: deprecated_member_use
      _refresh = fm.onTokenRefresh.listen((t) {
        _token = t;
        api.registerPush(t, platform: _platform).catchError((_) {});
      });
    } catch (e) {
      debugPrint('push off: $e'); // e.g. no google-services.json in this build
    }
  }

  /// On logout: this device should stop getting notifications for the account.
  static Future<void> unregister(Api api) async {
    if (!_supported || !_firebaseReady) return;
    await _refresh?.cancel();
    _refresh = null;
    await _foreground?.cancel();
    _foreground = null;
    final t = _token;
    _token = null;
    try {
      if (t != null) await api.unregisterPush(t);
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }
}
