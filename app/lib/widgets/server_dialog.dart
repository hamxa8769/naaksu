import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/find_server.dart';
import '../l10n.dart';
import '../theme.dart';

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
  bool _searching = FindServer.canScan;
  List<String> _found = const [];

  @override
  void initState() {
    super.initState();
    if (_searching) _search();
  }

  /// Looks on the WiFi, so the address need not be typed.
  Future<void> _search() async {
    setState(() => _searching = true);
    var found = const <String>[];
    try {
      found = await FindServer.scan();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _found = found;
      _searching = false;
    });
  }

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
    final ok = await FindServer.isNaaksu(server, wait: const Duration(seconds: 8));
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
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Testing ke liye, jaise apne computer par chalta server. Aam istemal mein isay na badlein. '
              'Sirf us server ka pata likhein jis par aap ko bharosa hai.',
              'For testing, such as a server on your own computer. Leave it alone for normal use. '
              'Only enter a server you trust.')),
          if (!kIsWeb) ...[
            const SizedBox(height: 12),
            if (_searching)
              Row(children: [
                const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Expanded(child: Text(tr('Is WiFi par server dhoond rahe hain…', 'Looking for a server on this WiFi…'))),
              ])
            else ...[
              for (final s in _found)
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.wifi_tethering_rounded, color: Brand.mint),
                    title: Text(Uri.parse(s).authority, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(tr('Mil gaya! Jurne ke liye tap karein', 'Found it! Tap to connect')),
                    onTap: _busy
                        ? null
                        : () {
                            _address.text = Uri.parse(s).authority;
                            _use();
                          },
                  ),
                ),
              if (_found.isEmpty)
                Text(tr('Is WiFi par koi server nahi mila. Computer par local-server.bat chal raha ho, aur phone usi WiFi par ho.',
                    'No server found on this WiFi. local-server.bat must be running on the computer, and the phone on the same WiFi.')),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: _search, icon: const Icon(Icons.refresh_rounded), label: Text(tr('Dobara dhoondein', 'Search again'))),
              ),
            ],
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _address,
            autocorrect: false,
            keyboardType: TextInputType.url,
            onSubmitted: (_) => _busy ? null : _use(),
            decoration: InputDecoration(hintText: 'localhost:8080', errorText: _error, errorMaxLines: 4, prefixIcon: const Icon(Icons.dns_rounded)),
          ),
        ])),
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
