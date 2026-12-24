import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/api.dart';
import '../data/backup.dart';
import '../data/find_server.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/legal_links.dart';
import '../widgets/logo.dart';
import '../widgets/common.dart';
import '../widgets/companion.dart';
import '../widgets/mascot.dart';
import '../widgets/server_dialog.dart';

/// Sign-up / sign-in, WhatsApp style:
/// welcome -> phone number or email -> 6-digit code -> profile (new accounts).
class OnboardingScreen extends StatefulWidget {
  final void Function(Map<String, String> session) onSignedIn;
  final String? notice;
  const OnboardingScreen({super.key, required this.onSignedIn, this.notice});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Step { welcome, handle, code, profile, restore }

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _api = Api();

  /// The account this device was signed in to before (one device, one account).
  Map<String, String>? _last;
  bool _deleting = false; // verifying in order to delete that account
  final _phone = TextEditingController(text: '+92 ');
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _about = TextEditingController(text: _aboutHint());
  static String _aboutHint() => tr('Naaksu par hoon', 'I am on Naaksu');
  _Step _step = _Step.welcome;
  bool _useEmail = false;
  bool _canChoose = true; // false when the server offers only one way
  bool _busy = false;
  String? _error;
  String? _handle; // normalised phone or email the code went to
  String? _devCode;
  int _resendIn = 0;
  Timer? _resendTimer;

  // After the code: kept until the profile is saved.
  String? _token;
  Uint8List? _photo;
  RemoteUser? _user; // returning user, while the restore step shows
  final _backupPassword = TextEditingController();

  @override
  void initState() {
    super.initState();
    L10n.lang.addListener(_languageChanged);
    _askSignInMethods();
    SessionStore.last().then((l) => mounted ? setState(() => _last = l) : null);
    // The mascot reacts to typing and slices deleted letters (never the password).
    _unwatch = [for (final c in [_phone, _email, _code, _name, _about]) MascotSignals.watch(c)];
  }

  late final List<VoidCallback> _unwatch;

  bool _noServer = false; // nothing answers at the server's address

  Future<void> _askSignInMethods() async {
    FindServer.isNaaksu(Config.server, wait: const Duration(seconds: 6)).then((ok) => mounted ? setState(() => _noServer = !ok) : null);
    final m = await _api.signInMethods();
    if (!mounted) return;
    setState(() {
      _canChoose = m.phone == m.email;
      if (!_canChoose) _useEmail = m.email;
    });
  }

  Future<void> _changeServer() async {
    if (!await askServer(context) || !mounted) return;
    setState(() => _error = null);
    await _askSignInMethods();
  }

  void _languageChanged() {
    // The suggested "about" follows the language until the user edits it.
    if (const ['Naaksu par hoon', 'I am on Naaksu'].contains(_about.text)) _about.text = _aboutHint();
    _error = null; // written in the other language
  }

  @override
  void dispose() {
    L10n.lang.removeListener(_languageChanged);
    for (final stop in _unwatch) {
      stop();
    }
    MascotSignals.pointer.value = null;
    _resendTimer?.cancel();
    for (final c in [_phone, _email, _code, _name, _about, _backupPassword]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setError(String? e) => setState(() => _error = e);

  Future<T?> _run<T>(Future<T> Function() fn) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      return await fn();
    } on ApiException catch (e) {
      _setError(e.message);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------- steps ----------------

  Future<void> _requestCode() async {
    final raw = _useEmail ? _email.text.trim() : _phone.text.replaceAll(RegExp(r'[\s\-()]'), '');
    if (raw.isEmpty || (!_useEmail && raw.length < 9)) {
      return _setError(_useEmail
          ? tr('Email likhein', 'Enter your email')
          : tr('Pura number likhein, country code ke saath', 'Enter the full number with the country code'));
    }
    // One device, one account: another number needs the old account deleted first.
    final last = _last;
    if (last != null && _plain(raw) != _plain(last['handle']!)) {
      return _setError(tr(
          'Is device par ${last['name']!.isEmpty ? last['handle'] : last['name']} ka account hai. Usi mein wapas aayein, ya pehle usay mita dein (pichhli screen par).',
          'This device belongs to ${last['name']!.isEmpty ? last['handle'] : last['name']}\'s account. Sign back in to it, or delete it first (previous screen).'));
    }
    final r = await _run(() => _api.requestOtp(raw));
    if (r == null) return;
    setState(() {
      _handle = r.handle;
      _devCode = r.devCode;
      _code.clear();
      _step = _Step.code;
    });
    _startResendTimer(r.resendIn);
  }

  void _startResendTimer(int seconds) {
    _resendTimer?.cancel();
    setState(() => _resendIn = seconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _resend() async {
    final r = await _run(() => _api.requestOtp(_handle!));
    if (r == null) return;
    setState(() => _devCode = r.devCode);
    _startResendTimer(r.resendIn);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Naya code bhej diya', 'New code sent')), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _verify() async {
    if (_code.text.length != 6 || _busy) return;
    (String, RemoteUser, bool)? r;
    try {
      r = await _run(() => _api.verify(_handle!, _code.text));
    } on PinNeeded catch (p) {
      if (mounted) setState(() => _busy = false);
      r = await _pinStep(p);
    }
    if (r == null) return;
    final (token, user, isNew) = r;
    _token = token;
    if (_deleting) return _deleteThenStartOver(token);
    if (isNew || user.name.isEmpty) {
      setState(() => _step = _Step.profile);
    } else if (await _hasBackupToRestore(user.id)) {
      setState(() {
        _user = user;
        _step = _Step.restore;
      });
    } else {
      await _finish(user);
    }
  }

  /// Two-step verification: the account's PIN after the code.
  Future<(String, RemoteUser, bool)?> _pinStep(PinNeeded p) async {
    String? error = p.resetAt > 0 ? _resetNote(p.resetAt) : null;
    while (mounted) {
      final pin = await _askLoginPin(error);
      if (pin == null || !mounted) return null;
      try {
        if (pin == _forgot) {
          int? waitUntil;
          final r = await _api.resetPin(p.ticket, (at) => waitUntil = at);
          if (r != null) return r;
          error = _resetNote(waitUntil!);
          continue;
        }
        return await _api.verifyPin(p.ticket, pin);
      } on ApiException catch (e) {
        if (e.data['lockedUntil'] case final int until when until > DateTime.now().millisecondsSinceEpoch) {
          final mins = ((until - DateTime.now().millisecondsSinceEpoch) / 60000).ceil();
          error = tr('Bohat ghalat koshishein. $mins minute baad dobara koshish karein.', 'Too many wrong tries. Try again in $mins minutes.');
        } else if (e.data['triesLeft'] case final int left) {
          error = tr('Ghalat PIN. $left koshishein baqi.', 'Wrong PIN. $left tries left.');
        } else {
          _setError(e.message);
          return null;
        }
      }
    }
    return null;
  }

  static const _forgot = '__forgot__';

  String _resetNote(int at) {
    final d = DateTime.fromMillisecondsSinceEpoch(at);
    return tr('PIN reset ki darkhwast mil gayi. ${d.day}/${d.month}/${d.year} ke baad PIN ke baghair login ho sakega.',
        'PIN reset requested. After ${d.day}/${d.month}/${d.year} you can sign in without the PIN.');
  }

  Future<String?> _askLoginPin(String? error) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.password_rounded),
        title: Text(tr('Two-step verification', 'Two-step verification')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('Is account par PIN laga hai. Apna 6 hindson ka PIN likhein.', 'This account has a PIN. Enter your 6-digit PIN.')),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            obscureText: true,
            maxLength: 6,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, letterSpacing: 8),
            decoration: InputDecoration(counterText: '', errorText: error, errorMaxLines: 4),
            onSubmitted: (v) {
              if (v.length == 6) Navigator.pop(ctx, v);
            },
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, _forgot), child: Text(tr('PIN bhool gaya', 'Forgot PIN'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Rehne dein', 'Cancel'))),
          FilledButton(
            onPressed: () {
              if (c.text.length == 6) Navigator.pop(ctx, c.text);
            },
            child: Text(tr('Aage', 'Next')),
          ),
        ],
      ),
    );
  }

  Future<void> _pickPhoto() async {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (bytes.length > 4 * 1024 * 1024) return _setError(tr('Photo 4 MB se choti honi chahiye', 'The photo must be under 4 MB'));
    setState(() => _photo = bytes);
  }

  Future<void> _saveProfile() async {
    final name = _name.text.trim();
    if (name.isEmpty) return _setError(tr('Apna naam likhein', 'Enter your name'));
    final user = await _run(() async {
      _api.token = _token;
      var photo = '';
      if (_photo != null) photo = await _api.uploadBlob(_photo!);
      return _api.updateProfile(name: name, about: _about.text.trim(), photo: photo);
    });
    if (user != null) await _finish(user);
  }

  /// A returning user on a new phone: offer the encrypted backup first, so
  /// old chats and groups are in place before new messages arrive.
  Future<bool> _hasBackupToRestore(String userId) async {
    _api.token = _token;
    try {
      if (await _api.backupInfo() == null) return false;
      final db = SessionStore.openDb(userId);
      try {
        return (await (db.select(db.messages)..limit(1)).get()).isEmpty;
      } finally {
        await db.close();
      }
    } catch (_) {
      return false; // can still be done later from Settings
    }
  }

  Future<void> _restoreBackup() async {
    final user = _user!;
    setState(() {
      _busy = true;
      _error = null;
    });
    final db = SessionStore.openDb(user.id);
    var ok = false;
    try {
      await BackupService(db, _api, user.id).restore(_backupPassword.text);
      ok = true;
    } catch (e) {
      _setError(e is FormatException ? e.message : '$e');
    } finally {
      await db.close();
      if (mounted) setState(() => _busy = false);
    }
    if (ok) await _finish(user);
  }

  static String _plain(String h) => h.contains('@') ? h.trim().toLowerCase() : h.replaceAll(RegExp(r'\D'), '');

  /// Continue as the account this device had: straight to its code.
  Future<void> _comeBack() async {
    final h = _last!['handle']!;
    setState(() {
      _deleting = false;
      _useEmail = h.contains('@');
      if (_useEmail) {
        _email.text = h;
      } else {
        _phone.text = h;
      }
      _step = _Step.handle;
    });
    await _requestCode();
  }

  /// Delete the old account (it must be signed in to once more, with its
  /// code), then sign up afresh.
  Future<void> _deleteOld() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Purana account mitayein?', 'Delete the old account?')),
        content: Text(tr(
            'Is ke liye us account ka code chahiye hoga. Mitane ke baad us ki chats, groups aur backup wapas nahi aa sakte. Phir aap naya account bana sakte hain.',
            'You will need that account\'s code. Once deleted, its chats, groups and backup cannot come back. Then you can create a new account.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Rehne dein', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Haan, mitayein', 'Yes, delete'), style: const TextStyle(color: Brand.crimson))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _comeBack();
    if (mounted) setState(() => _deleting = true);
  }

  Future<void> _deleteThenStartOver(String token) async {
    final deleted = await _run(() async {
      _api.token = token;
      await _api.deleteAccount();
      final id = _last?['id'];
      if (id != null) {
        final db = SessionStore.openDb(id);
        await db.wipe(); // its chats on this device go too
        await db.close();
      }
      return true;
    });
    _api.token = null;
    _token = null;
    if (deleted != true || !mounted) return;
    await SessionStore.forgetLast();
    setState(() {
      _last = null;
      _deleting = false;
      _code.clear();
      _step = _Step.handle;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('Purana account mit gaya. Ab naya account banayein.', 'The old account is deleted. Now create a new one.')),
          behavior: SnackBarBehavior.floating));
    }
  }

  Future<void> _finish(RemoteUser user) async {
    await SessionStore.save(token: _token!, user: user);
    widget.onSignedIn({'token': _token!, 'id': user.id, 'name': user.name, 'phone': user.handle});
  }

  // ---------------- UI ----------------

  void _back() => setState(() {
        _error = null;
        _step = _step == _Step.code ? _Step.handle : _Step.welcome;
      });

  bool get _canGoBack => !_busy && (_step == _Step.handle || _step == _Step.code);

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'signup'); // signup has its own mascot
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canGoBack) _back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Brand.charcoal,
          // The mascot's eyes follow the mouse or finger; a tap startles him.
          body: Listener(
            onPointerHover: (e) => MascotSignals.pointer.value = e.position,
            onPointerMove: (e) => MascotSignals.pointer.value = e.position,
            onPointerDown: (e) {
              MascotSignals.pointer.value = e.position;
              MascotSignals.taps.add(e.position);
            },
            child: LayoutBuilder(
              builder: (context, box) => box.maxWidth >= 840 ? _wide(theme) : _narrow(theme, box.maxHeight),
            ),
          ),
        ),
      ),
    );
  }

  /// Computers and tablets: the brand on the left, the form on the right.
  Widget _wide(ThemeData theme) => Row(children: [
        Expanded(
          flex: 11,
          child: BrandBackdrop(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(padding: const EdgeInsets.all(48), child: _brandStory(logo: 132)),
              ),
            ),
          ),
        ),
        Expanded(
          flex: 10,
          child: ColoredBox(
            color: theme.scaffoldBackgroundColor,
            child: SafeArea(
              child: Column(children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Brand.charcoal, borderRadius: BorderRadius.circular(22)),
                      child: const LanguagePill(),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
                      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: _form()),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]);

  /// Phones: the brand on top, the form on a sheet that rises from below.
  Widget _narrow(ThemeData theme, double height) {
    final welcome = _step == _Step.welcome;
    const bar = 44.0, top = 14.0;
    final gap = welcome ? 26.0 : 118.0; // room for the mascot above the form
    final above = MediaQuery.paddingOf(context).top + top + bar + gap;
    final sheet = Container(
      width: double.infinity,
      constraints: BoxConstraints(minHeight: welcome ? 0 : max(0, height - above)),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(padding: const EdgeInsets.fromLTRB(24, 28, 24, 24), child: _form()),
          ),
        ),
      ),
    );
    return BrandBackdrop(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, top, 20, 0),
                child: SizedBox(
                  height: bar,
                  child: Row(children: [
                    if (!welcome) ...[const NaaksuLogo(size: 40), const SizedBox(width: 10)],
                    Expanded(
                      child: welcome
                          ? const SizedBox()
                          : const FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Wordmark(size: 24)),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 190),
                      child: const FittedBox(fit: BoxFit.scaleDown, child: LanguagePill()),
                    ),
                  ]),
                ),
              ),
            ),
            if (welcome)
              Padding(padding: const EdgeInsets.fromLTRB(28, 24, 28, 32), child: _brandStory(logo: 108))
            else
              SizedBox(
                height: gap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Align(alignment: Alignment.bottomLeft, child: NaaksuGuide(message: _guideLine, voice: _guideVoice, size: 96, roam: 36)),
                ),
              ),
            sheet,
          ]),
        ),
      ),
    );
  }

  /// What the mascot says on each step (or about the last error).
  String get _guideLine {
    if (_error != null) return tr('Oho, kuch gadbad hui. Neeche dekhein, phir dobara koshish karte hain!', 'Oops, something went wrong. Look below, then let\'s try again!');
    return switch (_step) {
      _Step.welcome => tr('Assalam o alaikum! Main Naaksu hoon, aap ki baaton ka khamosh pehredar. Chaliye, aap ka account banate hain!',
          'Hi! I\'m Naaksu, the silent guardian of your chats. Let\'s set up your account!'),
      _Step.handle => tr('Apna number ya email likhein. Fikar na karein, yeh raaz mere paas mehfooz hai. 🤫', 'Type your number or email. Don\'t worry, your secret is safe with me. 🤫'),
      _Step.code => tr('Code bhej diya! 6 hindson wala code yahan daalein, main pehra de raha hoon.', 'Code sent! Enter the 6 digits, I\'m keeping watch.'),
      _Step.profile => tr('Bas aakhri qadam: apna naam aur tasveer. Phir aap ki chats meri hifazat mein!', 'Last step: your name and photo. Then your chats are under my protection!'),
      _Step.restore => tr('Aap ki purani chats ka backup mila hai. Wapas le aayein?', 'I found a backup of your old chats. Shall we bring them back?'),
    };
  }

  /// Which recorded line goes with [_guideLine].
  String get _guideVoice => _error != null ? 'error' : _step.name;

  /// The mascot, name and what Naaksu stands for.
  Widget _brandStory({required double logo}) => Column(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: NaaksuGuide(message: _guideLine, voice: _guideVoice, size: logo * 1.25, roam: 70),
        ),
        const SizedBox(height: 22),
        GestureDetector(
          onLongPress: _changeServer,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              LinkingLogo(size: logo * 0.42),
              SizedBox(width: logo * 0.14),
              Wordmark(size: logo * 0.42),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr('Baatein apnon ki, raaz apne.', 'Your people. Your privacy.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 17, height: 1.35),
        ),
        const SizedBox(height: 26),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _promise(Icons.lock_rounded, tr('Har message aur call end-to-end encrypted', 'Every message and call is end-to-end encrypted')),
            _promise(Icons.wifi_off_rounded, tr('Internet na ho to bhi likhein, baad mein khud chala jayega', 'Write without internet, it sends itself later')),
            _promise(Icons.auto_awesome_rounded, tr('Agent jo aap se pooch kar kaam karta hai', 'An agent that always asks before it acts')),
          ]),
        ),
      ]);

  Widget _promise(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: Brand.crimson.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 18, color: const Color(0xFFFF8A93)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 14, height: 1.3))),
        ]),
      );

  Widget _form() => AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a), child: child),
        ),
        child: switch (_step) {
          _Step.welcome => _welcome(),
          _Step.handle => _handleStep(),
          _Step.code => _codeStep(),
          _Step.profile => _profileStep(),
          _Step.restore => _restoreStep(),
        },
      );

  TextStyle? get _h => Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4);
  TextStyle get _sub => TextStyle(color: Theme.of(context).hintColor, height: 1.4);

  /// Back arrow and how far along we are (1 to 3).
  Widget _progress(int at) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(children: [
          if (_step != _Step.profile)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                tooltip: tr('Wapas', 'Back'),
                visualDensity: VisualDensity.compact,
                onPressed: _canGoBack ? _back : null,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
            ),
          for (var i = 1; i <= 3; i++)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                height: 5,
                decoration: BoxDecoration(
                  color: i <= at ? Brand.crimson : Theme.of(context).hintColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ]),
      );

  Widget _restoreStep() => Column(
        key: const ValueKey('restore'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Purani chats wapas layein', 'Bring back your chats'), style: _h),
          const SizedBox(height: 8),
          Text(
            tr('Is account ka encrypted backup mila hai. Jo password aap ne backup ke waqt rakha tha, woh likhein.',
                'We found an encrypted backup for this account. Enter the password you chose for it.'),
            style: _sub,
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _backupPassword,
            obscureText: true,
            onSubmitted: (_) => _restoreBackup(),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.lock_rounded),
              hintText: tr('Backup ka password', 'Backup password'),
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          _primaryButton(tr('Restore karein', 'Restore'), _busy ? null : _restoreBackup),
          Center(
            child: TextButton(
              onPressed: _busy ? null : () => _finish(_user!),
              child: Text(tr('Abhi nahi (baad mein Settings se)', 'Not now (later from Settings)')),
            ),
          ),
        ],
      );

  Widget _welcome() => Column(
        key: const ValueKey('welcome'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.notice != null)
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Brand.crimson.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
              child: Text(widget.notice!, textAlign: TextAlign.center),
            ),
          if (_noServer && !kIsWeb)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: OutlinedButton.icon(
                onPressed: _changeServer,
                icon: const Icon(Icons.wifi_find_rounded),
                label: Text(tr('Server se nahi jur sake. WiFi par dhoondein', 'Cannot reach the server. Find it on WiFi'), textAlign: TextAlign.center),
              ),
            ),
          Text(tr('Khush aamdeed', 'Welcome'), textAlign: TextAlign.center, style: _h),
          const SizedBox(height: 6),
          Text(
            tr('Ek minute mein account banayein, ya apne purane account se aayein.',
                'Create an account in a minute, or sign in to the one you have.'),
            textAlign: TextAlign.center,
            style: _sub,
          ),
          const SizedBox(height: 22),
          if (_last != null) ...[
            // Signed out before: this device's account, one tap away.
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(children: [
                Avatar(name: _last!['name']!.isEmpty ? '?' : _last!['name']!, seed: _last!['id']!, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_last!['name']!.isEmpty ? tr('Aap ka account', 'Your account') : _last!['name']!,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(_last!['handle']!, style: _sub),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            _primaryButton(
                tr('${_last!['name']!.isEmpty ? 'Is account' : _last!['name']} ke taur par jaari rakhein', 'Continue as ${_last!['name']!.isEmpty ? 'this account' : _last!['name']}'),
                _busy ? null : _comeBack),
            const SizedBox(height: 6),
            TextButton(
              onPressed: _busy ? null : _deleteOld,
              child: Text(tr('Account mita kar naya banayein', 'Delete the account and create a new one'), style: const TextStyle(color: Brand.crimson)),
            ),
          ] else
          _primaryButton(tr('Shuru karein', 'Get started'), () => setState(() => _step = _Step.handle)),
          const SizedBox(height: 14),
          Text(
            tr('Aage barhne ka matlab hai aap Naaksu ki shara\'it aur privacy policy se mutafiq hain.',
                'By continuing you agree to the Naaksu terms and privacy policy.'),
            textAlign: TextAlign.center,
            style: _sub.copyWith(fontSize: 12.5),
          ),
          const LegalLinks(),
          if (!Config.isBuiltInServer)
            TextButton.icon(
              onPressed: _changeServer,
              icon: const Icon(Icons.dns_rounded, size: 16),
              label: Text('Server: ${Uri.parse(Config.server).authority}'),
            ),
        ],
      );

  Widget _handleStep() {
    return Column(
      key: const ValueKey('handle'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _progress(1),
        Text(_useEmail ? tr('Apna email likhein', 'Enter your email') : tr('Apna phone number likhein', 'Enter your phone number'), style: _h),
        const SizedBox(height: 6),
        Text(
          _useEmail
              ? tr('Hum is email par 6 digit ka code bhejein ge. Koi password yaad nahi rakhna.',
                  'We will send a 6-digit code to this email. No password to remember.')
              : tr('Hum is number par 6 digit ka code bhejein ge. Country code ke saath likhein.',
                  'We will send a 6-digit code to this number. Include the country code.'),
          style: _sub,
        ),
        const SizedBox(height: 20),
        if (_canChoose) ...[
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.phone_rounded), label: Text('Phone')),
              ButtonSegment(value: true, icon: Icon(Icons.alternate_email_rounded), label: Text('Email')),
            ],
            selected: {_useEmail},
            onSelectionChanged: (v) => setState(() {
              _useEmail = v.first;
              _error = null;
            }),
          ),
          const SizedBox(height: 16),
        ],
        if (_useEmail)
          TextField(
            key: const ValueKey('email'),
            controller: _email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              hintText: tr('aap@example.com', 'you@example.com'),
              prefixIcon: const Icon(Icons.alternate_email_rounded),
            ),
            onSubmitted: (_) => _requestCode(),
          )
        else
          TextField(
            key: const ValueKey('phone'),
            controller: _phone,
            autofocus: true,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]'))],
            decoration: const InputDecoration(hintText: '+92 300 1234567', prefixIcon: Icon(Icons.phone_rounded)),
            onSubmitted: (_) => _requestCode(),
          ),
        _errorText(),
        const SizedBox(height: 20),
        _primaryButton(tr('Code bhejein', 'Send code'), _busy ? null : _requestCode),
      ],
    );
  }

  Widget _codeStep() {
    return Column(
      key: const ValueKey('code'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _progress(2),
        Text(tr('Code likhein', 'Enter the code'), style: _h),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: tr('6 digit ka code bheja gaya: ', 'We sent a 6-digit code to ')),
            TextSpan(text: _handle, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (_useEmail) TextSpan(text: tr('. Na mile to Spam folder bhi dekhein.', '. If it is not there, check Spam too.')),
          ]),
          style: _sub,
        ),
        if (_devCode != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Brand.mint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.developer_mode_rounded, color: Brand.mint, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text('Dev mode code: $_devCode')),
              TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        _code.text = _devCode!;
                        _verify(); // setting text in code does not fire onChanged
                      },
                child: const Text('Use'),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 20),
        _CodeBoxes(controller: _code, onComplete: _verify),
        _errorText(),
        const SizedBox(height: 20),
        _primaryButton(tr('Tasdeeq karein', 'Verify'), _busy ? null : _verify),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _busy || _resendIn > 0 ? null : _resend,
            child: Text(_resendIn > 0
                ? tr('Dobara bhejein ($_resendIn s)', 'Send again ($_resendIn s)')
                : tr('Dobara bhejein', 'Send again')),
          ),
        ),
      ],
    );
  }

  Widget _profileStep() {
    return Column(
      key: const ValueKey('profile'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _progress(3),
        Text(tr('Apni profile', 'Your profile'), style: _h, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(tr('Naam aur photo aap ke contacts ko dikhenge.', 'Your contacts will see your name and photo.'),
            style: _sub, textAlign: TextAlign.center),
        const SizedBox(height: 24),
        Center(
          child: InkWell(
            borderRadius: BorderRadius.circular(44),
            onTap: _pickPhoto,
            child: Stack(clipBehavior: Clip.none, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(44),
                child: Container(
                  width: 120,
                  height: 120,
                  color: Brand.crimson.withValues(alpha: 0.1),
                  child: _photo == null
                      ? const Icon(Icons.add_a_photo_outlined, size: 40, color: Brand.crimson)
                      : Image.memory(_photo!, fit: BoxFit.cover),
                ),
              ),
              const Positioned(
                right: -4,
                bottom: -4,
                child: CircleAvatar(radius: 18, backgroundColor: Brand.crimson, child: Icon(Icons.edit_rounded, size: 18, color: Colors.white)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          autofocus: true,
          maxLength: 64,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('Aap ka naam', 'Your name'), prefixIcon: const Icon(Icons.person_outline_rounded)),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _about,
          maxLength: 140,
          decoration: const InputDecoration(hintText: 'About', prefixIcon: Icon(Icons.info_outline_rounded)),
          onSubmitted: (_) => _saveProfile(),
        ),
        _errorText(),
        const SizedBox(height: 12),
        _primaryButton(tr('Naaksu kholein', 'Open Naaksu'), _busy ? null : _saveProfile),
      ],
    );
  }

  Widget _errorText() => AnimatedSize(
        duration: const Duration(milliseconds: 180),
        child: _error == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
      );

  Widget _primaryButton(String label, VoidCallback? onPressed) => SizedBox(
        width: double.infinity,
        height: 56,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Brand.crimson,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          onPressed: onPressed,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Text(label, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        ),
      );
}

/// Six separate digit boxes backed by one hidden text field (paste works).
class _CodeBoxes extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onComplete;
  const _CodeBoxes({required this.controller, required this.onComplete});

  @override
  State<_CodeBoxes> createState() => _CodeBoxesState();
}

class _CodeBoxesState extends State<_CodeBoxes> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => _focus.requestFocus(),
      child: Stack(children: [
        // The real input: invisible, but it owns the keyboard and paste.
        Opacity(
          opacity: 0,
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (v) {
              if (v.length == 6) widget.onComplete();
            },
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i < 6; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 48,
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _focus.hasFocus && i == text.length.clamp(0, 5) ? Brand.crimson : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Text(i < text.length ? text[i] : '', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            ),
        ]),
      ]),
    );
  }
}
