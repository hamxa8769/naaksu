import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../data/backup.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/legal_links.dart';
import '../widgets/logo.dart';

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
  final _phone = TextEditingController(text: '+92 ');
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _about = TextEditingController(text: 'Naaksu par hoon');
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
    _api.signInMethods().then((m) {
      if (!mounted || m.phone == m.email) return;
      setState(() {
        _canChoose = false;
        _useEmail = m.email;
      });
    });
  }

  @override
  void dispose() {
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
      return _setError(_useEmail ? 'Email likhein' : 'Pura number likhein, country code ke saath');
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
        const SnackBar(content: Text('Naya code bhej diya'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _verify() async {
    if (_code.text.length != 6 || _busy) return;
    final r = await _run(() => _api.verify(_handle!, _code.text));
    if (r == null) return;
    final (token, user, isNew) = r;
    _token = token;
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

  Future<void> _pickPhoto() async {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (bytes.length > 4 * 1024 * 1024) return _setError('Photo 4 MB se choti honi chahiye');
    setState(() => _photo = bytes);
  }

  Future<void> _saveProfile() async {
    final name = _name.text.trim();
    if (name.isEmpty) return _setError('Apna naam likhein');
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

  Future<void> _finish(RemoteUser user) async {
    await SessionStore.save(token: _token!, user: user);
    widget.onSignedIn({'token': _token!, 'id': user.id, 'name': user.name, 'phone': user.handle});
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a),
                      child: child,
                    ),
                  ),
                  child: switch (_step) {
                    _Step.welcome => _welcome(),
                    _Step.handle => _handleStep(),
                    _Step.code => _codeStep(),
                    _Step.profile => _profileStep(),
                    _Step.restore => _restoreStep(),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  TextStyle? get _h => Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700);
  TextStyle get _sub => TextStyle(color: Theme.of(context).hintColor, height: 1.4);

  Widget _restoreStep() => Column(
        key: const ValueKey('restore'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Purani chats wapas layein', style: _h),
          const SizedBox(height: 8),
          Text('Is account ka encrypted backup mila hai. Jo password aap ne backup ke waqt rakha tha, woh likhein.', style: _sub),
          const SizedBox(height: 20),
          TextField(
            controller: _backupPassword,
            obscureText: true,
            onSubmitted: (_) => _restoreBackup(),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.lock_rounded), hintText: 'Backup ka password', errorText: _error, errorMaxLines: 3),
          ),
          const SizedBox(height: 16),
          _primaryButton('Restore karein', _busy ? null : _restoreBackup),
          Center(
            child: TextButton(
              onPressed: _busy ? null : () => _finish(_user!),
              child: const Text('Abhi nahi (baad mein Settings se)'),
            ),
          ),
        ],
      );

  Widget _welcome() {
    return Column(
      key: const ValueKey('welcome'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.notice != null)
          Container(
            margin: const EdgeInsets.only(bottom: 24),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Brand.crimson.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: Text(widget.notice!, textAlign: TextAlign.center),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            boxShadow: [BoxShadow(color: Brand.crimson.withValues(alpha: 0.30), blurRadius: 30, offset: const Offset(0, 12))],
          ),
          child: const NaaksuLogo(size: 112),
        ),
        const SizedBox(height: 28),
        Text('Naaksu mein khush aamdeed',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text('Tez, private aur offline bhi.\nApne logon se juray rahein.', textAlign: TextAlign.center, style: _sub),
        const SizedBox(height: 28),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.lock_rounded, size: 15, color: Brand.mint),
          const SizedBox(width: 6),
          Flexible(child: Text('Har message end-to-end encrypted', style: _sub.copyWith(fontSize: 13))),
        ]),
        const SizedBox(height: 20),
        Text(
          '"Agree aur aage" dabane ka matlab hai aap Naaksu ki shara\'it aur privacy policy se mutafiq hain.',
          textAlign: TextAlign.center,
          style: _sub.copyWith(fontSize: 12.5),
        ),
        const LegalLinks(),
        const SizedBox(height: 8),
        _primaryButton('Agree aur aage', () => setState(() => _step = _Step.handle)),
      ],
    );
  }

  Widget _handleStep() {
    return Column(
      key: const ValueKey('handle'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_useEmail ? 'Apna email' : 'Apna phone number', style: _h),
        const SizedBox(height: 6),
        Text(
          _useEmail
              ? 'Hum is email par 6 digit ka code bhejein ge.'
              : 'Hum is number par 6 digit ka code bhejein ge. Country code ke saath likhein.',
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
            decoration: const InputDecoration(hintText: 'aap@example.com', prefixIcon: Icon(Icons.alternate_email_rounded)),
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
        _primaryButton('Code bhejein', _busy ? null : _requestCode),
      ],
    );
  }

  Widget _codeStep() {
    return Column(
      key: const ValueKey('code'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Code likhein', style: _h),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: '6 digit ka code bheja gaya: '),
            TextSpan(text: _handle, style: const TextStyle(fontWeight: FontWeight.w700)),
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
        _primaryButton('Tasdeeq karein', _busy ? null : _verify),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          TextButton(
            onPressed: _busy ? null : () => setState(() => _step = _Step.handle),
            child: Text(_useEmail ? 'Email badlein' : 'Number badlein'),
          ),
          TextButton(
            onPressed: _busy || _resendIn > 0 ? null : _resend,
            child: Text(_resendIn > 0 ? 'Dobara bhejein ($_resendIn s)' : 'Dobara bhejein'),
          ),
        ]),
      ],
    );
  }

  Widget _profileStep() {
    return Column(
      key: const ValueKey('profile'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Apni profile', style: _h, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text('Naam aur photo aap ke contacts ko dikhenge.', style: _sub, textAlign: TextAlign.center),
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
          decoration: const InputDecoration(hintText: 'Aap ka naam', prefixIcon: Icon(Icons.person_outline_rounded)),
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
        _primaryButton('Shuru karein', _busy ? null : _saveProfile),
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
        height: 54,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Brand.crimson,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: onPressed,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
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
