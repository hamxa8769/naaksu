import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/media.dart';
import '../data/rich.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import 'common.dart';
import 'event_card.dart';
import 'media_widgets.dart';
import 'naaksu_stickers.dart';
import '../screens/group.dart' show askText, fullTime;

// =====================================================================
// In a chat
// =====================================================================

class LocationCard extends StatelessWidget {
  final Place place;
  final Color meta;
  const LocationCard({super.key, required this.place, required this.meta});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => launchUrl(place.mapUrl, mode: LaunchMode.externalApplication),
        child: Container(
          width: 240,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: const Color(0xFF2BB673), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.location_on_rounded, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(place.name.isNotEmpty ? place.name : tr('Location', 'Location'), style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${place.lat.toStringAsFixed(5)}, ${place.lng.toStringAsFixed(5)}', style: TextStyle(fontSize: 12, color: meta)),
                Text(tr('Map mein kholein', 'Open in maps'), style: const TextStyle(fontSize: 12.5, color: Brand.crimson, fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ),
      );
}

class ContactCard extends StatelessWidget {
  final SharedContact contact;
  final Color meta;
  final VoidCallback onMessage;
  const ContactCard({super.key, required this.contact, required this.meta, required this.onMessage});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 240,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Avatar(name: contact.name, seed: contact.id, size: 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(contact.name, style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (contact.handle.isNotEmpty) Text(contact.handle, style: TextStyle(fontSize: 12, color: meta), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ]),
          const Divider(height: 14),
          TextButton(onPressed: onMessage, child: Text(tr('Message karein', 'Message'))),
        ]),
      );
}

/// A poll with live results; tap an option to vote (again to take it back).
class PollCard extends StatelessWidget {
  final Message m;
  final Poll poll;
  final Color meta;
  const PollCard({super.key, required this.m, required this.poll, required this.meta});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return StreamBuilder<Map<String, List<int>>>(
      stream: s.db.watchVotes(m.id),
      builder: (context, snap) {
        final votes = snap.data ?? const {};
        final mine = votes[s.myId] ?? const <int>[];
        final counts = List.filled(poll.options.length, 0);
        for (final v in votes.values) {
          for (final o in v) {
            if (o < counts.length) counts[o]++;
          }
        }
        final voters = votes.length;
        final over = poll.over();
        return SizedBox(
          width: 260,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(poll.question, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
            const SizedBox(height: 2),
            Text(
              over
                  ? tr('Voting khatam', 'Voting has ended')
                  : [
                      poll.multi ? tr('Ek se zyada chun sakte hain', 'Select one or more') : tr('Ek chunein', 'Select one'),
                      if (poll.endsAt > 0) tr('${fullTime(poll.endsAt)} tak', 'until ${fullTime(poll.endsAt)}'),
                      if (poll.secret) tr('naam chhupe', 'names hidden'),
                    ].join(' · '),
              style: TextStyle(fontSize: 12, color: meta),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < poll.options.length; i++)
              InkWell(
                onTap: over ? null : () {
                  final next = poll.multi ? (mine.contains(i) ? (List.of(mine)..remove(i)) : [...mine, i]) : (mine.contains(i) ? <int>[] : [i]);
                  s.sync.vote(m.chatId, m.id, next);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(mine.contains(i) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 20, color: mine.contains(i) ? Brand.mint : meta),
                      const SizedBox(width: 8),
                      Expanded(child: Text(poll.options[i])),
                      Text('${counts[i]}', style: TextStyle(color: meta, fontWeight: FontWeight.w600)),
                    ]),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(left: 28),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: voters == 0 ? 0 : counts[i] / voters,
                          minHeight: 6,
                          color: Brand.mint,
                          backgroundColor: meta.withValues(alpha: 0.18),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: poll.secret ? null : () => _showVotes(context, votes),
              child: Text(poll.secret ? tr('$voters ne vote diya', '$voters voted') : tr('$voters ne vote diya · Tafseel', '$voters voted · View votes')),
            ),
          ]),
        );
      },
    );
  }

  void _showVotes(BuildContext context, Map<String, List<int>> votes) {
    final s = Services.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (var i = 0; i < poll.options.length; i++) ...[
            ListTile(title: Text(poll.options[i], style: const TextStyle(fontWeight: FontWeight.w700)), trailing: Text('${votes.values.where((v) => v.contains(i)).length}')),
            for (final e in votes.entries.where((e) => e.value.contains(i)))
              FutureBuilder<Contact?>(
                future: s.db.contact(e.key),
                builder: (context, c) => ListTile(
                  dense: true,
                  leading: const SizedBox(width: 8),
                  title: Text(e.key == s.myId ? tr('Aap', 'You') : ((c.data?.name.isNotEmpty ?? false) ? c.data!.name : (c.data?.phone ?? ''))),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

/// A sticker made from a photo.
class PhotoSticker extends StatefulWidget {
  final MediaRef media;
  const PhotoSticker({super.key, required this.media});

  @override
  State<PhotoSticker> createState() => _PhotoStickerState();
}

class _PhotoStickerState extends State<PhotoSticker> {
  Future<Uint8List>? _bytes;

  @override
  Widget build(BuildContext context) {
    final store = Services.of(context).sync.media;
    return SizedBox.square(
      dimension: 160,
      child: FutureBuilder<Uint8List>(
        future: _bytes ??= store.bytes(widget.media),
        initialData: store.peek(widget.media),
        builder: (context, snap) => snap.hasData
            ? Image.memory(snap.data!, fit: BoxFit.contain, gaplessPlayback: true, semanticLabel: 'Sticker')
            : Center(child: snap.hasError ? const Icon(Icons.broken_image_outlined, size: 40) : const CircularProgressIndicator(strokeWidth: 2.4)),
      ),
    );
  }
}

/// Words as a sticker: big, tilted, outlined.
class TextSticker extends StatelessWidget {
  static const colors = [Color(0xFFE63946), Color(0xFF2EC4A6), Color(0xFFFFB300), Color(0xFF5C7CFA), Color(0xFFF06595), Color(0xFF212529)];
  final String text;
  final int color;
  const TextSticker({super.key, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = colors[color.abs() % colors.length];
    final size = text.length < 8 ? 44.0 : (text.length < 20 ? 32.0 : 23.0);
    TextStyle style(Paint? stroke) => TextStyle(fontSize: size, height: 1.12, fontWeight: FontWeight.w900, letterSpacing: -0.5, foreground: stroke, color: stroke == null ? c : null);
    return Transform.rotate(
      angle: -0.05,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 210),
        padding: const EdgeInsets.all(12),
        child: Stack(alignment: Alignment.center, children: [
          ExcludeSemantics(
            child: Text(text,
                textAlign: TextAlign.center,
                style: style(Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeJoin = StrokeJoin.round
                  ..strokeWidth = 9
                  ..color = Colors.white)),
          ),
          Text(text, textAlign: TextAlign.center, style: style(null)),
        ]),
      ),
    );
  }
}

class StickerView extends StatelessWidget {
  final Sticker sticker;
  const StickerView({super.key, required this.sticker});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(4),
        child: sticker.photo != null
            ? PhotoSticker(media: sticker.photo!)
            : sticker.text != null
                ? TextSticker(text: sticker.text!, color: sticker.color)
                : sticker.naaksu != null ? NaaksuStickerView(id: sticker.naaksu!) : Text(sticker.emoji, style: const TextStyle(fontSize: 96, height: 1.1)),
      );
}

/// The page a link points to: title, description and picture.
class LinkPreviewCard extends StatelessWidget {
  final LinkPreview p;
  final Color meta;
  const LinkPreviewCard({super.key, required this.p, required this.meta});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => launchUrl(Uri.parse(p.url), mode: LaunchMode.externalApplication),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(10)),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (smallPicture(p.image) case final picture?)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: Image.memory(picture, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (p.description.isNotEmpty) Text(p.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: meta)),
                Text(Uri.tryParse(p.url)?.host ?? '', style: TextStyle(fontSize: 12, color: meta)),
              ]),
            ),
          ]),
        ),
      );
}

// =====================================================================
// Making them
// =====================================================================

Future<Poll?> createPoll(BuildContext context) => showDialog<Poll>(context: context, builder: (_) => const _PollDialog());

class _PollDialog extends StatefulWidget {
  const _PollDialog();

  @override
  State<_PollDialog> createState() => _PollDialogState();
}

class _PollDialogState extends State<_PollDialog> {
  final _q = TextEditingController();
  final _opts = [TextEditingController(), TextEditingController()];
  bool _multi = false, _secret = false;
  DateTime? _end;

  @override
  void dispose() {
    _q.dispose();
    for (final c in _opts) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filled = _opts.where((c) => c.text.trim().isNotEmpty).length;
    return AlertDialog(
      title: Text(tr('Poll banayein', 'Create poll')),
      content: SizedBox(
        width: 360,
        child: ListView(shrinkWrap: true, children: [
          TextField(controller: _q, autofocus: true, decoration: InputDecoration(labelText: tr('Sawal', 'Question')), onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          for (var i = 0; i < _opts.length; i++)
            TextField(
              controller: _opts[i],
              decoration: InputDecoration(labelText: tr('Option ${i + 1}', 'Option ${i + 1}')),
              onChanged: (_) => setState(() {
                if (i == _opts.length - 1 && _opts[i].text.isNotEmpty && _opts.length < 12) _opts.add(TextEditingController());
              }),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Ek se zyada jawab', 'Allow multiple answers')),
            value: _multi,
            onChanged: (v) => setState(() => _multi = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Vote dene walon ke naam chhupayein', 'Hide who voted')),
            value: _secret,
            onChanged: (v) => setState(() => _secret = v),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Voting kab khatam ho', 'Voting ends')),
            subtitle: Text(_end == null ? tr('Kabhi nahi', 'Never') : fullTime(_end!.millisecondsSinceEpoch)),
            trailing: _end == null ? null : IconButton(tooltip: tr('Hatayein', 'Remove'), icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _end = null)),
            onTap: () async {
              final at = await pickDayAndTime(context, initial: _end);
              if (at != null && mounted) setState(() => _end = at);
            },
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Rehne dein', 'Cancel'))),
        FilledButton(
          onPressed: _q.text.trim().isEmpty || filled < 2
              ? null
              : () => Navigator.pop(context, Poll(_q.text.trim(), [for (final c in _opts) if (c.text.trim().isNotEmpty) c.text.trim()],
                  multi: _multi, secret: _secret, endsAt: _end?.millisecondsSinceEpoch ?? 0)),
          child: Text(tr('Bhejein', 'Send')),
        ),
      ],
    );
  }
}

/// Picks one of my Naaksu contacts to share.
Future<SharedContact?> pickContactToShare(BuildContext context) async {
  final s = Services.of(context);
  final ids = await s.db.contactIds();
  final contacts = <Contact>[];
  for (final id in ids) {
    final c = await s.db.contact(id);
    if (c != null) contacts.add(c);
  }
  if (!context.mounted) return null;
  return showModalBottomSheet<SharedContact>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: contacts.isEmpty
          ? Padding(padding: const EdgeInsets.all(24), child: Text(tr('Abhi koi contact nahi', 'No contacts yet')))
          : ListView(shrinkWrap: true, children: [
              for (final c in contacts)
                ListTile(
                  leading: Avatar(name: c.name, seed: c.id, size: 40, photo: c.photo),
                  title: Text(c.name.isNotEmpty ? c.name : c.phone),
                  subtitle: Text(c.phone),
                  onTap: () => Navigator.pop(ctx, SharedContact(c.id, c.name.isNotEmpty ? c.name : c.phone, c.phone)),
                ),
            ]),
    ),
  );
}

/// "Schedule message": the text and when.
Future<(String, DateTime)?> askSchedule(BuildContext context, {String initial = ''}) async {
  final text = await askText(context, title: tr('Baad mein bhejne wala message', 'Message to send later'), initial: initial);
  if (text == null || text.trim().isEmpty || !context.mounted) return null;
  final at = await askWhen(context);
  return at == null ? null : (text.trim(), at);
}

/// When to send: a few usual times, or any day and hour.
Future<DateTime?> askWhen(BuildContext context, {String? title, String? note}) async {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final hour = now.add(const Duration(hours: 1));
  final evening = today.add(const Duration(hours: 21));
  final morning = DateTime(now.year, now.month, now.day + 1, 9);
  final pick = await showModalBottomSheet<DateTime>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true, // all of it also on a phone on its side
    builder: (ctx) {
      Widget row(IconData icon, String text, DateTime at, {bool time = true}) => ListTile(
            leading: Icon(icon),
            title: Text(text),
            trailing: time ? Text(bubbleTime(at.millisecondsSinceEpoch)) : null,
            onTap: () => Navigator.pop(ctx, at),
          );
      return SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(title: Text(title ?? tr('Message kab bhejein?', 'Schedule message'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
          row(Icons.timelapse_rounded, tr('Ek ghante baad', 'In one hour'), hour),
          if (evening.isAfter(hour)) row(Icons.nights_stay_outlined, tr('Aaj raat', 'Tonight'), evening),
          row(Icons.wb_sunny_outlined, tr('Kal subah', 'Tomorrow morning'), morning),
          row(Icons.edit_calendar_rounded, tr('Khud waqt chunein…', 'Pick a date and time…'), today, time: false),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              note ?? tr('Us waqt Naaksu chal raha ho aur internet ho; warna app khulte hi chala jayega.', 'Naaksu must be running and online then; otherwise it goes out as soon as you open the app.'),
              style: TextStyle(fontSize: 12.5, color: Theme.of(ctx).hintColor),
            ),
          ),
        ]),
      );
    },
  );
  if (pick != today) return pick;
  if (!context.mounted) return null;
  return pickDayAndTime(context, initial: now.add(const Duration(minutes: 10)));
}

class ScheduledSheet extends StatelessWidget {
  final String chatId;
  const ScheduledSheet({super.key, required this.chatId});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return SafeArea(
      child: StreamBuilder<List<ScheduledData>>(
        stream: s.db.watchScheduled(chatId),
        builder: (context, snap) {
          final list = snap.data ?? const <ScheduledData>[];
          return ListView(shrinkWrap: true, children: [
            ListTile(title: Text(tr('Scheduled messages', 'Scheduled messages'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
            if (list.isEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(tr('Koi message schedule nahi', 'No scheduled messages'))),
            for (final m in list)
              ListTile(
                leading: const Icon(Icons.schedule_send_rounded),
                title: Text(m.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(_when(m.sendAt)),
                trailing: IconButton(tooltip: tr('Cancel', 'Cancel'), icon: const Icon(Icons.close_rounded), onPressed: () => s.db.removeScheduled(m.id)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(tr('Waqt aane par message chala jayega, bas app us waqt (ya us ke baad) khuli ho.', 'They are sent at that time, as long as the app is open then (or later).'),
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
            ),
          ]);
        },
      ),
    );
  }

  static String _when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.day}/${d.month}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}
