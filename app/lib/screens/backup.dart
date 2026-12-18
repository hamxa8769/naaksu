import 'package:material_ui/material_ui.dart';

import '../data/backup.dart';
import '../data/session.dart';
import '../theme.dart';

const _minPassword = 10;

/// Asks for a new backup password (typed twice). Null if cancelled.
Future<String?> _askNewPassword(BuildContext context) {
  final a = TextEditingController(), b = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final ok = a.text.length >= _minPassword && a.text == b.text;
        return AlertDialog(
          title: const Text('Backup ka password'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Ye password bhool gaye to backup kabhi nahi khulega. Naaksu bhi isay wapas nahi la sakta. '
                  'Isay kahin mehfooz likh lein.'),
              const SizedBox(height: 12),
              TextField(
                controller: a,
                autofocus: true,
                obscureText: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: 'Password (kam az kam $_minPassword harf)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: b,
                obscureText: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Dobara likhein',
                  errorText: b.text.isNotEmpty && a.text != b.text ? 'Dono password alag hain' : null,
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: ok ? () => Navigator.pop(ctx, a.text) : null, child: const Text('Theek hai')),
          ],
        );
      },
    ),
  );
}

Future<String?> _askPassword(BuildContext context) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Backup restore karein'),
      content: TextField(
        controller: c,
        autofocus: true,
        obscureText: true,
        onSubmitted: (v) => Navigator.pop(ctx, v),
        decoration: const InputDecoration(hintText: 'Backup ka password'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Restore')),
      ],
    ),
  );
}

/// Settings > Chat backup.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  BackupService? _service;
  ({DateTime at, int size})? _info;
  bool _on = false; // this phone has the key, so daily backups run
  bool _loaded = false;
  String? _busy;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service != null) return;
    final s = Services.of(context);
    _service = BackupService(s.db, s.api, s.myId);
    _load();
  }

  Future<void> _load() async {
    try {
      final on = await _service!.savedKey() != null;
      final info = await _service!.api.backupInfo();
      if (mounted) {
        setState(() {
          _on = on;
          _info = info;
          _loaded = true;
        });
      }
    } catch (e) {
      _toast('$e');
    }
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _work(String label, Future<String> Function() fn) async {
    setState(() => _busy = label);
    try {
      _toast(await fn());
    } catch (e) {
      _toast(e is FormatException ? e.message : '$e');
    }
    if (mounted) setState(() => _busy = null);
    await _load();
  }

  Future<bool> _confirm(String title, String text, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nahi')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.crimson),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _turnOn() async {
    // A backup this phone did not make would be overwritten.
    if (_info != null && !_on) {
      final ok = await _confirm('Purana backup badal jayega',
          'Server par pehle se ek backup hai. Us ki chats chahiye to pehle restore karein. Naya backup us ki jagah le lega.', 'Naya banayein');
      if (!ok || !mounted) return;
    }
    final p = await _askNewPassword(context);
    if (p == null) return;
    await _work('Backup ban raha hai…', () async {
      final k = await BackupKey.derive(p);
      await _service!.run(k);
      await _service!.saveKey(k);
      return 'Backup ho gaya. Ab ye rozana khud hoga.';
    });
  }

  Future<void> _restore() async {
    final p = await _askPassword(context);
    if (p == null || p.isEmpty) return;
    await _work('Restore ho raha hai…', () async => '${await _service!.restore(p)} messages restore ho gaye');
  }

  Future<void> _delete() async {
    if (!await _confirm('Backup mitayein?', 'Server se backup mit jayega aur rozana backup band ho jayega. Is phone ki chats rahengi.', 'Mitayein')) return;
    await _work('Mit raha hai…', () async {
      await _service!.api.deleteBackup();
      await _service!.forget();
      return 'Backup mit gaya';
    });
  }

  static String _when(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  static String _size(int b) => b < 1024 * 1024 ? '${(b / 1024).ceil()} KB' : '${(b / 1024 / 1024).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final idle = _loaded && _busy == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Chat backup')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        if (_busy != null || !_loaded) const LinearProgressIndicator(),
        ListTile(
          leading: Icon(_info == null ? Icons.cloud_off_rounded : Icons.cloud_done_rounded,
              color: _info == null ? null : Brand.mint),
          title: Text(_busy ?? (!_loaded ? 'Dekh rahe hain…' : _info == null ? 'Koi backup nahi' : 'Aakhri backup: ${_when(_info!.at)}')),
          subtitle: Text(_info == null ? 'Phone kho jaye to chats wapas nahi aayengi' : '${_size(_info!.size)}${_on ? ' · rozana khud hota hai' : ''}'),
        ),
        const Divider(),
        if (_on)
          ListTile(
            enabled: idle,
            leading: const Icon(Icons.backup_rounded),
            title: const Text('Abhi backup karein'),
            onTap: () => _work('Backup ban raha hai…', () async {
              await _service!.run((await _service!.savedKey())!);
              return 'Backup ho gaya';
            }),
          ),
        ListTile(
          enabled: idle,
          leading: Icon(_on ? Icons.password_rounded : Icons.backup_rounded),
          title: Text(_on ? 'Password badlein' : 'Backup on karein'),
          onTap: _turnOn,
        ),
        if (_info != null) ...[
          ListTile(
            enabled: idle,
            leading: const Icon(Icons.restore_rounded),
            title: const Text('Backup se chats wapas layein'),
            onTap: _restore,
          ),
          ListTile(
            enabled: idle,
            leading: const Icon(Icons.delete_outline_rounded, color: Brand.crimson),
            title: const Text('Backup mitayein', style: TextStyle(color: Brand.crimson)),
            onTap: _delete,
          ),
        ],
        const Divider(),
        const ListTile(
          leading: Icon(Icons.lock_rounded, color: Brand.mint),
          title: Text('Sirf aap khol sakte hain'),
          subtitle: Text('Backup isi phone par aap ke password se encrypt hota hai. Naaksu ka server isay parh nahi sakta. '
              'Is mein messages, groups, contacts aur call log hain. Photos aur voice notes ki files nahi hotin.'),
        ),
      ]),
    );
  }
}
