import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../agent/agent.dart';
import '../agent/tasks.dart';
import '../agent/tools.dart';
import '../calls/call_manager.dart';
import '../calls/group_call.dart';
import '../config.dart';
import '../l10n.dart';
import 'api.dart';
import 'backup.dart';
import 'bg_sync.dart';
import 'db.dart';
import 'e2e.dart';
import 'find_server.dart';
import 'notify.dart';
import 'prefs.dart';
import 'push.dart';
import 'sounds.dart';
import 'sync.dart';
import '../widgets/companion.dart';
import '../widgets/mascot_voice.dart';
import '../widgets/profile_photo.dart';

/// Everything a signed-in user needs, created once after login.
class AppServices {
  final AppDb db;
  final Api api;
  final SyncEngine sync;
  final CallManager calls;
  final String myId;
  final String myName;
  final String myPhone;
  late final AgentController agent = AgentController(api, AgentTools(db, sync, calls, myId));
  late final AgentTasks tasks = AgentTasks(db, agent);
  late final ServerFollower follower = ServerFollower(sync);
  VoidCallback? _quiet; // stops following calls with sounds
  late final GroupCallManager groupCalls = GroupCallManager(sync, db, calls);
  AppServices(this.db, this.api, this.sync, this.calls, this.myId, this.myName, this.myPhone);

  Future<void> close() async {
    BgSync.unregisterApp();
    Notify.onReply = null;
    Notify.onRead = null;
    tasks.stop();
    follower.stop();
    await calls.dispose();
    _quiet?.call();
    await groupCalls.dispose();
    await sync.stop();
    await db.close();
  }
}

/// Small device settings (not secret, but kept with the session).
class AppPrefs {
  static const _storage = FlutterSecureStorage();
  static final themeMode = ValueNotifier(ThemeMode.system);

  /// AI agent: "private" keeps everything on the phone; "smart" may send
  /// the chats the agent needs to the server's online AI (only after the
  /// user opts in).
  static final agentMode = ValueNotifier('private');

  /// Name of that online AI as the server reports it ("Google Gemini" ...).
  static final agentAI = ValueNotifier('online AI');

  static Future<void> load() async {
    await Config.load();
    await L10n.load();
    final t = await _storage.read(key: 'naaksu.prefs.theme');
    themeMode.value = ThemeMode.values.firstWhere((m) => m.name == t, orElse: () => ThemeMode.system);
    agentMode.value = await _storage.read(key: 'naaksu.${Config.profile}.agentMode') ?? 'private';
    CallManager.noiseSuppression = await _storage.read(key: 'naaksu.prefs.noise') != 'off';
    await NotifyPrefs.load();
    await Prefs.load();
    await MascotVoice.load();
    await MascotHub.load();
  }

  static Future<void> setTheme(ThemeMode m) async {
    themeMode.value = m;
    await _storage.write(key: 'naaksu.prefs.theme', value: m.name);
  }

  /// Settings → Calls: background noise suppression, from the next call on.
  static Future<void> setNoiseSuppression(bool on) async {
    CallManager.noiseSuppression = on;
    await _storage.write(key: 'naaksu.prefs.noise', value: on ? 'on' : 'off');
  }

  static Future<void> setAgentMode(String m) async {
    agentMode.value = m;
    await _storage.write(key: 'naaksu.${Config.profile}.agentMode', value: m);
  }
}

class SessionStore {
  static const _storage = FlutterSecureStorage();
  static String get _prefix => 'naaksu.${Config.profile}';

  static Future<Map<String, String>?> load() async {
    final token = await _storage.read(key: '$_prefix.token');
    final id = await _storage.read(key: '$_prefix.id');
    if (token == null || id == null) return null;
    return {
      'token': token,
      'id': id,
      'name': await _storage.read(key: '$_prefix.name') ?? '',
      'phone': await _storage.read(key: '$_prefix.phone') ?? '',
    };
  }

  static Future<void> save({required String token, required RemoteUser user}) async {
    await _storage.write(key: '$_prefix.token', value: token);
    await _storage.write(key: '$_prefix.id', value: user.id);
    await _storage.write(key: '$_prefix.name', value: user.name);
    await _storage.write(key: '$_prefix.phone', value: user.handle); // phone, or email
  }

  /// Signs out, remembering who it was: one device keeps one account, and
  /// the welcome screen offers to come back to it.
  static Future<void> clear() async {
    final id = await _storage.read(key: '$_prefix.id');
    if (id != null) {
      await _storage.write(key: '$_prefix.last.id', value: id);
      await _storage.write(key: '$_prefix.last.name', value: await _storage.read(key: '$_prefix.name') ?? '');
      await _storage.write(key: '$_prefix.last.handle', value: await _storage.read(key: '$_prefix.phone') ?? '');
    }
    for (final k in ['token', 'id', 'name', 'phone']) {
      await _storage.delete(key: '$_prefix.$k');
    }
  }

  /// The account this device was signed in to: id, name, handle (phone or email).
  static Future<Map<String, String>?> last() async {
    final id = await _storage.read(key: '$_prefix.last.id');
    final handle = await _storage.read(key: '$_prefix.last.handle');
    if (id == null || handle == null || handle.isEmpty) return null;
    return {'id': id, 'name': await _storage.read(key: '$_prefix.last.name') ?? '', 'handle': handle};
  }

  /// After the account is deleted: the device is free for a new one.
  static Future<void> forgetLast() async {
    for (final k in ['id', 'name', 'handle']) {
      await _storage.delete(key: '$_prefix.last.$k');
    }
  }

  /// Each account has its own database on this device.
  static AppDb openDb(String userId) => AppDb('naaksu_${Config.profile}_$userId');

  static AppServices open(Map<String, String> s) {
    final db = openDb(s['id']!);
    final api = Api()..token = s['token'];
    PhotoCache.api = api;
    PhotoCache.db = db;
    final sync = SyncEngine(db: db, api: api, e2e: E2E(db, api), myId: s['id']!, token: s['token']!);
    // A background fetch (woken by a push) may be running: it finishes first,
    // so that only one connection decrypts.
    BgSync.waitForBackground().then((_) => sync.start());
    _wireNotifications(db, sync, s['name'] ?? '');
    Push.register(api, onWake: sync.kick); // wake-ups and ringing when the app is closed
    BackupService(db, api, s['id']!).autoRun(); // daily, if turned on
    final services = AppServices(db, api, sync, CallManager(sync, db), s['id']!, s['name']!, s['phone']!);
    services.groupCalls; // listens for group call invites from the start
    services._quiet = Sounds.follow(services.calls.call, services.groupCalls.state);
    services.tasks.start();
    services.follower.start(); // a server at home moves with the WiFi
    return services;
  }
}

/// Notifications while the app runs (in front, or in the background with its
/// connection still open), and the work background isolates hand over.
void _wireNotifications(AppDb db, SyncEngine sync, String myName) {
  Notify.init();
  Notify.myName = myName;
  sync.onIncoming = (chatIds) async {
    final inFront = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    // In front on the chat list, the list itself shows it (like WhatsApp).
    final onList = inFront && sync.activeChat == null;
    if (!onList) await Notify.showChats(db, chatIds);
    if (!onList && Notify.hasSound) return;
    for (final c in chatIds) {
      if (await Notify.audible(db, c)) return Sounds.play('message');
    }
  };
  sync.onSeen = (chatId) async {
    if (NotifyPrefs.tones.value && await Notify.audible(db, chatId)) await Sounds.play('received');
  };
  sync.onSent = () {
    if (NotifyPrefs.tones.value) Sounds.play('sent');
  };
  Notify.onReply = (chatId, text) async {
    await sync.sendText(chatId, text);
    await sync.markRead(chatId);
    await Notify.cancelChat(chatId);
  };
  Notify.onRead = (chatId) async {
    await sync.markRead(chatId);
    await Notify.cancelChat(chatId);
  };
  BgSync.registerApp((m) {
    switch (m) {
      case ['reply', final String chat, final String text]:
        Notify.onReply!(chat, text);
      case ['read', final String chat]:
        Notify.onRead!(chat);
      default:
        sync.kick();
    }
  });
}

/// Makes [AppServices] reachable from any widget below it.
class Services extends InheritedWidget {
  final AppServices services;
  const Services({super.key, required this.services, required super.child});

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Services>()!.services;

  @override
  bool updateShouldNotify(Services old) => old.services != services;
}
