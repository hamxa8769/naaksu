import 'package:material_ui/material_ui.dart';

import '../data/updater.dart';
import '../l10n.dart';
import '../theme.dart';
import 'logo.dart';

/// Asks before updating, shows what is new and the download progress.
Future<void> showUpdateDialog(BuildContext context, AppUpdate u, {bool forced = false}) => showDialog<void>(
      context: context,
      barrierDismissible: !forced,
      builder: (ctx) => PopScope(
        canPop: !forced,
        child: AlertDialog(
          icon: const Icon(Icons.system_update_rounded, color: Brand.crimson),
          title: Text(tr('Naya version: ${u.version}', 'New version: ${u.version}')),
          content: ValueListenableBuilder<double?>(
            valueListenable: Updater.progress,
            builder: (context, p, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (u.notes.isNotEmpty) Text(u.notes, style: const TextStyle(height: 1.4)),
              if (forced)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(tr('Ye version ab nahi chalega. Aage barhne ke liye update zaroori hai.', 'This version no longer works. Please update to continue.'),
                      style: const TextStyle(color: Brand.crimson, fontWeight: FontWeight.w600)),
                ),
              if (p != null) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(value: p),
                const SizedBox(height: 6),
                Text(tr('Download ho raha hai… ${(p * 100).round()}%', 'Downloading… ${(p * 100).round()}%')),
              ],
            ]),
          ),
          actions: [
            if (!forced) TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Baad mein', 'Later'))),
            ValueListenableBuilder<double?>(
              valueListenable: Updater.progress,
              builder: (context, p, _) => FilledButton(
                onPressed: p != null
                    ? null
                    : () async {
                        final why = await Updater.install(u);
                        if (why != null && ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(why)));
                      },
                child: Text(tr('Update karein', 'Update')),
              ),
            ),
          ],
        ),
      ),
    );

/// A strip at the top of the chat list while an update is waiting. The
/// installer downloads in the background; then one tap installs it.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppUpdate?>(
        valueListenable: Updater.available,
        builder: (context, u, _) => u == null
            ? const SizedBox.shrink()
            : ListenableBuilder(
                listenable: Listenable.merge([Updater.progress, Updater.ready]),
                builder: (context, _) {
                  final p = Updater.progress.value;
                  final ready = Updater.ready.value != null;
                  return Material(
                    color: Brand.mint.withValues(alpha: 0.14),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.system_update_rounded, color: Brand.mint),
                      title: Text(
                          ready
                              ? tr('Naya version (${u.version}) tayyar hai', 'New version (${u.version}) is ready')
                              : tr('Naaksu ka naya version (${u.version}) aa gaya', 'A new version of Naaksu (${u.version}) is out'),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: p == null
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(children: [
                                Expanded(child: LinearProgressIndicator(value: p)),
                                const SizedBox(width: 8),
                                Text('${(p * 100).round()}%'),
                              ]),
                            ),
                      trailing: p != null
                          ? null
                          : TextButton(
                              onPressed: () => ready ? _installNow(context, u) : showUpdateDialog(context, u),
                              child: Text(ready ? tr('Install', 'Install') : tr('Update', 'Update'))),
                      onTap: () => showUpdateDialog(context, u),
                    ),
                  );
                },
              ),
      );

  static Future<void> _installNow(BuildContext context, AppUpdate u) async {
    final why = await Updater.install(u);
    if (why != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(why)));
  }
}

/// Above the whole app: a version the server no longer supports must update first.
class UpdateGate extends StatelessWidget {
  final Widget child;
  const UpdateGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppUpdate?>(
        valueListenable: Updater.available,
        builder: (context, u, _) => FutureBuilder<bool>(
          future: u == null ? Future.value(false) : Updater.forced(u),
          builder: (context, forced) => Stack(children: [
            child,
            if (u != null && forced.data == true)
              Positioned.fill(
                child: Material(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: SafeArea(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const NaaksuLogo(size: 88),
                          const SizedBox(height: 20),
                          Text(tr('Update zaroori hai', 'Update required'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          Text(tr('Naaksu ka ye version ab kaam nahi karega. Naya version ${u.version} install karein.', 'This version of Naaksu no longer works. Install version ${u.version}.'),
                              textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: Brand.crimson),
                            onPressed: () => showUpdateDialog(context, u, forced: true),
                            icon: const Icon(Icons.system_update_rounded),
                            label: Text(tr('Update karein', 'Update')),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}
