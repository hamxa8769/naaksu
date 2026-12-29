import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';

import '../widgets/companion.dart';
import 'package:flutter/services.dart';

import '../data/db.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/photo_view.dart';
import '../widgets/profile_photo.dart';
import '../l10n.dart';
import 'chat_settings.dart';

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
  Future<bool?>? _quantum;
  bool? _blocked; // null until the server answers
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Services.of(context);
    if (_number == null) {
      _number = s.sync.e2e.safetyNumber(s.myId, widget.peerId);
      _quantum = s.sync.e2e.quantumSafe(widget.peerId);
      s.api.blocked().then((ids) {
        if (mounted) setState(() => _blocked = ids.contains(widget.peerId));
      }).catchError((_) {});
    }
  }

  static Map<String, String> get _reasons => {
    'spam': tr('Spam ya fazool messages', 'Spam or unwanted messages'),
    'scam': tr('Dhoka / fraud', 'Scam / fraud'),
    'harassment': tr('Tang karna ya dhamki', 'Harassment or threats'),
    'inappropriate': tr('Ghalat ya fahash content', 'Inappropriate or sexual content'),
    'other': tr('Kuch aur', 'Something else'),
  };

  Future<void> _report(String name) async {
    final s = Services.of(context);
    var reason = 'spam';
    var includeMessages = true;
    var alsoBlock = _blocked != true;
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('$name ko report karein', 'Report $name')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              RadioGroup<String>(
                groupValue: reason,
                onChanged: (v) => setState(() => reason = v ?? reason),
                child: Column(children: [
                  for (final e in _reasons.entries)
                    RadioListTile<String>(
                      value: e.key,
                      title: Text(e.value),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                ]),
              ),
              TextField(
                controller: note,
                maxLength: 500,
                maxLines: 2,
                decoration: InputDecoration(hintText: tr('Kuch aur batana chahein? (optional)', 'Anything to add? (optional)')),
              ),
              CheckboxListTile(
                value: includeMessages,
                onChanged: (v) => setState(() => includeMessages = v ?? false),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(tr('Is chat ke aakhri 5 messages saath bhejein', 'Include the last 5 messages of this chat')),
                subtitle: Text(tr('Naaksu messages khud nahi parh sakta. Sirf aap ki marzi se ye bheje jayenge.', 'Naaksu cannot read messages by itself. These are sent only if you choose to.')),
              ),
              CheckboxListTile(
                value: alsoBlock,
                onChanged: (v) => setState(() => alsoBlock = v ?? false),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(tr('$name ko block bhi karein', 'Also block $name')),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Rehne dein', 'Cancel'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.crimson),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Report'),
            ),
          ],
        ),
      ),
    );
    final noteText = note.text.trim();
    note.dispose();
    if (ok != true || !mounted) return;
    try {
      final msgs = !includeMessages
          ? const <Map<String, Object>>[]
          : [
              for (final m in await s.db.lastMessages(widget.peerId, 5))
                {'fromReported': !m.fromMe, 'text': AppDb.previewOf(m), 'ts': m.ts},
            ];
      await s.api.report(widget.peerId, reason, note: noteText, messages: msgs, block: alsoBlock);
      if (!mounted) return;
      if (alsoBlock) setState(() => _blocked = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Shukriya, report bhej di gayi. Hum ise dekhenge.', 'Thank you, your report was sent. We will look into it.'))),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Report nahi gayi: $e', 'Could not send the report: $e'))));
    }
  }

  Future<void> _toggleBlock(String name) async {
    final s = Services.of(context);
    final block = !(_blocked ?? false);
    if (block) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('$name ko block karein?', 'Block $name?')),
          content: Text(tr('Block karne ke baad in ke messages aur calls aap tak nahi aayenge, '
              'aur ye aap ka online status nahi dekh sakenge. Inhein pata nahi chalega.', 'After blocking, you will not get their messages or calls, and they cannot see when you are online. They are not told.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nahi', 'No'))),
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
    MascotTopics.at(context, 'contact');
    final s = Services.of(context);
    final c = Theme.of(context).extension<ChatColors>()!;
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: const Text('Contact info')),
      body: StreamBuilder<Contact?>(
        stream: s.db.watchContact(widget.peerId),
        builder: (context, snap) {
          final contact = snap.data;
          final name = (contact?.name.isNotEmpty ?? false) ? contact!.name : (contact?.phone ?? '');
          return ListView(padding: const EdgeInsets.all(24), children: [
            Center(
              child: GestureDetector(
                onTap: (contact?.photo ?? '').isEmpty ? null : () => openPhoto(context, name, PhotoCache.load(contact!.photo)),
                child: Hero(tag: 'avatar-${widget.peerId}', child: Avatar(name: name, seed: widget.peerId, size: 88, photo: contact?.photo ?? '')),
              ),
            ),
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
                    tr('Is chat ke messages end-to-end encrypted hain (Signal protocol). '
                    'Sirf aap aur $name inhein parh sakte hain. Naaksu ka server bhi nahi.', 'Messages in this chat are end-to-end encrypted (Signal protocol). Only you and $name can read them. Not even the Naaksu server can.'),
                    style: const TextStyle(height: 1.4),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            QuantumTile(safe: _quantum!, name: name),
            const SizedBox(height: 8),
            ChatSettingsSection(chatId: widget.peerId, title: name, padding: EdgeInsets.zero),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: _blocked != null && !_busy,
              leading: Icon(_blocked == true ? Icons.check_circle_outline_rounded : Icons.block_rounded,
                  color: _blocked == true ? Brand.mint : Brand.crimson),
              title: Text(
                _blocked == true ? tr('$name ko unblock karein', 'Unblock $name') : tr('$name ko block karein', 'Block $name'),
                style: TextStyle(color: _blocked == true ? null : Brand.crimson, fontWeight: FontWeight.w600),
              ),
              subtitle: _blocked == true ? Text(tr('Abhi blocked: in ke messages aap tak nahi aate', 'Blocked: you do not get their messages')) : null,
              onTap: () => _toggleBlock(name),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.flag_outlined, color: Brand.crimson),
              title: Text(tr('$name ko report karein', 'Report $name'),
                  style: const TextStyle(color: Brand.crimson, fontWeight: FontWeight.w600)),
              onTap: () => _report(name),
            ),
            const Divider(),
            const SizedBox(height: 16),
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
                    tr('Pehla message bhejne ya aane ke baad safety number yahan dikhega.', 'The safety number shows here after the first message.'),
                    style: TextStyle(color: c.meta),
                  );
                }
                return _NumberGrid(number: n);
              },
            ),
            const SizedBox(height: 16),
            Text(
              tr('$name ke saath ye number milayein: saamne baith kar ya call par. Dono taraf '
              'same number ho to aap ki baat-cheet mehfooz hai. Number badal jaye to chat mein '
              'notice aata hai, aur dobara milana behtar hai.', 'Compare this number with $name, in person or on a call. If both sides see the same number, your conversation is secure. If it ever changes you will see a notice in the chat, and it is best to compare again.'),
              style: TextStyle(color: c.meta, height: 1.4),
            ),
          ]);
        },
      ),
    ));
  }
}

/// Whether this chat is protected against a future quantum computer.
class QuantumTile extends StatelessWidget {
  final Future<bool?> safe;
  final String name;
  const QuantumTile({super.key, required this.safe, required this.name});

  @override
  Widget build(BuildContext context) => FutureBuilder<bool?>(
        future: safe,
        builder: (context, snap) {
          final v = snap.data;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: Icon(Icons.shield_moon_rounded, color: v == true ? Brand.mint : Theme.of(context).extension<ChatColors>()!.meta),
            title: Text(v == true ? tr('Quantum security on hai', 'Quantum security is on') : 'Quantum security'),
            subtitle: Text(switch (v) {
              true => tr('Aaj koi ye messages record kar le to kal ka quantum computer bhi inhein nahi khol sakega (ML-KEM-768).',
                  'If someone records these messages today, a quantum computer cannot open them later either (ML-KEM-768).'),
              false => tr('$name ki app update hote hi khud on ho jayegi. Tab tak aam end-to-end encryption hai.',
                  'Turns on by itself once $name updates the app. Until then the usual end-to-end encryption protects you.'),
              null => tr('Pehle message ke baad yahan dikhegi.', 'Shows here after the first message.'),
            }),
          );
        },
      );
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
              SnackBar(content: Text(tr('Safety number copy ho gaya', 'Safety number copied')), behavior: SnackBarBehavior.floating),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copy'),
        ),
      ),
    ]);
  }
}
