import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';

import 'package:file_picker/file_picker.dart';

import '../data/backup.dart';
import '../widgets/files_io.dart' if (dart.library.js_interop) '../widgets/files_web.dart';
import '../data/session.dart';
import '../theme.dart';
import '../l10n.dart';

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
          title: Text(tr('Backup ka password', 'Backup password')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Ye password bhool gaye to backup kabhi nahi khulega. Naaksu bhi isay wapas nahi la sakta. '
                  'Isay kahin mehfooz likh lein.', 'If you forget this password the backup can never be opened. Naaksu cannot bring it back either. Write it down somewhere safe.')),
              const SizedBox(height: 12),
              TextField(
                controller: a,
                autofocus: true,
                obscureText: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(hintText: tr('Password (kam az kam $_minPassword harf)', 'Password (at least $_minPassword characters)')),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: b,
                obscureText: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: tr('Dobara likhein', 'Type it again'),
                  errorText: b.text.isNotEmpty && a.text != b.text ? tr('Dono password alag hain', 'The passwords do not match') : null,
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Rehne dein', 'Cancel'))),
            FilledButton(onPressed: ok ? () => Navigator.pop(ctx, a.text) : null, child: Text(tr('Theek hai', 'OK'))),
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
      title: Text(tr('Backup restore karein', 'Restore backup')),
      content: TextField(
        controller: c,
        autofocus: true,
        obscureText: true,
        onSubmitted: (v) => Navigator.pop(ctx, v),
        decoration: InputDecoration(hintText: tr('Backup ka password', 'Backup password')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Rehne dein', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('Restore karein', 'Restore'))),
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
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nahi', 'No'))),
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
      final ok = await _confirm(tr('Purana backup badal jayega', 'The old backup will be replaced'),
          tr('Server par pehle se ek backup hai. Us ki chats chahiye to pehle restore karein. Naya backup us ki jagah le lega.', 'There is already a backup on the server. If you want its chats, restore it first. A new backup takes its place.'), tr('Naya banayein', 'Make a new one'));
      if (!ok || !mounted) return;
    }
    final p = await _askNewPassword(context);
    if (p == null) return;
    await _work(tr('Backup ban raha hai…', 'Backing up…'), () async {
      final k = await BackupKey.derive(p);
      await _service!.run(k);
      await _service!.saveKey(k);
      return tr('Backup ho gaya. Ab ye rozana khud hoga.', 'Backup done. From now on it runs every day.');
    });
  }

  Future<void> _restore() async {
    final p = await _askPassword(context);
    if (p == null || p.isEmpty) return;
    await _work(tr('Restore ho raha hai…', 'Restoring…'), () async {
      final n = await _service!.restore(p);
      return tr('$n messages restore ho gaye', '$n messages restored');
    });
  }

  Future<void> _delete() async {
    if (!await _confirm(tr('Backup mitayein?', 'Delete the backup?'), tr('Server se backup mit jayega aur rozana backup band ho jayega. Is phone ki chats rahengi.', 'The backup is removed from the server and the daily backup stops. Chats on this phone stay.'), tr('Mitayein', 'Delete'))) return;
    await _work(tr('Mit raha hai…', 'Deleting…'), () async {
      await _service!.api.deleteBackup();
      await _service!.forget();
      return tr('Backup mit gaya', 'Backup deleted');
    });
  }

  /// Saves an encrypted backup file where the person chooses.
  Future<void> _saveFile() async {
    var k = await _service!.savedKey();
    if (k == null) {
      if (!mounted) return;
      final p = await _askNewPassword(context);
      if (p == null) return;
      k = await BackupKey.derive(p);
    }
    await _work(tr('File ban rahi hai…', 'Making the file…'), () async {
      final d = DateTime.now();
      final name = 'Naaksu backup ${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.nkb';
      return await saveCopy(await _service!.makeFile(k!), name) ? tr('Backup file save ho gayi', 'Backup file saved') : tr('File save nahi ki', 'File not saved');
    });
  }

  Future<void> _restoreFile() async {
    final bytes = await (await FilePicker.pickFile())?.readAsBytes();
    if (bytes == null || !mounted) return;
    try {
      BackupFile.saltOf(bytes); // is it ours at all?
    } on FormatException catch (e) {
      return _toast(e.message);
    }
    final p = await _askPassword(context);
    if (p == null || p.isEmpty) return;
    await _work(tr('Restore ho raha hai…', 'Restoring…'), () async {
      final n = await _service!.restoreFile(bytes, p);
      return tr('$n messages restore ho gaye', '$n messages restored');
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
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: const Text('Chat backup')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        if (_busy != null || !_loaded) const LinearProgressIndicator(),
        ListTile(
          leading: Icon(_info == null ? Icons.cloud_off_rounded : Icons.cloud_done_rounded,
              color: _info == null ? null : Brand.mint),
          title: Text(_busy ?? (!_loaded ? tr('Dekh rahe hain…', 'Checking…') : _info == null ? tr('Koi backup nahi', 'No backup') : tr('Aakhri backup: ${_when(_info!.at)}', 'Last backup: ${_when(_info!.at)}'))),
          subtitle: Text(_info == null ? tr('Phone kho jaye to chats wapas nahi aayengi', 'If you lose your phone, your chats are gone') : '${_size(_info!.size)}${_on ? tr(' · rozana khud hota hai', ' · runs every day') : ''}'),
        ),
        const Divider(),
        if (_on)
          ListTile(
            enabled: idle,
            leading: const Icon(Icons.backup_rounded),
            title: Text(tr('Abhi backup karein', 'Back up now')),
            onTap: () => _work(tr('Backup ban raha hai…', 'Backing up…'), () async {
              await _service!.run((await _service!.savedKey())!);
              return tr('Backup ho gaya', 'Backup done');
            }),
          ),
        ListTile(
          enabled: idle,
          leading: Icon(_on ? Icons.password_rounded : Icons.backup_rounded),
          title: Text(_on ? tr('Password badlein', 'Change password') : tr('Backup on karein', 'Turn on backup')),
          onTap: _turnOn,
        ),
        if (_info != null) ...[
          ListTile(
            enabled: idle,
            leading: const Icon(Icons.restore_rounded),
            title: Text(tr('Backup se chats wapas layein', 'Restore chats from backup')),
            onTap: _restore,
          ),
          ListTile(
            enabled: idle,
            leading: const Icon(Icons.delete_outline_rounded, color: Brand.crimson),
            title: Text(tr('Backup mitayein', 'Delete backup'), style: TextStyle(color: Brand.crimson)),
            onTap: _delete,
          ),
        ],
        const Divider(),
        ListTile(
          enabled: _busy == null,
          leading: const Icon(Icons.save_alt_rounded),
          title: Text(tr('File mein backup', 'Back up to a file')),
          subtitle: Text(tr('Phone, computer, ya Google Drive jaisi jagah par khud save karein', 'Save it yourself on this device, or somewhere like Google Drive')),
          onTap: _saveFile,
        ),
        ListTile(
          enabled: _busy == null,
          leading: const Icon(Icons.file_open_rounded),
          title: Text(tr('File se chats wapas layein', 'Restore from a file')),
          onTap: _restoreFile,
        ),
        const Divider(),
        ListTile(
          leading: Icon(Icons.lock_rounded, color: Brand.mint),
          title: Text(tr('Sirf aap khol sakte hain', 'Only you can open it')),
          subtitle: Text(tr('Backup isi phone par aap ke password se encrypt hota hai. Naaksu ka server isay parh nahi sakta. '
              'Is mein messages, groups, contacts aur call log hain. Photos aur voice notes ki files nahi hotin.', 'The backup is encrypted on this phone with your password. The Naaksu server cannot read it. It holds messages, groups, contacts and the call log, but not photo and voice note files.')),
        ),
      ]),
    ));
  }
}
