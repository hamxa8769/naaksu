import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/notify.dart';
import 'data/prefs.dart';
import 'data/push.dart';
import 'data/session.dart';
import 'screens/call_screen.dart';
import 'screens/group_call_screen.dart';
import 'screens/home.dart';
import 'screens/onboarding.dart';
import 'theme.dart';
import 'widgets/app_lock.dart';
import 'widgets/companion.dart';
import 'widgets/splash.dart';
import 'widgets/update_ui.dart';
import 'data/updater.dart';
import 'l10n.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['LLVC'], await rootBundle.loadString('assets/licenses/llvc.txt'));
  });
  runApp(const NaaksuApp());
}

class NaaksuApp extends StatefulWidget {
  const NaaksuApp({super.key});

  @override
  State<NaaksuApp> createState() => _NaaksuAppState();
}

class _NaaksuAppState extends State<NaaksuApp> with WidgetsBindingObserver {
  AppServices? _services;
  bool _loading = true;
  String? _notice; // why the user was signed out, shown on the welcome screen

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
  }

  Future<void> _restore() async {
    final started = DateTime.now();
    await AppPrefs.load();
    Updater.start(); // in-app updates: is a newer version out?
    final s = await SessionStore.load();
    final services = _services = s == null ? null : _open(s);
    // Opened by accepting a call: show the call, not the chats.
    await services?.calls.resumeAccepted();
    // Let the opening animation play out (about a second), unless a call is waiting.
    final left = const Duration(milliseconds: 1300) - DateTime.now().difference(started);
    if (left > Duration.zero && services?.calls.call.value == null) await Future<void>.delayed(left);
    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// Asked before the app's own pages: during a call, back belongs to the call.
  @override
  Future<bool> didPopRoute() async {
    final s = _services;
    return s != null && CallOverlay.back(s.calls);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back to the app: reconnect at once instead of waiting for backoff.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _services?.sync.setAway(true);
      _services?.sync.setLooking(false);
    }
    // On a computer this is "another window is in front". (On a phone it is
    // only the notification shade, or the other half of a split screen.)
    if (state == AppLifecycleState.inactive && Notify.onComputer) _services?.sync.setLooking(false);
    if (state == AppLifecycleState.resumed) {
      _services?.sync.setAway(false);
      _services?.sync.setLooking(true);
      _services?.sync.kick();
      Updater.resumed();
    }
  }

  void _signedIn(Map<String, String> session) => setState(() {
        _notice = null;
        _services = _open(session);
      });

  AppServices _open(Map<String, String> session) {
    final s = SessionStore.open(session);
    s.sync.revoked.addListener(() {
      if (!s.sync.revoked.value || !identical(s, _services)) return;
      _notice = tr('Aap is phone par log out ho gaye, kyunki ye account kisi aur phone par khul gaya hai. '
          'Agar ye aap ne nahi kiya to foran dobara login karein.', 'You were logged out on this phone because the account was opened on another phone. If that was not you, log in again right away.');
      _signOut();
    });
    return s;
  }

  Future<void> _signOut() async {
    final s = _services;
    setState(() => _services = null);
    if (s != null) await Push.unregister(s.api);
    await s?.close();
    await SessionStore.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    Widget home;
    if (_loading) {
      home = const AppSplash();
    } else if (services == null) {
      home = OnboardingScreen(onSignedIn: _signedIn, notice: _notice);
    } else {
      home = HomeScreen(onSignOut: _signOut);
    }
    // Rebuilt when the theme setting changes.
    final themed = ValueListenableBuilder<ThemeMode>(
      valueListenable: AppPrefs.themeMode,
      builder: (_, mode, _) => MaterialApp(
        title: 'Naaksu',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        home: home,
        navigatorKey: services == null ? null : MascotHub.keyFor(services),
        navigatorObservers: [MascotTopics()],
        // Calls show above every screen.
        builder: (context, child) {
          // Settings → Chats → Font size, on top of the phone's own setting.
          final scaled = ValueListenableBuilder<double>(
            valueListenable: Prefs.fontScale,
            builder: (context, f, _) {
              final mq = MediaQuery.of(context);
              return MediaQuery(data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(1) * f)), child: child!);
            },
          );
          if (services == null) return UpdateGate(child: scaled);
          // Calls show above every screen, the app lock included.
          // The mascot strolls above every screen, below calls and the app lock.
          return UpdateGate(child: CallOverlay(child: GroupCallOverlay(child: AppLockGate(child: MascotCompanion(child: scaled)))));
        },
      ),
    );
    return services == null
        ? themed
        : Services(services: services, child: themed);
  }
}
