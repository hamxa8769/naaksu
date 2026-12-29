import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/rich.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import '../screens/group.dart' show fullTime;
import 'common.dart';

/// An event in a chat: what, when, where, and who comes.
class EventCard extends StatelessWidget {
  final Message m;
  final ChatEvent event;
  final Color meta;
  const EventCard({super.key, required this.m, required this.event, required this.meta});

  Future<void> _answer(BuildContext context, List<int> now, int a) async {
    final s = Services.of(context);
    final next = a == ChatEvent.plusOne
        ? (now.contains(a) ? [ChatEvent.going] : [ChatEvent.going, ChatEvent.plusOne])
        : (now.contains(a) ? <int>[] : [a]);
    await s.sync.vote(m.chatId, m.id, next);
    // Coming: this phone reminds me half an hour before.
    final id = 'event-${m.id}';
    final at = DateTime.fromMillisecondsSinceEpoch(event.at).subtract(const Duration(minutes: 30));
    final coming = next.contains(ChatEvent.going) || next.contains(ChatEvent.maybe);
    if (coming && at.isAfter(DateTime.now())) {
      await s.tasks.remind(id, '📅 ${event.name} · ${bubbleTime(event.at)}${event.place.isEmpty ? '' : ' · ${event.place}'}', at);
    } else {
      await s.tasks.remove(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final over = DateTime.now().millisecondsSinceEpoch > event.at + const Duration(hours: 3).inMilliseconds;
    final d = DateTime.fromMillisecondsSinceEpoch(event.at);
    return StreamBuilder<Map<String, List<int>>>(
      stream: s.db.watchVotes(m.id),
      builder: (context, snap) {
        final votes = snap.data ?? const <String, List<int>>{};
        final mine = votes[s.myId] ?? const <int>[];
        final sure = votes.values.where((v) => v.contains(ChatEvent.going));
        final n = sure.length + sure.where((v) => v.contains(ChatEvent.plusOne)).length;
        Widget line(IconData icon, String text) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 17, color: meta), const SizedBox(width: 6), Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5)))]),
            );
        Widget chip(int a, String label) => ChoiceChip(
              label: Text(label, style: const TextStyle(fontSize: 13)),
              visualDensity: VisualDensity.compact,
              showCheckmark: false,
              selected: mine.contains(a),
              selectedColor: Brand.mint.withValues(alpha: 0.35),
              onSelected: over ? null : (_) => _answer(context, mine, a),
            );
        return SizedBox(
          width: 264,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 46,
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(color: Brand.crimson, borderRadius: BorderRadius.circular(10)),
                child: Column(children: [
                  Text('${d.day}', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, height: 1.1)),
                  Text(MaterialLocalizations.of(context).formatShortMonthDay(d).replaceAll(RegExp(r'[\d\s,.]'), ''), style: const TextStyle(color: Colors.white, fontSize: 11)),
                ]),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(event.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            ]),
            line(Icons.schedule_rounded, fullTime(event.at)),
            if (event.place.isNotEmpty) line(Icons.place_outlined, event.place),
            if (event.details.isNotEmpty) line(Icons.notes_rounded, event.details),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 2, children: [
              chip(ChatEvent.going, tr('Aaunga/aaungi', 'Going')),
              chip(ChatEvent.maybe, tr('Shayad', 'Maybe')),
              chip(ChatEvent.no, tr('Nahi', 'Can\'t go')),
              if (mine.contains(ChatEvent.going)) chip(ChatEvent.plusOne, tr('+1 saath', '+1 guest')),
            ]),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
              onPressed: votes.isEmpty ? null : () => _who(context, votes),
              child: Text(over ? tr('Event ho chuka · $n log', 'Event is over · $n people') : tr('$n log aa rahe hain · Tafseel', '$n going · See who')),
            ),
          ]),
        );
      },
    );
  }

  void _who(BuildContext context, Map<String, List<int>> votes) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
            for (final (a, label) in [(ChatEvent.going, tr('Aa rahe hain', 'Going')), (ChatEvent.maybe, tr('Shayad', 'Maybe')), (ChatEvent.no, tr('Nahi aa rahe', 'Can\'t go'))])
              if (votes.values.any((v) => v.contains(a))) ...[
                ListTile(dense: true, title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
                for (final e in votes.entries.where((e) => e.value.contains(a))) PersonName(userId: e.key, note: e.value.contains(ChatEvent.plusOne) ? '+1' : ''),
              ],
          ]),
        ),
      );
}

/// A person in a list of answers.
class PersonName extends StatelessWidget {
  final String userId, note;
  const PersonName({super.key, required this.userId, this.note = ''});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return FutureBuilder<Contact?>(
      future: s.db.contact(userId),
      builder: (context, c) {
        final name = userId == s.myId ? tr('Aap', 'You') : ((c.data?.name.isNotEmpty ?? false) ? c.data!.name : (c.data?.phone ?? ''));
        return ListTile(dense: true, leading: Avatar(name: name, seed: userId, size: 34, photo: c.data?.photo ?? ''), title: Text(name), trailing: note.isEmpty ? null : Text(note));
      },
    );
  }
}

Future<ChatEvent?> createEvent(BuildContext context) => showDialog<ChatEvent>(context: context, builder: (_) => const _EventDialog());

/// A day and an hour from now on; null if not chosen.
Future<DateTime?> pickDayAndTime(BuildContext context, {DateTime? initial}) async {
  final now = DateTime.now();
  final from = initial ?? now.add(const Duration(hours: 1));
  final day = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 730)), initialDate: from);
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(from));
  if (time == null || !context.mounted) return null;
  final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
  if (at.isAfter(DateTime.now())) return at;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Woh waqt guzar chuka hai', 'That time has already passed'))));
  return null;
}

class _EventDialog extends StatefulWidget {
  const _EventDialog();

  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  final _name = TextEditingController(), _details = TextEditingController(), _place = TextEditingController();
  DateTime? _at;

  @override
  void dispose() {
    _name.dispose();
    _details.dispose();
    _place.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Event banayein', 'Create event')),
        content: SizedBox(
          width: 360,
          child: ListView(shrinkWrap: true, children: [
            TextField(controller: _name, autofocus: true, maxLength: 80, decoration: InputDecoration(labelText: tr('Kya hai?', 'Event name')), onChanged: (_) => setState(() {})),
            TextField(controller: _details, maxLength: 200, minLines: 1, maxLines: 3, decoration: InputDecoration(labelText: tr('Tafseel (zaroori nahi)', 'Details (optional)'))),
            TextField(controller: _place, maxLength: 120, decoration: InputDecoration(labelText: tr('Jagah (zaroori nahi)', 'Place (optional)'))),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_rounded),
              title: Text(_at == null ? tr('Din aur waqt chunein', 'Pick a day and time') : fullTime(_at!.millisecondsSinceEpoch)),
              onTap: () async {
                final at = await pickDayAndTime(context, initial: _at);
                if (at != null && mounted) setState(() => _at = at);
              },
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Rehne dein', 'Cancel'))),
          FilledButton(
            onPressed: _name.text.trim().isEmpty || _at == null
                ? null
                : () => Navigator.pop(context, ChatEvent(_name.text.trim(), _at!.millisecondsSinceEpoch, details: _details.text.trim(), place: _place.text.trim())),
            child: Text(tr('Bhejein', 'Send')),
          ),
        ],
      );
}
