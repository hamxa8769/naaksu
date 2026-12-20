import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../l10n.dart';

/// Lets a signed-out user point the app at another Naaksu server, such as one
/// running on their own computer. Returns true if the server was changed.
Future<bool> askServer(BuildContext context) async =>
    await showDialog<bool>(context: context, builder: (_) => const _ServerDialog()) ?? false;

class _ServerDialog extends StatefulWidget {
  const _ServerDialog();

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  final _address = TextEditingController(text: Config.isBuiltInServer ? '' : Uri.parse(Config.server).authority);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _use() async {
    final server = Config.parseServer(_address.text);
    if (server == null) {
      return setState(() => _error = tr('Pata theek nahi. Misal: 192.168.1.12:8080', 'That address does not look right. Example: 192.168.1.12:8080'));
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var ok = false;
    try {
      // Only a Naaksu server knows this page.
      final r = await http.get(Uri.parse('$server/v1/auth/methods')).timeout(const Duration(seconds: 8));
      ok = r.statusCode == 200 && r.body.contains('"email"');
    } catch (_) {}
    if (!mounted) return;
    if (!ok) {
      return setState(() {
        _busy = false;
        // On a phone, "localhost" is the phone itself: an easy mistake.
        final phone = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
        _error = phone && const ['localhost', '127.0.0.1'].contains(Uri.parse(server).host)
            ? tr('Phone par localhost nahi chalta. Server wali window mein PHONE ke saamne likha pata likhein, jaise 192.168.1.12:8080',
                'localhost does not work on a phone. Enter the address shown next to PHONE in the server window, like 192.168.1.12:8080')
            : tr('$server par Naaksu ka server nahi mila. Kya woh chal raha hai, aur phone usi WiFi par hai?',
                'No Naaksu server found at $server. Is it running, and is the phone on the same WiFi?');
      });
    }
    await Config.setServer(server);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Server ka pata', 'Server address')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Testing ke liye, jaise apne computer par chalta server. Aam istemal mein isay na badlein. '
              'Sirf us server ka pata likhein jis par aap ko bharosa hai.',
              'For testing, such as a server on your own computer. Leave it alone for normal use. '
              'Only enter a server you trust.')),
          const SizedBox(height: 14),
          TextField(
            controller: _address,
            autofocus: true,
            autocorrect: false,
            keyboardType: TextInputType.url,
            onSubmitted: (_) => _busy ? null : _use(),
            decoration: InputDecoration(hintText: 'localhost:8080', errorText: _error, errorMaxLines: 4, prefixIcon: const Icon(Icons.dns_rounded)),
          ),
        ]),
        actions: [
          if (!Config.isBuiltInServer)
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      await Config.setServer(null);
                      if (context.mounted) Navigator.pop(context, true);
                    },
              child: Text(tr('Asli server', 'Default server')),
            ),
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Rehne dein', 'Cancel'))),
          FilledButton(onPressed: _busy ? null : _use, child: Text(_busy ? tr('Dekh rahe hain…', 'Checking…') : tr('Jorein', 'Connect'))),
        ],
      );
}
