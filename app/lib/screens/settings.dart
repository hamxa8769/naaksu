import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;

import '../calls/call_manager.dart';
import '../calls/ringer.dart';
import '../data/api.dart';
import '../data/backup.dart';
import '../data/notify.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'backup.dart';
import '../widgets/legal_links.dart';
import '../widgets/profile_photo.dart';
import 'group.dart';
import '../l10n.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onSignOut;
  const SettingsScreen({super.key, required this.onSignOut});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  RemoteUser? _me;
  bool _saving = false;
  bool _canRing = true;
  late final _lifecycle = AppLifecycleListener(onResume: _checkRing);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_me == null) _load();
  }

  @override
  void initState() {
    super.initState();
    _lifecycle; // look again when they come back from the phone's settings
    _checkRing();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _checkRing() async {
    if (Ringer.instance is! AndroidRinger) return;
    final ok = await AndroidRinger.canRingOverLockScreen();
    if (mounted) setState(() => _canRing = ok);
  }

  Future<void> _load() async {
    try {
      final me = await Services.of(context).api.me();
      if (mounted) setState(() => _me = me);
    } catch (_) {}
  }

  Future<void> _save({String? name, String? about, String? photo}) async {
    final s = Services.of(context);
    final me = _me;
    if (me == null) return;
    setState(() => _saving = true);
    try {
      final updated = await s.api.updateProfile(
        name: name ?? me.name,
        about: about ?? me.about,
        photo: photo ?? me.photo,
      );
      await SessionStore.save(token: s.api.token!, user: updated);
      setState(() => _me = updated);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePhoto() async {
    final s = Services.of(context);
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null || !mounted) return;
    final bytes = await f.readAsBytes();
    setState(() => _saving = true);
    try {
      final id = await s.api.uploadBlob(bytes);
      PhotoCache.prime(id, bytes);
      await _save(photo: id);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final me = _me;
    final hint = Theme.of(context).hintColor;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), bottom: _saving ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null),
      body: ListView(children: [
        const SizedBox(height: 16),
        Center(
          child: InkWell(
            borderRadius: BorderRadius.circular(40),
            onTap: me == null ? null : _changePhoto,
            child: Stack(clipBehavior: Clip.none, children: [
              Avatar(name: me?.name ?? s.myName, seed: s.myId, size: 110, photo: me?.photo ?? ''),
              const Positioned(
                right: -4,
                bottom: -4,
                child: CircleAvatar(radius: 18, backgroundColor: Brand.crimson, child: Icon(Icons.camera_alt_rounded, size: 18, color: Colors.white)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        ListTile(
          leading: const Icon(Icons.person_outline_rounded),
          title: Text(tr('Naam', 'Name')),
          subtitle: Text(me?.name ?? s.myName),
          trailing: const Icon(Icons.edit_rounded, size: 20),
          onTap: me == null
              ? null
              : () async {
                  final v = await askText(context, title: tr('Aap ka naam', 'Your name'), initial: me.name);
                  if (v != null && v.trim().isNotEmpty) await _save(name: v.trim());
                },
        ),
        ListTile(
          leading: const Icon(Icons.info_outline_rounded),
          title: const Text('About'),
          subtitle: Text((me?.about.isNotEmpty ?? false) ? me!.about : '—'),
          trailing: const Icon(Icons.edit_rounded, size: 20),
          onTap: me == null
              ? null
              : () async {
                  final v = await askText(context, title: 'About', initial: me.about);
                  if (v != null) await _save(about: v.trim());
                },
        ),
        ListTile(
          leading: Icon(s.myPhone.contains('@') ? Icons.alternate_email_rounded : Icons.phone_rounded),
          title: Text(s.myPhone.contains('@') ? 'Email' : 'Phone'),
          subtitle: Text(s.myPhone),
        ),
        if (!_canRing)
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined, color: Brand.crimson),
            title: Text(tr('Lock screen par call nahi dikhegi', 'Calls will not show on the lock screen')),
            subtitle: Text(tr('Phone ki settings mein Naaksu ko "full screen notifications" ki ijazat dein.', 'Allow "full screen notifications" for Naaksu in your phone\'s settings.')),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: AndroidRinger.askToRingOverLockScreen,
          ),
        const Divider(),
        _Header(tr('Zuban', 'Language'), hint),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<Lang>(
            segments: [for (final l in Lang.values) ButtonSegment(value: l, label: Text(l.label))],
            selected: {L10n.lang.value},
            onSelectionChanged: (v) => L10n.set(v.first),
          ),
        ),
        const SizedBox(height: 8),
        const Divider(),
        _Header(tr('Notifications', 'Notifications'), hint),
        for (final (pref, icon, title, sub) in [
          (NotifyPrefs.preview, Icons.visibility_outlined, tr('Message dikhayein', 'Show message preview'), tr('Notification mein message ka text. Band ho to sirf "1 naya message".', 'The message text in the notification. Off shows only "1 new message".')),
          (NotifyPrefs.sound, Icons.volume_up_outlined, tr('Chats ki awaaz', 'Chat sound'), tr('Naye message par awaaz', 'Play a sound for new messages')),
          (NotifyPrefs.groups, Icons.groups_outlined, tr('Group notifications', 'Group notifications'), tr('Groups ke messages par notification', 'Notify for messages in groups')),
          (NotifyPrefs.groupSound, Icons.notifications_active_outlined, tr('Groups ki awaaz', 'Group sound'), tr('Group ke naye message par awaaz', 'Play a sound for group messages')),
        ])
          ValueListenableBuilder<bool>(
            valueListenable: pref,
            builder: (_, on, _) => SwitchListTile(
              secondary: Icon(icon),
              title: Text(title),
              subtitle: Text(sub),
              value: on,
              onChanged: (v) => NotifyPrefs.set(pref, v),
            ),
          ),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          ListTile(
            leading: const Icon(Icons.tune_rounded),
            title: Text(tr('Tone aur baqi settings', 'Tone and more')),
            subtitle: Text(tr('Phone ki settings mein har qisam ki notification ki tone, vibration aur popup', 'Tone, vibration and pop-up for each kind, in the phone\'s settings')),
            onTap: openAppSettings,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            tr('Message ka text sirf aap ke phone par khulta hai: Naaksu ka server sirf "naya message hai" bhejta hai. Mute aur locked chats ka text kabhi nahi dikhta.',
                'Messages are opened only on your phone: the Naaksu server only says "there is a new message". Muted and locked chats never show their text.'),
            style: TextStyle(color: hint, fontSize: 12.5),
          ),
        ),
        const Divider(),
        _Header(tr('Calls', 'Calls'), hint),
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
        const Divider(),
        _Header('Theme', hint),
        ValueListenableBuilder<ThemeMode>(
          valueListenable: AppPrefs.themeMode,
          builder: (_, mode, _) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
        const SizedBox(height: 8),
        const Divider(),
        _Header('AI Agent', hint),
        ValueListenableBuilder<String>(
          valueListenable: AppPrefs.agentMode,
          builder: (_, mode, _) => SwitchListTile(
            secondary: const Icon(Icons.auto_awesome_rounded),
            title: const Text('Smart mode'),
            subtitle: Text(mode == 'smart'
                ? tr('On: agent ki parhi hui chats us waqt ${AppPrefs.agentAI.value} ko bheji jati hain', 'On: chats the agent reads are sent to ${AppPrefs.agentAI.value} for that request')
                : tr('Off: agent sirf phone par chalta hai (seedhe commands)', 'Off: the agent runs only on your phone (simple commands)')),
            value: mode == 'smart',
            onChanged: (v) => AppPrefs.setAgentMode(v ? 'smart' : 'private'),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.cloud_upload_outlined),
          title: const Text('Chat backup'),
          subtitle: Text(tr('Encrypted backup, aur naye phone par restore', 'Encrypted backup, and restore on a new phone')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BackupScreen())),
        ),
        const Divider(),
        _Header('Privacy', hint),
        ListTile(
          leading: Icon(Icons.lock_rounded, color: Brand.mint),
          title: Text('End-to-end encryption'),
          subtitle: Text(
            tr('Messages, voice notes, photos, status, group details aur call set-up Signal protocol se encrypted. '
            'Server sirf ye jaanta hai ke kis ne kis ko kab message ya call ki, us mein kya tha ye nahi.', 'Messages, voice notes, photos, status, group details and call set-up are encrypted with the Signal protocol. The server only knows who messaged or called whom and when, never what was in it.'),
          ),
        ),
        ListTile(
          leading: Icon(Icons.public_rounded),
          title: Text(tr('Profile photo, naam aur about', 'Profile photo, name and about')),
          subtitle: Text(tr('Ye public hain: jis ke paas aap ka number ya email ho woh dekh sakta hai.', 'These are public: anyone who has your number or email can see them.')),
        ),
        ListTile(
          leading: const Icon(Icons.policy_outlined),
          title: const Text('Privacy policy'),
          trailing: const Icon(Icons.open_in_new_rounded, size: 18),
          onTap: () => openLegalPage(context, 'privacy'),
        ),
        ListTile(
          leading: const Icon(Icons.gavel_rounded),
          title: Text(tr("Shara'it (Terms)", 'Terms of service')),
          trailing: const Icon(Icons.open_in_new_rounded, size: 18),
          onTap: () => openLegalPage(context, 'terms'),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout_rounded, color: Brand.crimson),
          title: const Text('Log out', style: TextStyle(color: Brand.crimson)),
          subtitle: Text(tr('Chats is device par mehfooz rahengi', 'Your chats stay on this device')),
          onTap: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(tr('Log out karein?', 'Log out?')),
                content: Text(tr('Aap ki chats aur keys is device par mehfooz rahengi. Isi account se dobara login karne par sab wapas mil jayega.', 'Your chats and keys stay on this device. Log in with the same account again to get everything back.')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nahi', 'No'))),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Log out')),
                ],
              ),
            );
            if (ok == true && context.mounted) {
              Navigator.of(context).pop();
              widget.onSignOut();
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.delete_forever_rounded, color: Brand.crimson),
          title: Text(tr('Account delete karein', 'Delete account'), style: TextStyle(color: Brand.crimson)),
          subtitle: Text(tr('Account, profile aur is phone ki saari chats hamesha ke liye mit jayengi', 'Your account, profile and all chats on this phone are deleted forever')),
          onTap: () => _deleteAccount(s),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}

extension on _SettingsScreenState {
  Future<void> _deleteAccount(AppServices s) async {
    final typed = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, color: Brand.crimson),
          title: Text(tr('Account hamesha ke liye delete?', 'Delete the account forever?')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              tr('Ye wapas nahi ho sakta:\n'
              '• Aap ka account, naam, photo aur keys server se mit jayenge\n'
              '• Aap ke liye ruke hue messages mit jayenge\n'
              '• Is phone ki saari chats mit jayengi\n\n'
              'Doosron ke phones par aap ki purani chats unke paas rahengi.\n\n'
              'Tasdeeq ke liye neeche DELETE likhein:', 'This cannot be undone:\n• Your account, name, photo and keys are removed from the server\n• Messages waiting for you are deleted\n• All chats on this phone are deleted\n\nYour old chats stay on other people\'s phones.\n\nType DELETE below to confirm:'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: typed,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(hintText: 'DELETE'),
              onChanged: (_) => setState(() {}),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nahi', 'No'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.crimson),
              onPressed: typed.text.trim() == 'DELETE' ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
    typed.dispose();
    if (ok != true || !mounted) return;
    try {
      await s.api.deleteAccount();
      await s.db.wipe();
      await BackupService(s.db, s.api, s.myId).forget();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Delete nahi ho saka: $e', 'Could not delete: $e'))));
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onSignOut();
  }
}

class _Header extends StatelessWidget {
  final String text;
  final Color color;
  const _Header(this.text, this.color);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      );
}
