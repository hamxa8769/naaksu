import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../calls/ringer.dart';
import '../data/api.dart';
import '../data/backup.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'backup.dart';
import '../widgets/legal_links.dart';
import '../widgets/profile_photo.dart';
import 'group.dart';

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
          title: const Text('Naam'),
          subtitle: Text(me?.name ?? s.myName),
          trailing: const Icon(Icons.edit_rounded, size: 20),
          onTap: me == null
              ? null
              : () async {
                  final v = await askText(context, title: 'Aap ka naam', initial: me.name);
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
            title: const Text('Lock screen par call nahi dikhegi'),
            subtitle: const Text('Phone ki settings mein Naaksu ko "full screen notifications" ki ijazat dein.'),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: AndroidRinger.askToRingOverLockScreen,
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
                ? 'On: agent ki parhi hui chats us waqt ${AppPrefs.agentAI.value} ko bheji jati hain'
                : 'Off: agent sirf phone par chalta hai (seedhe commands)'),
            value: mode == 'smart',
            onChanged: (v) => AppPrefs.setAgentMode(v ? 'smart' : 'private'),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.cloud_upload_outlined),
          title: const Text('Chat backup'),
          subtitle: const Text('Encrypted backup, aur naye phone par restore'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BackupScreen())),
        ),
        const Divider(),
        _Header('Privacy', hint),
        const ListTile(
          leading: Icon(Icons.lock_rounded, color: Brand.mint),
          title: Text('End-to-end encryption'),
          subtitle: Text(
            'Messages, voice notes, photos, status, group details aur call set-up Signal protocol se encrypted. '
            'Server sirf ye jaanta hai ke kis ne kis ko kab message ya call ki, us mein kya tha ye nahi.',
          ),
        ),
        const ListTile(
          leading: Icon(Icons.public_rounded),
          title: Text('Profile photo, naam aur about'),
          subtitle: Text('Ye public hain: jis ke paas aap ka number ya email ho woh dekh sakta hai.'),
        ),
        ListTile(
          leading: const Icon(Icons.policy_outlined),
          title: const Text('Privacy policy'),
          trailing: const Icon(Icons.open_in_new_rounded, size: 18),
          onTap: () => openLegalPage(context, 'privacy'),
        ),
        ListTile(
          leading: const Icon(Icons.gavel_rounded),
          title: const Text("Shara'it (Terms)"),
          trailing: const Icon(Icons.open_in_new_rounded, size: 18),
          onTap: () => openLegalPage(context, 'terms'),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout_rounded, color: Brand.crimson),
          title: const Text('Log out', style: TextStyle(color: Brand.crimson)),
          subtitle: const Text('Chats is device par mehfooz rahengi'),
          onTap: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Log out karein?'),
                content: const Text('Aap ki chats aur keys is device par mehfooz rahengi. Isi account se dobara login karne par sab wapas mil jayega.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nahi')),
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
          title: const Text('Account delete karein', style: TextStyle(color: Brand.crimson)),
          subtitle: const Text('Account, profile aur is phone ki saari chats hamesha ke liye mit jayengi'),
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
          title: const Text('Account hamesha ke liye delete?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'Ye wapas nahi ho sakta:\n'
              '• Aap ka account, naam, photo aur keys server se mit jayenge\n'
              '• Aap ke liye ruke hue messages mit jayenge\n'
              '• Is phone ki saari chats mit jayengi\n\n'
              'Doosron ke phones par aap ki purani chats unke paas rahengi.\n\n'
              'Tasdeeq ke liye neeche DELETE likhein:',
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
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nahi')),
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete nahi ho saka: $e')));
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
