import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../calls/ringer.dart';
import '../data/api.dart';
import '../data/backup.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'settings_pages.dart';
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
        for (final (icon, title, sub, page) in <(IconData, String, String, Widget Function())>[
          (Icons.key_rounded, tr('Account', 'Account'), tr('Two-step verification, security, account delete', 'Two-step verification, security, delete account'),
              () => AccountPage(onDelete: () => _deleteAccount(s))),
          (Icons.lock_outline_rounded, tr('Privacy', 'Privacy'), tr('Last seen, photo, read receipts, block, app lock', 'Last seen, photo, read receipts, blocked, app lock'), () => const PrivacyPage()),
          (Icons.chat_outlined, tr('Chats', 'Chats'), tr('Theme, font size, backup, chat history', 'Theme, font size, backup, chat history'), () => const ChatsSettingsPage()),
          (Icons.notifications_none_rounded, tr('Notifications', 'Notifications'), tr('Message, group aur call ki awaaz', 'Message, group and call tones'), () => const NotificationsPage()),
          (Icons.data_usage_rounded, tr('Storage aur data', 'Storage and data'), tr('Auto-download, storage khali karein', 'Auto-download, manage storage'), () => const StoragePage()),
        ])
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(sub),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page())),
          ),
        ListTile(
          leading: const Icon(Icons.language_rounded),
          title: Text(tr('Zuban', 'App language')),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<Lang>(
              segments: [for (final l in Lang.values) ButtonSegment(value: l, label: Text(l.label))],
              selected: {L10n.lang.value},
              onSelectionChanged: (v) => L10n.set(v.first),
            ),
          ),
        ),
        ValueListenableBuilder<String>(
          valueListenable: AppPrefs.agentMode,
          builder: (_, mode, _) => SwitchListTile(
            secondary: const Icon(Icons.auto_awesome_rounded),
            title: const Text('AI Agent: smart mode'),
            subtitle: Text(mode == 'smart'
                ? tr('On: agent ki parhi hui chats us waqt ${AppPrefs.agentAI.value} ko bheji jati hain', 'On: chats the agent reads are sent to ${AppPrefs.agentAI.value} for that request')
                : tr('Off: agent sirf phone par chalta hai (seedhe commands)', 'Off: the agent runs only on your phone (simple commands)')),
            value: mode == 'smart',
            onChanged: (v) => AppPrefs.setAgentMode(v ? 'smart' : 'private'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.help_outline_rounded),
          title: Text(tr('Madad', 'Help')),
          subtitle: Text(tr('Aam sawal, raabta, terms aur privacy policy', 'FAQ, contact us, terms and privacy policy')),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HelpPage())),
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

