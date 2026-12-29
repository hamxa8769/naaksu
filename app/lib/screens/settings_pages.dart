import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';

import '../widgets/companion.dart';
import '../widgets/mascot_voice.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;
import 'package:url_launcher/url_launcher.dart';

import '../calls/call_manager.dart';
import '../config.dart';
import '../data/api.dart';
import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/db_social.dart';
import '../data/notify.dart';
import '../data/prefs.dart';
import '../data/session.dart';
import '../data/sounds.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/chat_lock.dart';
import '../widgets/common.dart';
import '../widgets/legal_links.dart';
import '../widgets/media_widgets.dart' show fileSize;
import 'backup.dart';
import '../data/updater.dart';
import '../widgets/update_ui.dart';
import 'status.dart' show StatusPrivacyPage, statusAudienceName;
import 'call_screen.dart' show pickVoiceFx;
import '../calls/voice_fx.dart';

class SettingsHeader extends StatelessWidget {
  final String text;
  const SettingsHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Text(text, style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
      );
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Text(text, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5, height: 1.35)),
      );
}

String audienceName(String a) => switch (a) {
      'all' => tr('Sab', 'Everyone'),
      'contacts' => tr('Mere contacts', 'My contacts'),
      _ => tr('Koi nahi', 'Nobody'),
    };

Future<String?> _pick(BuildContext context, String title, List<(String, String)> options, String current, {String? note}) => showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          if (note != null) Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 8), child: Text(note, style: TextStyle(color: Theme.of(ctx).hintColor))),
          RadioGroup<String>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(ctx, v),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (v, l) in options) RadioListTile<String>(value: v, title: Text(l)),
            ]),
          ),
        ],
      ),
    );

void _toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

// =====================================================================
// Account
// =====================================================================

class AccountPage extends StatelessWidget {
  final VoidCallback onDelete;
  const AccountPage({super.key, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'account');
    return WideFrame(child: Scaffold(
        appBar: AppBar(title: Text(tr('Account', 'Account'))),
        body: ListView(children: [
          ListTile(
            leading: const Icon(Icons.alternate_email_rounded),
            title: Text(tr('Username', 'Username')),
            subtitle: Text(tr('Log aap ko number ke baghair dhoond sakein', 'Let people find you without your number')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const UsernamePage())),
          ),
          ListTile(
            leading: const Icon(Icons.password_rounded),
            title: Text(tr('Two-step verification', 'Two-step verification')),
            subtitle: Text(tr('Naye phone par login ke liye code ke saath aap ka PIN bhi', 'A PIN as well as the code when signing in on a new phone')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TwoStepPage())),
          ),
          ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: Text(tr('Security', 'Security')),
            subtitle: Text(tr(
                'Messages, calls, photos, status aur group details end-to-end encrypted hain (Signal protocol). Kisi contact ki security key badle to us chat mein notice aata hai.',
                'Messages, calls, photos, status and group details are end-to-end encrypted (Signal protocol). When a contact\'s security key changes, a notice appears in that chat.')),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.delete_forever_rounded, color: Brand.crimson),
            title: Text(tr('Account delete karein', 'Delete account'), style: const TextStyle(color: Brand.crimson)),
            subtitle: Text(tr('Account, profile aur is phone ki saari chats hamesha ke liye mit jayengi', 'Your account, profile and all chats on this phone are deleted forever')),
            onTap: onDelete,
          ),
        ]),
      ));
  }
}

/// My username, and the key others need with it.
class UsernamePage extends StatefulWidget {
  const UsernamePage({super.key});

  @override
  State<UsernamePage> createState() => _UsernamePageState();
}

class _UsernamePageState extends State<UsernamePage> {
  final _name = TextEditingController(), _key = TextEditingController();
  String _had = '';
  bool _loaded = false, _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded && _error == null) _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (name, key) = await Services.of(context).api.username();
      if (!mounted) return;
      setState(() {
        _name.text = _had = name;
        _key.text = key;
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _save(String name) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Services.of(context).api.setUsername(name, key: name.isEmpty ? '' : _key.text);
      if (!mounted) return;
      _toast(context, name.isEmpty ? tr('Username hata diya', 'Username removed') : tr('Username lag gaya: @$name', 'Your username is @$name'));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hint = TextStyle(color: Theme.of(context).hintColor);
    final name = _name.text.trim().toLowerCase().replaceFirst('@', '');
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Username', 'Username'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
          tr('Username ke saath log aap ko number jaane baghair message kar sakte hain. Username hone par jin ke paas aap ka number ya email nahi, unhein woh nahi, sirf username dikhega.',
              'With a username people can message you without knowing your number. Once you have one, people who do not have your number or email see only the username.'),
          style: hint,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          enabled: _loaded,
          maxLength: 35,
          autocorrect: false,
          decoration: InputDecoration(labelText: 'Username', prefixText: '@', helperText: tr('3 se 35: a-z, 0-9, _ aur .', '3 to 35: a-z, 0-9, _ and .')),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _key,
          enabled: _loaded,
          maxLength: 12,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: tr('Key (zaroori nahi)', 'Key (optional)'),
            helperMaxLines: 3,
            helperText: tr('Key laga dein to sirf username kaafi nahi: naye log yeh key bhi likhein ge. Ajnabi messages rokne ke liye.',
                'With a key, the username alone is not enough: new people must enter this key too. It keeps strangers away.'),
          ),
        ),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 20),
        FilledButton(onPressed: !_loaded || _busy || name.isEmpty ? null : () => _save(name), child: Text(tr('Save karein', 'Save'))),
        if (_had.isNotEmpty)
          TextButton(onPressed: _busy ? null : () => _save(''), child: Text(tr('Username hatayein', 'Remove username'), style: const TextStyle(color: Brand.crimson))),
      ]),
    ));
  }
}

class TwoStepPage extends StatefulWidget {
  const TwoStepPage({super.key});

  @override
  State<TwoStepPage> createState() => _TwoStepPageState();
}

class _TwoStepPageState extends State<TwoStepPage> {
  bool? _on;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on == null) _load();
  }

  Future<void> _load() async {
    try {
      final p = await Services.of(context).api.privacy();
      if (mounted) setState(() => _on = p.pin);
    } catch (e) {
      if (mounted) _toast(context, '$e');
    }
  }

  Future<void> _set() async {
    final pin = await askPin(context, title: tr('6 hindson ka PIN chunein', 'Choose a 6-digit PIN'));
    if (pin == null || !mounted) return;
    final again = await askPin(context, title: tr('PIN dobara likhein', 'Enter the PIN again'));
    if (again == null || !mounted) return;
    if (again != pin) return _toast(context, tr('Dono PIN alag hain', 'The PINs do not match'));
    await _save(pin);
  }

  Future<void> _save(String? pin) async {
    setState(() => _busy = true);
    try {
      await Services.of(context).api.setPin(pin);
      if (mounted) {
        setState(() => _on = pin != null);
        _toast(context, pin == null ? tr('Two-step verification band', 'Two-step verification is off') : tr('PIN lag gaya', 'PIN set'));
      }
    } on ApiException catch (e) {
      if (mounted) _toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'account');
    return WideFrame(child: Scaffold(
        appBar: AppBar(title: Text(tr('Two-step verification', 'Two-step verification')), bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null),
        body: _on == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(8), children: [
                const SizedBox(height: 16),
                Icon(Icons.password_rounded, size: 72, color: _on! ? Brand.mint : Theme.of(context).hintColor),
                const SizedBox(height: 16),
                _Note(_on!
                    ? tr('Two-step verification on hai. Naye phone par login ke waqt code ke baad yeh PIN bhi poocha jayega.',
                        'Two-step verification is on. Signing in on a new phone asks for this PIN after the code.')
                    : tr('Extra hifazat: agar kisi ko aap ka sign-in code mil bhi jaye, PIN ke baghair woh aap ke account mein nahi aa sakta.',
                        'Extra security: even if someone gets your sign-in code, they cannot get into your account without the PIN.')),
                if (!_on!)
                  Padding(padding: const EdgeInsets.all(16), child: FilledButton(onPressed: _busy ? null : _set, child: Text(tr('PIN lagayein', 'Turn on'))))
                else ...[
                  ListTile(leading: const Icon(Icons.edit_rounded), title: Text(tr('PIN badlein', 'Change PIN')), onTap: _busy ? null : _set),
                  ListTile(
                    leading: const Icon(Icons.lock_open_rounded, color: Brand.crimson),
                    title: Text(tr('Band karein', 'Turn off'), style: const TextStyle(color: Brand.crimson)),
                    onTap: _busy ? null : () => _save(null),
                  ),
                ],
                _Note(tr('PIN bhool gaye to login ke waqt "PIN bhool gaya" dabayein: 7 din baad PIN ke baghair login ho sakega.',
                    'Forgot it? Tap "Forgot PIN" when signing in: after 7 days you can sign in without it.')),
              ]),
      ));
  }
}

/// Asks for a 6-digit PIN. Null if cancelled.
Future<String?> askPin(BuildContext context, {required String title, String? error}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        obscureText: true,
        maxLength: 6,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 24, letterSpacing: 8),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(counterText: '', errorText: error),
        onSubmitted: (v) {
          if (v.length == 6) Navigator.pop(ctx, v);
        },
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Rehne dein', 'Cancel'))),
        FilledButton(
          onPressed: () {
            if (c.text.length == 6) Navigator.pop(ctx, c.text);
          },
          child: Text(tr('Theek', 'OK')),
        ),
      ],
    ),
  );
}

// =====================================================================
// Privacy
// =====================================================================

class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key});

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  PrivacySettings? _p;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_p == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final p = await Services.of(context).api.privacy();
      if (mounted) setState(() => _p = p);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _strict(PrivacySettings now) async {
    String tighter(String v) => v == 'all' ? 'contacts' : v;
    final next = now.copyWith(lastSeen: tighter(now.lastSeen), photo: tighter(now.photo), about: tighter(now.about));
    try {
      await Services.of(context).api.setPrivacy(next);
      await Prefs.setGroupAdd('contacts');
      await Prefs.setSilenceUnknown(true);
      if (!mounted) return;
      setState(() => _p = next);
      _toast(context, tr('Sakht settings lag gayin', 'Strict settings are on'));
    } catch (e) {
      if (mounted) _toast(context, '$e');
    }
  }

  Future<void> _change(String title, String current, PrivacySettings Function(String v) apply, {String? note}) async {
    final v = await _pick(context, title, [('all', audienceName('all')), ('contacts', audienceName('contacts')), ('none', audienceName('none'))], current, note: note);
    if (v == null || v == current || !mounted) return;
    final next = apply(v);
    final before = _p;
    setState(() => _p = next);
    try {
      await Services.of(context).api.setPrivacy(next);
    } catch (e) {
      if (mounted) {
        setState(() => _p = before);
        _toast(context, '$e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'privacy');
    final p = _p;
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Privacy', 'Privacy'))),
      body: ListView(children: [
        SettingsHeader(tr('Mere baare mein kaun kya dekhe', 'Who can see my personal info')),
        if (p == null)
          Padding(padding: const EdgeInsets.all(16), child: _error == null ? const LinearProgressIndicator() : Text(_error!))
        else ...[
          ListTile(
            title: Text(tr('Last seen aur online', 'Last seen and online')),
            subtitle: Text(audienceName(p.lastSeen)),
            onTap: () => _change(tr('Last seen aur online', 'Last seen and online'), p.lastSeen, (v) => p.copyWith(lastSeen: v),
                note: tr('Agar aap apna last seen chhupayein to aap bhi doosron ka nahi dekh sakenge.', 'If you hide your last seen, you cannot see other people\'s either.')),
          ),
          ListTile(
            title: Text(tr('Profile photo', 'Profile photo')),
            subtitle: Text(audienceName(p.photo)),
            onTap: () => _change(tr('Profile photo', 'Profile photo'), p.photo, (v) => p.copyWith(photo: v)),
          ),
          ListTile(
            title: const Text('About'),
            subtitle: Text(audienceName(p.about)),
            onTap: () => _change('About', p.about, (v) => p.copyWith(about: v)),
          ),
        ],
        ValueListenableBuilder<bool>(
          valueListenable: Prefs.silenceUnknown,
          builder: (context, on, _) => SwitchListTile(
            title: Text(tr('Anjaan calls khamosh', 'Silence unknown callers')),
            subtitle: Text(tr('Jin ko aap ne kabhi message ya call nahi ki, un ki call par ghanti nahi bajegi. Call list mein nazar aayegi.',
                'Calls from people you never wrote to or called do not ring. They still show in your calls.')),
            value: on,
            onChanged: Prefs.setSilenceUnknown,
          ),
        ),
        if (p != null)
          ListTile(
            leading: const Icon(Icons.shield_rounded, color: Brand.crimson),
            title: Text(tr('Sakht settings', 'Strict settings')),
            subtitle: Text(tr('Ek tap mein: last seen, photo, about aur groups sirf contacts ke liye, aur anjaan calls khamosh', 'One tap: last seen, photo, about and groups for contacts only, and unknown callers silenced')),
            onTap: () => _strict(p),
          ),
        ValueListenableBuilder<String>(
          valueListenable: Prefs.groupAdd,
          builder: (context, v, _) => ListTile(
            title: Text(tr('Groups', 'Groups')),
            subtitle: Text(tr('Kaun mujhe group mein add kar sakta hai: ${audienceName(v)}', 'Who can add me to groups: ${audienceName(v)}')),
            onTap: () async {
              final next = await _pick(context, tr('Kaun group mein add kare', 'Who can add me to groups'), [('all', audienceName('all')), ('contacts', audienceName('contacts'))], v,
                  note: tr('"Mere contacts": sirf woh log jin se aap ki chat hui ho.', '"My contacts": only people you have chatted with.'));
              if (next != null) await Prefs.setGroupAdd(next);
            },
          ),
        ),
        ValueListenableBuilder<String>(
          valueListenable: Prefs.statusAudience,
          builder: (context, a, _) => ListTile(
            title: Text(tr('Status', 'Status')),
            subtitle: Text(statusAudienceName(a, Prefs.statusList.value.length)),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatusPrivacyPage())),
          ),
        ),
        _Note(tr('"Mere contacts" ka matlab woh log jin se aap ki chat hui hai. Is ke liye server ko sirf un ke account ids pata chalte hain.',
            '"My contacts" means the people you have chatted with. For this the server learns only their account ids.')),
        const Divider(),
        ValueListenableBuilder<bool>(
          valueListenable: Prefs.deliveryReceipts,
          builder: (context, on, _) => SwitchListTile(
            title: Text(tr('Double ticks (pohanch gaya)', 'Delivery receipts (double ticks)')),
            subtitle: Text(tr('Band karne par bhejne wale ko sirf ek tick dikhega. Neeli ticks bhi nahi jayengi.',
                'When off, senders see only one tick, and no blue ticks either.')),
            value: on,
            onChanged: Prefs.setDeliveryReceipts,
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([Prefs.readReceipts, Prefs.deliveryReceipts]),
          builder: (context, _) => SwitchListTile(
            title: Text(tr('Read receipts (neeli ticks)', 'Read receipts (blue ticks)')),
            subtitle: Text(tr('Band karne par bhejne wale ko double ticks tak dikhega, aur aap bhi doosron ki neeli ticks nahi dekhenge.',
                'When off, senders see up to double ticks, and you won\'t see blue ticks from others either.')),
            value: Prefs.readReceipts.value && Prefs.deliveryReceipts.value,
            onChanged: Prefs.deliveryReceipts.value ? Prefs.setReadReceipts : null,
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: Prefs.keepDeleted,
          builder: (context, keep, _) => SwitchListTile(
            title: Text(tr('Sab ke liye mitana', 'Delete for everyone')),
            subtitle: Text(tr('Band karne par doosre jo message ya tasveer sab ke liye mitayein, woh aap ke paas rahegi. Un ko nahi bataya jata. Kisi ek chat ke liye: us chat ki info.',
                'When off, messages and photos others delete for everyone stay with you. They are not told. For one chat only: that chat\'s info.')),
            value: !keep,
            onChanged: (on) => Prefs.setKeepDeleted(!on),
          ),
        ),
        _Note(tr('Upar ki ticks wali do settings ek-ba-ek chats par lagti hain; groups mein ticks jati hain. Kisi ek chat ke liye alag rakhna ho to us chat ki info → "Is chat ki privacy".',
            'The two tick settings apply to one-to-one chats; groups still get ticks. To set one chat differently: that chat\'s info → "Privacy for this chat".')),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.block_rounded),
          title: Text(tr('Blocked contacts', 'Blocked contacts')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BlockedPage())),
        ),
        if (!kIsWeb)
          ValueListenableBuilder<int>(
            valueListenable: Prefs.appLock,
            builder: (context, secs, _) => ListTile(
              leading: const Icon(Icons.fingerprint_rounded),
              title: Text(tr('App lock', 'App lock')),
              subtitle: Text(lockName(secs)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => setAppLock(context),
            ),
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.lock_rounded, color: Brand.mint),
          title: const Text('End-to-end encryption'),
          subtitle: Text(tr('Server sirf ye jaanta hai ke kis ne kis ko kab message ya call ki, us mein kya tha ye nahi.',
              'The server only knows who messaged or called whom and when, never what was in it.')),
        ),
        ListTile(
          leading: const Icon(Icons.policy_outlined),
          title: const Text('Privacy policy'),
          trailing: const Icon(Icons.open_in_new_rounded, size: 18),
          onTap: () => openLegalPage(context, 'privacy'),
        ),
      ]),
    ));
  }
}

String lockName(int secs) => switch (secs) {
      < 0 => tr('Band', 'Off'),
      0 => tr('Foran', 'Immediately'),
      60 => tr('1 minute baad', 'After 1 minute'),
      _ => tr('30 minute baad', 'After 30 minutes'),
    };

Future<void> setAppLock(BuildContext context) async {
  final current = Prefs.appLock.value;
  final v = await _pick(
    context,
    tr('App lock', 'App lock'),
    [('-1', lockName(-1)), ('0', lockName(0)), ('60', lockName(60)), ('1800', lockName(1800))],
    '$current',
    note: tr('Naaksu kholne ke liye fingerprint, chehra ya phone ka PIN. Calls phir bhi utha sakenge.',
        'Open Naaksu with your fingerprint, face or the device PIN. You can still answer calls.'),
  );
  if (v == null || v == '$current' || !context.mounted) return;
  final secs = int.parse(v);
  if (secs >= 0 && !await ChatLock.available()) {
    if (context.mounted) _toast(context, tr('Is device par screen lock (PIN ya fingerprint) nahi laga', 'This device has no screen lock (PIN or fingerprint)'));
    return;
  }
  if (!await ChatLock.unlock()) return;
  await Prefs.setAppLock(secs);
}

class BlockedPage extends StatefulWidget {
  const BlockedPage({super.key});

  @override
  State<BlockedPage> createState() => _BlockedPageState();
}

class _BlockedPageState extends State<BlockedPage> {
  List<String>? _ids;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ids == null) _load();
  }

  Future<void> _load() async {
    try {
      final ids = await Services.of(context).api.blocked();
      if (mounted) setState(() => _ids = ids.toList());
    } catch (e) {
      if (mounted) {
        setState(() => _ids = const []);
        _toast(context, '$e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'privacy');
    final s = Services.of(context);
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Blocked contacts', 'Blocked contacts'))),
      body: _ids == null
          ? const Center(child: CircularProgressIndicator())
          : _ids!.isEmpty
              ? EmptyState(icon: Icons.block_rounded, title: tr('Koi blocked nahi', 'Nobody is blocked'), text: tr('Kisi ki chat mein us ke naam par tap karke block karein.', 'Block someone from their contact info.'))
              : ListView(children: [
                  for (final id in _ids!)
                    FutureBuilder<Contact?>(
                      future: s.db.contact(id),
                      builder: (context, snap) {
                        final c = snap.data;
                        final name = (c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? id);
                        return ListTile(
                          leading: Avatar(name: name, seed: id, size: 44, photo: c?.photo ?? ''),
                          title: Text(name),
                          trailing: TextButton(
                            onPressed: () async {
                              try {
                                await s.api.setBlocked(id, false);
                                if (mounted) setState(() => _ids = [..._ids!]..remove(id));
                              } catch (e) {
                                if (context.mounted) _toast(context, '$e');
                              }
                            },
                            child: Text(tr('Unblock', 'Unblock')),
                          ),
                        );
                      },
                    ),
                  _Note(tr('Blocked log aap ko message ya call nahi kar sakte, aur aap ki photo, about aur last seen nahi dekh sakte.',
                      'Blocked people cannot message or call you, or see your photo, about and last seen.')),
                ]),
    ));
  }
}

// =====================================================================
// Chats
// =====================================================================

class ChatsSettingsPage extends StatelessWidget {
  const ChatsSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'chat_settings');
    final s = Services.of(context);
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Chats', 'Chats'))),
      body: ListView(children: [
        SettingsHeader(tr('Dikhawa', 'Display')),
        ValueListenableBuilder<bool>(
          valueListenable: MascotHub.shown,
          builder: (_, on, _) => SwitchListTile(
            secondary: const Icon(Icons.emoji_people_rounded),
            title: Text(tr('Naaksu saathi', 'Naaksu buddy')),
            subtitle: Text(tr('Screen par ghoomta hai, tap karein to guide karta hai, aur awaaz se baat bhi karta hai', 'Strolls on screen, guides you when tapped, and talks by voice')),
            value: on,
            onChanged: MascotHub.setShown,
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: MascotVoice.enabled,
          builder: (_, on, _) => SwitchListTile(
            secondary: const Icon(Icons.record_voice_over_rounded),
            title: Text(tr('Naaksu ki awaaz', 'Naaksu''s voice')),
            value: on,
            onChanged: MascotVoice.setEnabled,
          ),
        ),
        ValueListenableBuilder<ThemeMode>(
          valueListenable: AppPrefs.themeMode,
          builder: (_, mode, _) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded), label: Text('System')),
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded), label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded), label: Text('Dark')),
              ],
              selected: {mode},
              onSelectionChanged: (v) => AppPrefs.setTheme(v.first),
            ),
          ),
        ),
        ValueListenableBuilder<double>(
          valueListenable: Prefs.fontScale,
          builder: (context, f, _) => ListTile(
            leading: const Icon(Icons.format_size_rounded),
            title: Text(tr('Font size', 'Font size')),
            subtitle: Text(fontName(f)),
            onTap: () async {
              final v = await _pick(context, tr('Font size', 'Font size'), [for (final x in const [0.9, 1.0, 1.15, 1.3]) ('$x', fontName(x))], '$f');
              if (v != null) await Prefs.setFontScale(double.parse(v));
            },
          ),
        ),
        SettingsHeader(tr('Chat settings', 'Chat settings')),
        ValueListenableBuilder<bool>(
          valueListenable: Prefs.enterSends,
          builder: (context, on, _) => SwitchListTile(
            secondary: const Icon(Icons.keyboard_return_rounded),
            title: Text(tr('Enter se bhejein', 'Enter is send')),
            subtitle: Text(tr('Enter dabane se message chala jaye (nayi line: Shift + Enter)', 'Enter sends the message (new line: Shift + Enter)')),
            value: on,
            onChanged: Prefs.setEnterSends,
          ),
        ),
        ListTile(
          leading: const Icon(Icons.cloud_upload_outlined),
          title: const Text('Chat backup'),
          subtitle: Text(tr('Encrypted backup, aur naye phone par restore', 'Encrypted backup, and restore on a new phone')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BackupScreen())),
        ),
        SettingsHeader(tr('Chat history', 'Chat history')),
        ListTile(
          leading: const Icon(Icons.archive_outlined),
          title: Text(tr('Saari chats archive karein', 'Archive all chats')),
          onTap: () async {
            final ids = [for (final r in await s.db.watchChats().first) r.chat.peerId];
            await s.db.setArchived(ids, true);
            if (context.mounted) _toast(context, tr('${ids.length} chats archive ho gayin', '${ids.length} chats archived'));
          },
        ),
        ListTile(
          leading: const Icon(Icons.cleaning_services_outlined, color: Brand.crimson),
          title: Text(tr('Saari chats saaf karein', 'Clear all chats'), style: const TextStyle(color: Brand.crimson)),
          subtitle: Text(tr('Messages is phone se mit jayenge, chats rahengi', 'Messages are removed from this phone; the chats stay')),
          onTap: () => _clearAll(context, delete: false),
        ),
        ListTile(
          leading: const Icon(Icons.delete_sweep_outlined, color: Brand.crimson),
          title: Text(tr('Saari chats delete karein', 'Delete all chats'), style: const TextStyle(color: Brand.crimson)),
          onTap: () => _clearAll(context, delete: true),
        ),
      ]),
    ));
  }

  static String fontName(double f) => switch (f) {
        < 1.0 => tr('Chhota', 'Small'),
        1.0 => tr('Darmiyana', 'Medium'),
        < 1.2 => tr('Bara', 'Large'),
        _ => tr('Bohat bara', 'Extra large'),
      };

  Future<void> _clearAll(BuildContext context, {required bool delete}) async {
    final s = Services.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(delete ? tr('Saari chats delete karein?', 'Delete all chats?') : tr('Saari chats saaf karein?', 'Clear all chats?')),
        content: Text(tr('Ye is phone se hamesha ke liye mit jayengi. Doosron ke phones par rahengi.', 'They are removed from this phone for good. They stay on other people\'s phones.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Rehne dein', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(delete ? tr('Delete', 'Delete') : tr('Saaf karein', 'Clear'), style: const TextStyle(color: Brand.crimson))),
        ],
      ),
    );
    if (ok != true) return;
    final rows = await s.db.watchChats().first;
    for (final r in rows) {
      final id = r.chat.peerId;
      delete && !id.startsWith('g_') ? await s.db.deleteChat(id) : await s.db.clearChat(id);
    }
    if (context.mounted) _toast(context, tr('Ho gaya', 'Done'));
  }
}

// =====================================================================
// Notifications and calls
// =====================================================================

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'notifications');
    return WideFrame(child: Scaffold(
        appBar: AppBar(title: Text(tr('Notifications', 'Notifications'))),
        body: ListView(children: [
          SettingsHeader(tr('Messages', 'Messages')),
          for (final (pref, icon, title, sub) in [
            (NotifyPrefs.preview, Icons.visibility_outlined, tr('Message dikhayein', 'Show message preview'),
                tr('Notification mein message ka text. Band ho to sirf "1 naya message".', 'The message text in the notification. Off shows only "1 new message".')),
            (NotifyPrefs.sound, Icons.volume_up_outlined, tr('Chats ki awaaz', 'Chat sound'), tr('Naye message par awaaz', 'Play a sound for new messages')),
            (NotifyPrefs.groups, Icons.groups_outlined, tr('Group notifications', 'Group notifications'), tr('Groups ke messages par notification', 'Notify for messages in groups')),
            (NotifyPrefs.groupSound, Icons.notifications_active_outlined, tr('Groups ki awaaz', 'Group sound'), tr('Group ke naye message par awaaz', 'Play a sound for group messages')),
            (NotifyPrefs.tones, Icons.music_note_outlined, tr('Chat ke andar ki awaazein', 'Conversation tones'), tr('Khuli chat mein message bhejne aur aane par halki awaaz', 'A soft sound for messages sent and received in the open chat')),
          ])
            ValueListenableBuilder<bool>(
              valueListenable: pref,
              builder: (_, on, _) => SwitchListTile(secondary: Icon(icon), title: Text(title), subtitle: Text(sub), value: on, onChanged: (v) => NotifyPrefs.set(pref, v)),
            ),
          ListTile(
            leading: const Icon(Icons.play_circle_outline_rounded),
            title: Text(tr('Awaaz check karein', 'Check the sound')),
            subtitle: Text(tr('Abhi ek namoona notification dikhayein', 'Show a sample notification now')),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              if (!await Notify.test()) {
                messenger.showSnackBar(SnackBar(
                  content: Text(tr('Phone ne Naaksu ki notifications band ki hui hain', 'The phone has turned off Naaksu\'s notifications')),
                  action: SnackBarAction(label: tr('Kholein', 'Open'), onPressed: openAppSettings),
                ));
              } else if (!Notify.hasSound) {
                await Sounds.play('message');
              }
            },
          ),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: Text(tr('Tone aur baqi settings', 'Tone and more')),
              subtitle: Text(tr('Phone ki settings mein har qisam ki notification ki tone, vibration aur popup', 'Tone, vibration and pop-up for each kind, in the phone\'s settings')),
              onTap: openAppSettings,
            ),
          _Note(tr('Message ka text sirf aap ke phone par khulta hai: Naaksu ka server sirf "naya message hai" bhejta hai. Mute ki gayi chats ka notification nahi aata, aur locked chats ka text kabhi nahi dikhta.',
              'Messages are opened only on your phone: the Naaksu server only says "there is a new message". Muted chats do not notify, and locked chats never show their text.')),
          const Divider(),
          SettingsHeader(tr('Calls', 'Calls')),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
            ValueListenableBuilder<bool>(
              valueListenable: NotifyPrefs.ownRing,
              builder: (_, on, _) => SwitchListTile(
                secondary: const Icon(Icons.ring_volume_outlined),
                title: Text(tr('Naaksu ki ringtone', 'Naaksu ringtone')),
                subtitle: Text(tr('Band ho to phone ki apni ringtone bajegi', 'Off plays the phone\'s own ringtone')),
                value: on,
                onChanged: (v) => NotifyPrefs.set(NotifyPrefs.ownRing, v),
              ),
            ),
          ValueListenableBuilder<String>(
            valueListenable: Prefs.voiceFx,
            builder: (context, fx, _) => ListTile(
              leading: const Icon(Icons.record_voice_over_rounded),
              title: Text(tr('Magic voice', 'Magic voice')),
              subtitle: Text(tr('Har call is awaaz mein shuru ho: ${VoiceFx.label(fx)}', 'Every call starts with: ${VoiceFx.label(fx)}')),
              onTap: () => pickVoiceFx(context, fx, Prefs.setVoiceFx),
            ),
          ),
          StatefulBuilder(
            builder: (context, setState) => SwitchListTile(
              secondary: const Icon(Icons.graphic_eq_rounded),
              title: Text(tr('Shor kam karein', 'Noise suppression')),
              subtitle: Text(tr('Call mein aas paas ka shor kam karta hai (agli call se)', 'Reduces background noise in calls (from the next call)')),
              value: CallManager.noiseSuppression,
              onChanged: (v) async {
                await AppPrefs.setNoiseSuppression(v);
                setState(() {});
              },
            ),
          ),
        ]),
      ));
  }
}

// =====================================================================
// Storage and data
// =====================================================================

String autoName(String v) => switch (v) {
      'always' => tr('Hamesha', 'Always'),
      'wifi' => tr('Sirf WiFi par', 'Wi-Fi only'),
      _ => tr('Kabhi nahi', 'Never'),
    };

class StoragePage extends StatefulWidget {
  const StoragePage({super.key});

  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  Future<List<(String, int, int)>>? _usage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _usage ??= Services.of(context).db.mediaUsage();
  }

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'storage');
    final s = Services.of(context);
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Storage aur data', 'Storage and data'))),
      body: ListView(children: [
        SettingsHeader(tr('Media khud download ho', 'Media auto-download')),
        for (final (kind, label, icon) in [
          ('image', tr('Photos', 'Photos'), Icons.photo_outlined),
          ('voice', tr('Voice notes', 'Audio'), Icons.mic_none_rounded),
          ('video', tr('Videos', 'Videos'), Icons.videocam_outlined),
          ('file', tr('Documents', 'Documents'), Icons.description_outlined),
        ])
          ValueListenableBuilder<String>(
            valueListenable: Prefs.autoFor(kind),
            builder: (context, v, _) => ListTile(
              leading: Icon(icon),
              title: Text(label),
              subtitle: Text(autoName(v)),
              onTap: () async {
                final next = await _pick(context, label, [for (final o in const ['always', 'wifi', 'never']) (o, autoName(o))], v);
                if (next != null) await Prefs.setString(Prefs.autoFor(kind), Prefs.autoKeys[kind]!, next);
              },
            ),
          ),
        _Note(tr('Jo khud download na ho woh tap karne par download hogi. Voice notes chhote hote hain, is liye hamesha behtar hai.',
            'Media that does not download by itself downloads when you tap it.')),
        const Divider(),
        SettingsHeader(tr('Storage', 'Manage storage')),
        FutureBuilder<List<(String, int, int)>>(
          future: _usage,
          builder: (context, snap) {
            final rows = snap.data;
            if (rows == null) return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
            final total = rows.fold<int>(0, (a, r) => a + r.$2);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ListTile(
                leading: const Icon(Icons.sd_storage_outlined),
                title: Text(tr('Naaksu ki media', 'Naaksu media')),
                subtitle: Text(fileSize(total)),
              ),
              for (final (chatId, size, n) in rows)
                FutureBuilder<String>(
                  future: _title(s.db, chatId),
                  builder: (context, t) => ListTile(
                    leading: Avatar(name: t.data ?? '', seed: chatId, size: 40, group: chatId.startsWith('g_')),
                    title: Text(t.data ?? ''),
                    subtitle: Text(tr('$n files · ${fileSize(size)}', '$n files · ${fileSize(size)}')),
                    trailing: TextButton(
                      onPressed: () async {
                        await s.db.freeMedia(chatId);
                        if (mounted) setState(() => _usage = s.db.mediaUsage());
                      },
                      child: Text(tr('Khali karein', 'Free up')),
                    ),
                  ),
                ),
              if (rows.isEmpty) _Note(tr('Abhi koi media is phone par nahi', 'No media on this device yet')),
              _Note(tr('"Khali karein" se files is phone se hatti hain; messages rehte hain aur kholne par file dobara download hoti hai (30 din tak).',
                  '"Free up" removes the files from this device; the messages stay and download again when opened (for 30 days).')),
            ]);
          },
        ),
      ]),
    ));
  }

  static Future<String> _title(AppDb db, String chatId) async {
    if (chatId.startsWith('g_')) return (await db.group(chatId))?.name ?? 'Group';
    final c = await db.contact(chatId);
    return (c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? '');
  }
}

// =====================================================================
// Help
// =====================================================================

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  static const version = '1.0.0';

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'help');
    return WideFrame(child: Scaffold(
        appBar: AppBar(title: Text(tr('Madad', 'Help'))),
        body: ListView(children: [
          SettingsHeader(tr('Aam sawal', 'Common questions')),
          for (final (q, a) in _faq)
            ExpansionTile(title: Text(q), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12), children: [Text(a, style: const TextStyle(height: 1.4))]),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.support_agent_rounded),
            title: Text(tr('Hum se raabta', 'Contact us')),
            subtitle: Text(tr('Masla ya mashwara bhejein', 'Report a problem or send feedback')),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => launchUrl(Config.api('/support'), mode: LaunchMode.externalApplication),
          ),
          ListTile(
            leading: const Icon(Icons.gavel_rounded),
            title: Text(tr("Shara'it (Terms)", 'Terms of service')),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openLegalPage(context, 'terms'),
          ),
          ListTile(
            leading: const Icon(Icons.policy_outlined),
            title: const Text('Privacy policy'),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openLegalPage(context, 'privacy'),
          ),
          FutureBuilder<String>(
            future: Updater.myVersion(),
            builder: (context, v) => ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: Text(tr('App ki maloomat', 'App info')),
              subtitle: Text('Naaksu ${v.data ?? version}'),
              onTap: () => showLicensePage(context: context, applicationName: 'Naaksu', applicationVersion: v.data ?? version),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.system_update_rounded),
            title: Text(tr('Update check karein', 'Check for updates')),
            onTap: () async {
              final u = await Updater.check();
              if (!context.mounted) return;
              if (u == null) {
                _toast(context, tr('Aap ke paas naya tareen version hai', 'You have the latest version'));
              } else {
                await showUpdateDialog(context, u);
              }
            },
          ),
        ]),
      ));
  }

  static List<(String, String)> get _faq => [
        (
          tr('Kya mere messages koi aur parh sakta hai?', 'Can anyone else read my messages?'),
          tr('Nahi. Har message aap ke phone par hi encrypt hota hai aur sirf jis ko bheja us ke phone par khulta hai. Naaksu ka server bhi nahi parh sakta.',
              'No. Every message is encrypted on your phone and opens only on the phone it was sent to. Not even the Naaksu server can read it.')
        ),
        (
          tr('Naye phone par chats kaise layein?', 'How do I move my chats to a new phone?'),
          tr('Settings → Chats → Chat backup mein password ke saath backup banayein. Naye phone par login karte hi restore ka option aata hai.',
              'Make a backup with a password in Settings → Chats → Chat backup. On the new phone you are offered a restore right after signing in.')
        ),
        (
          tr('Notifications nahi aa rahe', 'I don\'t get notifications'),
          tr('Phone ki settings mein Naaksu ke notifications on karein, aur "battery optimization" band karein (Xiaomi, Oppo, Vivo par khaas taur par). Mute ki gayi chats ke notification nahi aate.',
              'Turn on notifications for Naaksu in the phone\'s settings and turn off battery optimization (especially on Xiaomi, Oppo, Vivo). Muted chats do not notify.')
        ),
        (
          tr('Kisi ko block kaise karein?', 'How do I block someone?'),
          tr('Chat kholein, upar naam par tap karein, aur "Block" dabayein. Blocked log Settings → Privacy → Blocked contacts mein hain.',
              'Open the chat, tap the name at the top, and tap "Block". Blocked people are in Settings → Privacy → Blocked contacts.')
        ),
        (
          tr('Disappearing messages kya hain?', 'What are disappearing messages?'),
          tr('Chat ke ⋮ menu se on karein: naye messages chuni hui muddat (24 ghante, 7 din, 90 din) ke baad dono phones se mit jate hain.',
              'Turn them on from a chat\'s ⋮ menu: new messages disappear from both phones after the chosen time (24 hours, 7 days, 90 days).')
        ),
      ];
}
