import 'package:material_ui/material_ui.dart';

import '../data/prefs.dart';
import '../l10n.dart';
import '../theme.dart';
import 'chat_lock.dart';
import 'logo.dart';

/// Settings → Privacy → App lock: after the chosen time in the background,
/// the app asks for the fingerprint, face or device PIN. Calls are drawn
/// above this, so a call can still be answered.
class AppLockGate extends StatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late bool _locked = Prefs.appLock.value >= 0;
  DateTime? _leftAt;
  bool _asking = false;
  DateTime _unlockedAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The fingerprint prompt itself sends the app to the background for a
    // moment: that must not lock it again.
    if (_asking || DateTime.now().difference(_unlockedAt) < const Duration(seconds: 2)) return;
    final secs = Prefs.appLock.value;
    if (secs < 0) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _leftAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      if (left != null && DateTime.now().difference(left).inSeconds >= secs && !_locked) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_asking) return;
    _asking = true;
    final ok = await ChatLock.unlock();
    _asking = false;
    if (ok && mounted) {
      _unlockedAt = DateTime.now();
      setState(() => _locked = false);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        // Kept alive underneath, so chats and calls keep running.
        Offstage(offstage: _locked, child: TickerMode(enabled: !_locked, child: widget.child)),
        if (_locked)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: SafeArea(
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const NaaksuLogo(size: 88),
                    const SizedBox(height: 20),
                    Text(tr('Naaksu locked hai', 'Naaksu is locked'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text(tr('Kholne ke liye fingerprint ya PIN', 'Use your fingerprint or PIN to open'), style: TextStyle(color: Theme.of(context).hintColor)),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Brand.crimson),
                      onPressed: _unlock,
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: Text(tr('Kholein', 'Unlock')),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
}
