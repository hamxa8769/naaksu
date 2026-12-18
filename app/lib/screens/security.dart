import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/db.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Shows the safety number for one chat. Both people see the same 60 digits;
/// comparing them in person or on a call proves that the keys are really
/// theirs and nobody sits in the middle.
class SecurityScreen extends StatefulWidget {
  final String peerId;
  const SecurityScreen({super.key, required this.peerId});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  Future<String?>? _number;
  bool? _blocked; // null until the server answers
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Services.of(context);
    if (_number == null) {
      _number = s.sync.e2e.safetyNumber(s.myId, widget.peerId);
      s.api.blocked().then((ids) {
        if (mounted) setState(() => _blocked = ids.contains(widget.peerId));
      }).catchError((_) {});
    }
  }

  Future<void> _toggleBlock(String name) async {
    final s = Services.of(context);
    final block = !(_blocked ?? false);
    if (block) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('$name ko block karein?'),
          content: const Text('Block karne ke baad in ke messages aur calls aap tak nahi aayenge, '
              'aur ye aap ka online status nahi dekh sakenge. Inhein pata nahi chalega.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nahi')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.crimson),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Block'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await s.api.setBlocked(widget.peerId, block);
      if (mounted) setState(() => _blocked = block);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final c = Theme.of(context).extension<ChatColors>()!;
    return Scaffold(
      appBar: AppBar(title: const Text('Encryption')),
      body: StreamBuilder<Contact?>(
        stream: s.db.watchContact(widget.peerId),
        builder: (context, snap) {
          final contact = snap.data;
          final name = (contact?.name.isNotEmpty ?? false) ? contact!.name : (contact?.phone ?? '');
          return ListView(padding: const EdgeInsets.all(24), children: [
            Center(child: Hero(tag: 'avatar-${widget.peerId}', child: Avatar(name: name, seed: widget.peerId, size: 88, photo: contact?.photo ?? ''))),
            const SizedBox(height: 12),
            Text(name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            if (contact?.phone.isNotEmpty ?? false)
              Text(contact!.phone, textAlign: TextAlign.center, style: TextStyle(color: c.meta)),
            if (contact?.about.isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(contact!.about, textAlign: TextAlign.center, style: const TextStyle(fontStyle: FontStyle.italic)),
              ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.incoming, borderRadius: BorderRadius.circular(16)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.lock_rounded, color: Brand.mint),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Is chat ke messages end-to-end encrypted hain (Signal protocol). '
                    'Sirf aap aur $name inhein parh sakte hain. Naaksu ka server bhi nahi.',
                    style: const TextStyle(height: 1.4),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 24),
            const Text('Safety number', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            FutureBuilder<String?>(
              future: _number,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final n = snap.data;
                if (n == null) {
                  return Text(
                    'Pehla message bhejne ya aane ke baad safety number yahan dikhega.',
                    style: TextStyle(color: c.meta),
                  );
                }
                return _NumberGrid(number: n);
              },
            ),
            const SizedBox(height: 16),
            Text(
              '$name ke saath ye number milayein: saamne baith kar ya call par. Dono taraf '
              'same number ho to aap ki baat-cheet mehfooz hai. Number badal jaye to chat mein '
              'notice aata hai, aur dobara milana behtar hai.',
              style: TextStyle(color: c.meta, height: 1.4),
            ),
            const SizedBox(height: 24),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: _blocked != null && !_busy,
              leading: Icon(_blocked == true ? Icons.check_circle_outline_rounded : Icons.block_rounded,
                  color: _blocked == true ? Brand.mint : Brand.crimson),
              title: Text(
                _blocked == true ? '$name ko unblock karein' : '$name ko block karein',
                style: TextStyle(color: _blocked == true ? null : Brand.crimson, fontWeight: FontWeight.w600),
              ),
              subtitle: _blocked == true ? const Text('Abhi blocked: in ke messages aap tak nahi aate') : null,
              onTap: () => _toggleBlock(name),
            ),
          ]);
        },
      ),
    );
  }
}

class _NumberGrid extends StatelessWidget {
  final String number;
  const _NumberGrid({required this.number});

  @override
  Widget build(BuildContext context) {
    final groups = [for (var i = 0; i + 5 <= number.length; i += 5) number.substring(i, i + 5)];
    return Column(children: [
      Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 18,
          runSpacing: 12,
          children: [
            for (final g in groups)
              SizedBox(
                width: 64,
                child: Text(
                  g,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontFeatures: [FontFeature.tabularFigures()], letterSpacing: 1),
                ),
              ),
          ],
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: groups.join(' ')));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Safety number copy ho gaya'), behavior: SnackBarBehavior.floating),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copy'),
        ),
      ),
    ]);
  }
}
