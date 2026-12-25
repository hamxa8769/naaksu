import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Message;
import 'package:flutter_local_notifications/flutter_local_notifications.dart' as ln show Message;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:timezone/timezone.dart' as tz;

import '../l10n.dart';
import 'bg_sync.dart';
import 'db.dart';
import 'db_chats.dart';
import 'db_social.dart';

/// Settings → Notifications.
class NotifyPrefs {
  static const _storage = FlutterSecureStorage();
  static final preview = ValueNotifier(true); // show the message text
  static final sound = ValueNotifier(true); // chats
  static final groupSound = ValueNotifier(true);
  static final groups = ValueNotifier(true); // notify for groups at all
  static final tones = ValueNotifier(true); // sent and received, in the open chat
  static final ownRing = ValueNotifier(true); // Naaksu's ringtone; off: the phone's

  static const _keys = {'preview': 'naaksu.prefs.notify.preview', 'sound': 'naaksu.prefs.notify.sound', 'groupSound': 'naaksu.prefs.notify.groupSound', 'groups': 'naaksu.prefs.notify.groups', 'tones': 'naaksu.prefs.notify.tones', 'ownRing': 'naaksu.prefs.notify.ownRing'};
  static Map<String, ValueNotifier<bool>> get _all => {'preview': preview, 'sound': sound, 'groupSound': groupSound, 'groups': groups, 'tones': tones, 'ownRing': ownRing};

  static Future<void> load() async {
    for (final e in _all.entries) {
      try {
        e.value.value = await _storage.read(key: _keys[e.key]!) != 'off';
      } catch (_) {}
    }
  }

  static Future<void> set(ValueNotifier<bool> which, bool on) async {
    which.value = on;
    final name = _all.entries.firstWhere((e) => identical(e.value, which)).key;
    try {
      await _storage.write(key: _keys[name]!, value: on ? 'on' : 'off');
    } catch (_) {} // still applies for now
  }
}

/// Message notifications, written on the phone itself: the push only says
/// "wake up"; the app fetches and decrypts the messages and shows
/// "Ali: salam". Muted, locked and turned-off chats are respected here.
class Notify {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// A notification was tapped: the chat to open.
  static final taps = StreamController<String>.broadcast();

  /// The chat whose notification started the app, if one did.
  static String? launchedFor;

  /// Set by the running app; a background isolate leaves them null.
  static Future<void> Function(String chatId, String text)? onReply;
  static Future<void> Function(String chatId)? onRead;

  /// My name, to notice "@name" in muted groups.
  static String myName = '';

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.windows);

  static bool get onComputer =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux);

  /// Whether a notification brings its own sound; elsewhere the app plays it.
  static bool get hasSound => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static const _tone = RawResourceAndroidNotificationSound('naaksu_message');

  static int idFor(String chatId) => (chatId.hashCode & 0x3fffffff) + 1000;
  static const _summaryId = 7, _testId = 8;
  static const _group = 'naaksu.messages';

  static Future<void> init() async {
    if (_ready || !supported) return;
    _ready = true;
    try {
      await _p.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_naaksu'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
          windows: WindowsInitializationSettings(appName: 'Naaksu', appUserModelId: 'Naaksu.Desktop', guid: '6f1c2b0e-4a8d-4f3e-9b57-2c1e8d7a9f41'),
        ),
        onDidReceiveNotificationResponse: _onResponse,
        onDidReceiveBackgroundNotificationResponse: onNotificationAction,
      );
      // Android fixes a channel's sound when it is made: these had none of ours.
      final android = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      for (final old in const ['chats', 'groups']) {
        await android?.deleteNotificationChannel(channelId: old);
      }
      final launch = await _p.getNotificationAppLaunchDetails();
      final first = (launch?.didNotificationLaunchApp ?? false) ? launch!.notificationResponse?.payload : null;
      if (first != null && first.isNotEmpty) {
        launchedFor = first; // for a home screen not built yet
        taps.add(first); // for one already listening
      }
    } catch (e) {
      debugPrint('notifications off: $e');
    }
  }

  static Future<void> _onResponse(NotificationResponse r) async {
    final chatId = r.payload;
    if (chatId == null || chatId.isEmpty) return;
    switch (r.actionId) {
      case 'reply':
        final text = (r.input ?? '').trim();
        if (text.isEmpty) return;
        if (onReply != null) {
          await onReply!(chatId, text);
        } else {
          await BgSync.reply(chatId, text);
        }
      case 'read':
        if (onRead != null) {
          await onRead!(chatId);
        } else {
          await BgSync.markRead(chatId);
        }
        await cancelChat(chatId);
      default:
        taps.add(chatId);
    }
  }

  static Future<void> cancelChat(String chatId) async {
    if (!_ready) return;
    try {
      await _p.cancel(id: idFor(chatId));
    } catch (_) {}
  }

  /// Shows (or updates) the notification of each chat from what is unread
  /// in it now. [alert]: make a sound for this one (false when only tidying).
  static Future<void> showChats(AppDb db, Iterable<String> chatIds, {bool alert = true}) async {
    if (!_ready) return;
    for (final id in chatIds) {
      try {
        await _showChat(db, id, alert: alert);
      } catch (e) {
        debugPrint('notify $id: $e');
      }
    }
  }

  /// Whether a new message in this chat may make a sound.
  static Future<bool> audible(AppDb db, String chatId) async {
    final chat = await db.chat(chatId);
    if (chat == null || isMutedNow(chat)) return false;
    return SocialDb.isGroupId(chatId) ? NotifyPrefs.groups.value && NotifyPrefs.groupSound.value : NotifyPrefs.sound.value;
  }

  /// Settings → "Check the sound". False: the phone blocks our notifications.
  static Future<bool> test() async {
    if (!_ready) return true;
    try {
      final android = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (await android?.areNotificationsEnabled() == false) return false;
      await _p.show(
        id: _testId,
        title: 'Naaksu',
        body: tr('Naye message par aisi awaaz aayegi', 'This is how a new message sounds'),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails('chats_v2', tr('Messages', 'Messages'),
              importance: Importance.high, priority: Priority.high, sound: _tone, color: const Color(0xFFE63946), timeoutAfter: 8000),
          iOS: const DarwinNotificationDetails(presentSound: true),
          windows: WindowsNotificationDetails(audio: WindowsNotificationAudio.silent()),
        ),
      );
    } catch (e) {
      debugPrint('test notification: $e');
    }
    return true;
  }

  static Future<void> _showChat(AppDb db, String chatId, {required bool alert}) async {
    final chat = await db.chat(chatId);
    final group = SocialDb.isGroupId(chatId);
    if (chat == null) return;
    final unread = await db.unreadForNotification(chatId);
    if (unread.isEmpty) return cancelChat(chatId);
    // Muted, or group notifications off: still told when someone @mentions me.
    final mentioned = group && myName.isNotEmpty && unread.any((m) => m.body.toLowerCase().contains('@${myName.toLowerCase()}'));
    if ((isMutedNow(chat) || (group && !NotifyPrefs.groups.value)) && !mentioned) return;

    final contacts = {for (final c in await db.allContacts()) c.id: c};
    String nameOf(String? id) {
      final c = contacts[id];
      return (c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? '');
    }

    final title = group ? ((await db.group(chatId))?.name ?? 'Group') : nameOf(chatId);
    final n = unread.length;
    final hidden = chat.locked || !NotifyPrefs.preview.value;
    final quietText = n == 1 ? tr('1 naya message', '1 new message') : tr('$n naye messages', '$n new messages');
    String line(Message m) => AppDb.previewOf(m);

    final sound = group ? NotifyPrefs.groupSound.value : NotifyPrefs.sound.value;
    final channel = '${group ? 'groups' : 'chats'}${sound ? '_v2' : '_quiet'}';
    final channelName = group
        ? (sound ? tr('Group messages', 'Group messages') : tr('Group messages (be-awaaz)', 'Group messages (silent)'))
        : (sound ? tr('Messages', 'Messages') : tr('Messages (be-awaaz)', 'Messages (silent)'));
    final me = Person(name: tr('Aap', 'You'), key: 'me');

    final style = hidden
        ? null
        : MessagingStyleInformation(
            me,
            conversationTitle: group ? title : null,
            groupConversation: group,
            messages: [
              for (final m in unread)
                ln.Message(line(m), DateTime.fromMillisecondsSinceEpoch(m.ts),
                    Person(name: group ? nameOf(m.senderId) : title, key: group ? m.senderId : chatId)),
            ],
          );

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        channelName,
        channelDescription: tr('Naye messages', 'New messages'),
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.message,
        playSound: sound,
        sound: sound ? _tone : null,
        silent: !alert,
        onlyAlertOnce: !alert,
        color: const Color(0xFFE63946),
        groupKey: _group,
        when: unread.last.ts,
        styleInformation: style,
        number: n,
        actions: chat.locked
            ? null
            : [
                AndroidNotificationAction('reply', tr('Jawab', 'Reply'),
                    inputs: [AndroidNotificationActionInput(label: tr('Message', 'Message'))], allowGeneratedReplies: true, semanticAction: SemanticAction.reply),
                AndroidNotificationAction('read', tr('Parh liya', 'Mark as read'), semanticAction: SemanticAction.markAsRead),
              ],
      ),
      iOS: DarwinNotificationDetails(presentSound: sound && alert, threadIdentifier: chatId),
      windows: WindowsNotificationDetails(audio: WindowsNotificationAudio.silent()), // the app plays it
    );
    final body = hidden ? quietText : (group ? '${nameOf(unread.last.senderId)}: ${line(unread.last)}' : line(unread.last));
    await _p.show(id: idFor(chatId), title: chat.locked ? 'Naaksu' : title, body: body, notificationDetails: details, payload: chat.locked ? '' : chatId);

    // Several chats: Android bundles them under one "Naaksu" summary.
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _p.show(
        id: _summaryId,
        title: 'Naaksu',
        body: tr('Naye messages', 'New messages'),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(channel, channelName,
              playSound: sound, sound: sound ? _tone : null, groupKey: _group, setAsGroupSummary: true, silent: true, color: const Color(0xFFE63946), importance: Importance.high),
        ),
      );
    }
  }

  // ---- the agent's tasks ----

  /// What a tap on one of these opens.
  static const agentPayload = 'naaksu:agent';

  static NotificationDetails get _taskDetails => NotificationDetails(
        android: AndroidNotificationDetails('agent', tr('Agent ke kaam aur yaad-dihaniyan', 'Agent tasks and reminders'),
            importance: Importance.high, priority: Priority.high, category: AndroidNotificationCategory.reminder, color: const Color(0xFFE63946)),
        iOS: const DarwinNotificationDetails(),
        windows: const WindowsNotificationDetails(),
      );

  static Future<void> showTask(String id, String title, String body) async {
    if (!_ready) return;
    try {
      await _p.show(id: idFor('task:$id'), title: title, body: body, notificationDetails: _taskDetails, payload: agentPayload);
    } catch (e) {
      debugPrint('task notification: $e');
    }
  }

  /// Hands a reminder to the phone, which shows it even if the app is
  /// closed. False where the system cannot (then the open app shows it).
  static Future<bool> scheduleTask(String id, String title, String body, DateTime at, {String repeat = 'none'}) async {
    if (!_ready || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) return false;
    try {
      await _p.zonedSchedule(
        id: idFor('task:$id'),
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: _taskDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, // no "exact alarm" permission needed
        matchDateTimeComponents: switch (repeat) { 'daily' => DateTimeComponents.time, 'weekly' => DateTimeComponents.dayOfWeekAndTime, _ => null },
        payload: agentPayload,
      );
      return true;
    } catch (e) {
      debugPrint('schedule task: $e');
      return false;
    }
  }

  static Future<void> cancelTask(String id) => cancelChat('task:$id');

  static bool isMutedNow(Chat c) => c.mutedUntil > DateTime.now().millisecondsSinceEpoch;
}

/// A notification button pressed while the app was not running.
@pragma('vm:entry-point')
Future<void> onNotificationAction(NotificationResponse r) async {
  final chatId = r.payload;
  if (chatId == null || chatId.isEmpty) return;
  switch (r.actionId) {
    case 'reply':
      final text = (r.input ?? '').trim();
      if (text.isNotEmpty) await BgSync.reply(chatId, text);
    case 'read':
      await BgSync.markRead(chatId);
  }
}
