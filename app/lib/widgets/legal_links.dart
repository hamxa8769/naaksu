import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../l10n.dart';

/// Opens the server's public Privacy Policy or Terms page in the browser.
Future<void> openLegalPage(BuildContext context, String page) async {
  final ok = await launchUrl(Config.api('/$page'), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Page nahi khul saka: ${Config.api('/$page')}')),
    );
  }
}

/// "Shara'it · Privacy policy" links, used on the welcome screen.
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});

  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    );
    return Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
      TextButton(style: style, onPressed: () => openLegalPage(context, 'terms'), child: Text(tr("Shara'it", 'Terms'))),
      const Text('·'),
      TextButton(style: style, onPressed: () => openLegalPage(context, 'privacy'), child: const Text('Privacy policy')),
    ]);
  }
}
