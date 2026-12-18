import 'package:material_ui/material_ui.dart';

import 'data/push.dart';
import 'data/session.dart';
import 'screens/call_screen.dart';
import 'screens/home.dart';
import 'screens/onboarding.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
  }

  Future<void> _restore() async {
    await AppPrefs.load();
    final s = await SessionStore.load();
    setState(() {
      _services = s == null ? null : SessionStore.open(s);
      _loading = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back to the app: reconnect at once instead of waiting for backoff.
    if (state == AppLifecycleState.resumed) _services?.sync.kick();
  }

  void _signedIn(Map<String, String> session) =>
      setState(() => _services = SessionStore.open(session));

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
      home = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (services == null) {
      home = OnboardingScreen(onSignedIn: _signedIn);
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
        // Calls show above every screen.
        builder: services == null
            ? null
            : (context, child) => CallOverlay(child: child!),
      ),
    );
    return services == null
        ? themed
        : Services(services: services, child: themed);
  }
}
