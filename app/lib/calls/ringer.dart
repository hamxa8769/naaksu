import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import '../data/notify.dart';
import '../l10n.dart';

/// A call as the phone's own call screen knows it.
class RingCall {
  final String id;
  final String peerId;
  final String name;
  final bool video;
  const RingCall({required this.id, required this.peerId, required this.name, required this.video});
}

enum RingAction { accept, decline, hangUp }

/// Rings the phone with the system's call notification (full screen when it is
/// locked), and keeps a running call alive while the app is in the background.
/// On platforms without it this base class does nothing.
class Ringer {
  const Ringer();

  static final Ringer instance =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? AndroidRinger() : const Ringer();

  /// What the user pressed on the notification or the lock screen.
  Stream<(RingAction, RingCall)> get actions => const Stream.empty();

  /// The call the user just accepted from the notification, if that is what
  /// started the app.
  Future<RingCall?> accepted() async => null;

  Future<void> ring(RingCall c) async {}

  /// The call is on (answered here, or outgoing): keeps mic and network alive.
  Future<void> ongoing(RingCall c) async {}
  Future<void> connected(String id) async {}
  Future<void> stop(String id) async {}
  Future<void> missed(RingCall c) async {}

  /// Shows the app above the lock screen, only while a call is on.
  Future<void> overLockScreen(bool on) async {}

  /// Turns the screen off while the phone is held to the ear.
  Future<void> nearEar(bool on) async {}
}

class AndroidRinger extends Ringer {
  static const _window = MethodChannel('naaksu/window');
  static const ringFor = Duration(seconds: 45);

  static CallKitParams _params(RingCall c, {bool outgoing = false}) => CallKitParams(
        id: c.id,
        nameCaller: c.name.isEmpty ? 'Naaksu' : c.name,
        appName: 'Naaksu',
        // Shown under the name while ringing. An ongoing call must not carry it:
        // Android would take it for a number to dial.
        handle: outgoing ? null : (c.video ? 'Video call' : 'Voice call'),
        type: c.video ? 1 : 0,
        duration: ringFor.inMilliseconds,
        extra: {'peer': c.peerId, 'at': DateTime.now().millisecondsSinceEpoch},
        missedCallNotification: const NotificationParams(
          showNotification: true,
          isShowCallback: false,
          subtitle: 'Missed call',
        ),
        callingNotification: NotificationParams(
          showNotification: true,
          isShowCallback: true,
          subtitle: tr('Call jaari hai', 'Call in progress'),
          callbackText: tr('Khatam', 'End'),
        ),
        android: AndroidParams(
          isCustomNotification: false,
          isShowLogo: false,
          ringtonePath: NotifyPrefs.ownRing.value ? 'naaksu_ring' : 'system_ringtone_default',
          backgroundColor: '#1A1B24',
          actionColor: '#E63946',
          textColor: '#FFFFFF',
          incomingCallNotificationChannelName: 'Calls',
          missedCallNotificationChannelName: 'Missed calls',
          isShowFullLockedScreen: true,
          isImportant: true,
          textAccept: tr('Uthayein', 'Answer'),
          textDecline: 'Reject',
        ),
      );

  static RingCall _call(CallKitParams p) => RingCall(
        id: p.id,
        peerId: (p.extra?['peer'] ?? '') as String,
        name: p.nameCaller ?? '',
        video: p.type == 1,
      );

  // One at a time: the plugin works through broadcasts, and a "stop" that
  // overtakes its "ring" would leave the phone ringing.
  static Future<void> _last = Future.value();
  static Future<void> _try(String what, Future<void> Function() f) =>
      _last = _last.then((_) => f()).catchError((Object e) => debugPrint('ringer: $what: $e'));

  static Future<void> _until(Future<bool> Function() done) async {
    for (var i = 0; i < 40 && !await done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  static int _age(CallKitParams p) => DateTime.now().millisecondsSinceEpoch - ((p.extra?['at'] ?? 0) as num).toInt();

  static Future<List<CallKitParams>> _active() async {
    try {
      return await FlutterCallkitIncoming.activeCalls();
    } catch (_) {
      return const [];
    }
  }

  // Shared: the plugin's channel has room for one listener only.
  static final Stream<(RingAction, RingCall)> _events = FlutterCallkitIncoming.onEvent
      .expand<(RingAction, RingCall)>((e) => switch (e) {
        CallEventActionCallAccept(:final callKitParams) => [(RingAction.accept, _call(callKitParams))],
        CallEventActionCallDecline(:final callKitParams) => [(RingAction.decline, _call(callKitParams))],
        CallEventActionCallEnded(:final callKitParams) => [(RingAction.hangUp, _call(callKitParams))],
        _ => const [],
      })
      .asBroadcastStream();

  @override
  Stream<(RingAction, RingCall)> get actions => _events;

  @override
  Future<RingCall?> accepted() async {
    for (final p in await _active()) {
      // An old entry is left behind if the app was killed during a call.
      if (_age(p) > 90000) {
        await stop(p.id);
      } else if (p.isAccepted) {
        return _call(p);
      }
    }
    return null;
  }

  @override
  Future<void> ring(RingCall c) => _try('ring', () async {
        for (final p in await _active()) {
          // Already ringing (push and open app both know), or busy on a call.
          if (p.id == c.id || (p.isAccepted && _age(p) < const Duration(hours: 6).inMilliseconds)) return;
        }
        await FlutterCallkitIncoming.showCallkitIncoming(_params(c));
        await _until(() async => (await _active()).any((p) => p.id == c.id));
      });

  @override
  Future<void> ongoing(RingCall c) => _try('ongoing', () async {
        final known = (await _active()).where((p) => p.id == c.id).firstOrNull;
        if (known?.isAccepted ?? false) return; // accepted on the notification: already running
        if (known != null) await _stop(c.id); // answered inside the app: silence the ring first
        await FlutterCallkitIncoming.startCall(_params(c, outgoing: true));
        await _until(() async => (await _active()).any((p) => p.id == c.id));
      });

  @override
  Future<void> connected(String id) => _try('connected', () => FlutterCallkitIncoming.setCallConnected(id));

  @override
  Future<void> stop(String id) => _try('stop', () => _stop(id));

  /// Ending a call through the plugin reports it back as if the user had
  /// pressed the button, so its events are muted meanwhile.
  static Future<void> _stop(String id) async {
    if (!(await _active()).any((p) => p.id == id)) return;
    await FlutterCallkitIncoming.silenceEvents();
    try {
      await FlutterCallkitIncoming.endCall(id);
      await _until(() async => !(await _active()).any((p) => p.id == id));
    } finally {
      await FlutterCallkitIncoming.unsilenceEvents();
    }
  }

  @override
  Future<void> missed(RingCall c) => _try('missed', () => FlutterCallkitIncoming.showMissCallNotification(_params(c)));

  @override
  Future<void> overLockScreen(bool on) => _try('window', () => _window.invokeMethod('overLockScreen', on));

  bool _nearEar = false;
  @override
  Future<void> nearEar(bool on) async {
    if (on == _nearEar) return;
    _nearEar = on;
    try {
      await _window.invokeMethod('nearEar', on);
    } catch (e) {
      debugPrint('ringer: nearEar: $e');
    }
  }

  /// Android 14+ lets the user turn off full-screen calls on the lock screen.
  static Future<bool> canRingOverLockScreen() async {
    try {
      return await FlutterCallkitIncoming.canUseFullScreenIntent();
    } catch (_) {
      return true;
    }
  }

  static Future<void> askToRingOverLockScreen() =>
      _try('permission', () => FlutterCallkitIncoming.requestFullIntentPermission());
}
