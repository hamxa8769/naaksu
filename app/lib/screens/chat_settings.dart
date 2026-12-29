import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/prefs.dart';
import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/db_social.dart';
import '../data/group_rules.dart';
import '../data/media.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/chat_lock.dart';
import '../widgets/common.dart';
import '../widgets/files_io.dart' if (dart.library.js_interop) '../widgets/files_web.dart';
import '../widgets/media_viewer.dart';
import '../widgets/media_widgets.dart';
import 'chat_list.dart';

Future<void> openLink(BuildContext context, String link) async {
  final uri = Uri.tryParse(link.startsWith('http') ? link : 'https://$link');
  if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Link nahi khula', 'Could not open the link'))));
  }
}

/// Wallpaper colours to choose from ('' is the default dotted one).
const wallpapers = ['', '#F1E4D3', '#DCEFE5', '#DDE7F5', '#EBDDF3', '#F6DADD', '#2B2D3A', '#12332B', '#0E1F33', '#341319'];

Color? wallpaperColor(String w) => w.startsWith('#') ? Color(int.parse('FF${w.substring(1)}', radix: 16)) : null;

String timerName(int secs) => switch (secs) {
      0 => tr('Band', 'Off'),
      86400 => tr('24 ghante', '24 hours'),
      604800 => tr('7 din', '7 days'),
      7776000 => tr('90 din', '90 days'),
      _ => tr('${(secs / 86400).round()} din', '${(secs / 86400).round()} days'),
    };

Future<void> askTimer(BuildContext context, String chatId, int current) async {
  final secs = await showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(tr('Disappearing messages', 'Disappearing messages')),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(
            tr('On karne ke baad naye messages chuni hui muddat ke baad dono phones se mit jayenge. Is chat mein sab ko bataya jayega.',
                'New messages will disappear from both phones after the chosen time. Everyone in this chat is told.'),
            style: TextStyle(color: Theme.of(ctx).hintColor),
          ),
        ),
        RadioGroup<int>(
          groupValue: current,
          onChanged: (v) => Navigator.pop(ctx, v),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final s in const [86400, 604800, 7776000, 0]) RadioListTile<int>(value: s, title: Text(timerName(s))),
          ]),
        ),
      ],
    ),
  );
  if (secs == null || secs == current || !context.mounted) return;
  await Services.of(context).sync.setTimer(chatId, secs);
}

Future<void> askWallpaper(BuildContext context, String chatId, String current) async {
  final w = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Wallpaper', 'Wallpaper')),
      content: Wrap(spacing: 12, runSpacing: 12, children: [
        for (final w in wallpapers)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.pop(ctx, w),
            child: Container(
              width: 56,
              height: 80,
              decoration: BoxDecoration(
                color: wallpaperColor(w) ?? Theme.of(ctx).extension<ChatColors>()!.wallpaper,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: w == current ? Brand.crimson : Theme.of(ctx).dividerColor, width: w == current ? 3 : 1),
              ),
              child: w.isEmpty ? Center(child: Text(tr('Asli', 'Default'), style: const TextStyle(fontSize: 11))) : null,
            ),
          ),
      ]),
    ),
  );
  if (w != null && context.mounted) await Services.of(context).db.setWallpaper(chatId, w);
}

String guardedText() => tr('Is chat mein advanced chat privacy on hai: export aur save band hain', 'Advanced chat privacy is on here: no export or saving');

/// The chat as a text file, like WhatsApp's "Export chat" (without media).
Future<void> exportChat(BuildContext context, String chatId, String title) async {
  final s = Services.of(context);
  if (await s.db.isGuarded(chatId)) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(guardedText())));
    return;
  }
  final msgs = await s.db.lastMessages(chatId, 100000);
  final contacts = {for (final c in await s.db.allContacts()) c.id: c.name};
  final out = StringBuffer();
  for (final m in msgs) {
    if (m.kind == 'deleted' || m.kind == 'undecryptable') continue;
    final d = DateTime.fromMillisecondsSinceEpoch(m.ts);
    final when = '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final who = m.kind == 'system' ? '' : '${m.fromMe ? s.myName : (contacts[m.senderId ?? m.chatId] ?? '')}: ';
    out.writeln('[$when] $who${m.kind == 'system' ? L10n.known(m.body) : AppDb.previewOf(m)}');
  }
  await saveCopy(utf8.encode(out.toString()), 'Naaksu chat - $title.txt');
}

/// The person chooses to send the last messages of this chat to Naaksu
/// support (the only way support can see a chat: messages are end-to-end
/// encrypted). They see exactly how much goes before agreeing.
Future<void> sendChatToSupport(BuildContext context, String chatId, String title) async {
  final s = Services.of(context);
  final all = await s.db.lastMessages(chatId, 40);
  final contacts = {for (final c in await s.db.allContacts()) c.id: c.name};
  final msgs = [
    for (final m in all)
      if (m.kind != 'deleted' && m.kind != 'undecryptable')
        {
          'from': m.kind == 'system' ? '' : (m.fromMe ? s.myName : (contacts[m.senderId ?? m.chatId] ?? '')),
          'me': m.fromMe,
          'kind': m.kind,
          'text': m.kind == 'system' ? L10n.known(m.body) : AppDb.previewOf(m),
          'ts': m.ts,
        },
  ];
  if (!context.mounted) return;
  final note = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('Support ko chat bhejein', 'Send chat to support')),
      content: SizedBox(
        width: 400,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(
              '"$title" ke aakhri ${msgs.length} messages (sirf text; tasveerein aur files nahi) Naaksu support ko jayenge taake woh madad kar sake. Yeh sirf aap ki marzi se hota hai.',
              'The last ${msgs.length} messages of "$title" (text only; no photos or files) go to Naaksu support so they can help. This happens only if you choose.')),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            maxLength: 1000,
            maxLines: 3,
            decoration: InputDecoration(hintText: tr('Masla kya hai? (ikhtiyari)', 'What is the problem? (optional)'), border: const OutlineInputBorder()),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Rehne dein', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Bhejein', 'Send'))),
      ],
    ),
  );
  final text = note.text.trim();
  note.dispose();
  if (ok != true || !context.mounted) return;
  try {
    await s.api.sendSupport(text, msgs);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Support ko bhej diya', 'Sent to support'))));
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Nahi bhej sake: $e', 'Could not send: $e'))));
  }
}

/// What a person's or group's info page offers for the chat itself.
class ChatSettingsSection extends StatelessWidget {
  final String chatId;
  final String title;
  final EdgeInsetsGeometry? padding;
  const ChatSettingsSection({super.key, required this.chatId, required this.title, this.padding});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final group = SocialDb.isGroupId(chatId);
    return StreamBuilder<Chat?>(
      stream: s.db.watchChat(chatId),
      builder: (context, snap) {
        final c = snap.data;
        if (c == null) return const SizedBox.shrink();
        final muted = isMuted(c);
        return ListTileTheme(
          contentPadding: padding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(tr('Media, links aur docs', 'Media, links and docs')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatMediaScreen(chatId: chatId, title: title))),
          ),
          const Divider(),
          SwitchListTile(
            secondary: Icon(muted ? Icons.volume_off_rounded : Icons.notifications_none_rounded),
            title: Text(tr('Notifications mute', 'Mute notifications')),
            subtitle: muted
                ? Text(c.mutedUntil >= ChatsDb.mutedAlways
                    ? tr('Hamesha', 'Always')
                    : tr('${chatListTime(c.mutedUntil)} tak', 'Until ${chatListTime(c.mutedUntil)}'))
                : null,
            value: muted,
            onChanged: (on) async {
              if (!on) return s.db.setMuted([chatId], 0);
              final until = await askMute(context);
              if (until != null) await s.db.setMuted([chatId], until);
            },
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: Text(tr('Disappearing messages', 'Disappearing messages')),
            subtitle: Text(timerName(c.timer)),
            onTap: () => askTimer(context, chatId, c.timer),
          ),
          ListTile(
            leading: const Icon(Icons.wallpaper_rounded),
            title: Text(tr('Wallpaper', 'Wallpaper')),
            onTap: () => askWallpaper(context, chatId, c.wallpaper),
          ),
          if (!group)
            SwitchListTile(
              secondary: const Icon(Icons.keyboard_alt_outlined),
              title: Text(tr('Live typing', 'Live typing')),
              subtitle: Text(c.liveKey.isEmpty
                  ? tr('On karein to likhte waqt hi doosre ko nazar aaye (dono ko on karna hoga)', 'When on, they see what you type as you type (both must turn it on)')
                  : (c.peerLiveKey.isEmpty
                      ? tr('Aap ki taraf on. Doosre ne abhi on nahi kiya.', 'On for you. They have not turned it on yet.')
                      : tr('Dono taraf on: likha hua foran dikhta hai', 'On for both: you see each other typing live'))),
              value: c.liveKey.isNotEmpty,
              onChanged: (on) => s.sync.setLive(chatId, on),
            ),
          ListTile(
            leading: const Icon(Icons.done_all_rounded),
            title: Text(tr('Is chat ki privacy', 'Privacy for this chat')),
            subtitle: Text(chatPrivacySummary(c, group)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatPrivacyPage(chatId: chatId, title: title))),
          ),
          if (!group)
          ValueListenableBuilder<bool>(
            valueListenable: Prefs.keepDeleted,
            builder: (context, all, _) => SwitchListTile(
              secondary: const Icon(Icons.delete_forever_outlined),
              title: Text(tr('Sab ke liye mitana', 'Delete for everyone')),
              subtitle: Text(all
                  ? tr('Settings → Privacy mein sab chats ke liye band hai', 'Off for all chats in Settings → Privacy')
                  : c.keepMine
                      ? tr('Band: doosre jo mitayein, aap ke paas rahega. Un ko nahi bataya jata.', 'Off: what others delete stays with you. They are not told.')
                      : tr('On: doosre apna bheja hua message aap ke paas se bhi mita sakte hain', 'On: others can also delete what they sent from your phone')),
              value: !all && !c.keepMine,
              onChanged: all ? null : (on) => s.sync.setKeep(chatId, !on),
            ),
          ),
          StreamBuilder<Group?>(
            stream: group ? s.db.watchGroup(chatId) : const Stream.empty(),
            builder: (context, g) => SwitchListTile(
              secondary: const Icon(Icons.shield_outlined),
              title: Text(tr('Advanced chat privacy', 'Advanced chat privacy')),
              subtitle: Text(tr('Is chat mein sab ke liye: export band, photo aur video save band, aur AI agent yeh chat nahi parh sakta. Screenshot nahi rukta.',
                  'For everyone in this chat: no export, no saving photos or videos, and the AI agent cannot read it. Screenshots are not blocked.')),
              value: c.guarded,
              onChanged: group && !(g.data?.canEdit(s.myId) ?? false) ? null : (on) => s.sync.setGuarded(chatId, on),
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.lock_outline_rounded),
            title: Text(tr('Chat lock', 'Chat lock')),
            subtitle: Text(tr('Chat alag folder mein, fingerprint ya PIN se khulegi', 'Keeps the chat in a separate folder, opened with your fingerprint or PIN')),
            value: c.locked,
            onChanged: (on) async {
              if (!await ChatLock.available()) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(tr('Is device par screen lock (PIN ya fingerprint) nahi laga', 'This device has no screen lock (PIN or fingerprint)'))));
                }
                return;
              }
              if (await ChatLock.unlock()) await s.db.setLocked([chatId], on);
            },
          ),
          const Divider(),
          if (!group) _CommonGroups(userId: chatId),
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: Text(tr('Chat export karein', 'Export chat')),
            onTap: () => exportChat(context, chatId, title),
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined, color: Brand.crimson),
            title: Text(tr('Chat saaf karein', 'Clear chat'), style: const TextStyle(color: Brand.crimson)),
            onTap: () => clearChat(context, chatId),
          ),
        ])
        );
      },
    );
  }
}

String _choice(int v, String on, String off) => switch (v) { 1 => on, 2 => off, _ => tr('Settings jaisa', 'As in Settings') };

String chatPrivacySummary(Chat c, bool group) {
  final parts = [
    if (c.deliveryReceipts == 2) tr('Double ticks band', 'Double ticks off') else if (c.readReceipts == 2) tr('Neeli ticks band', 'Blue ticks off'),
    if (!group && c.lastSeenRule == 2) tr('Last seen chhupa', 'Last seen hidden'),
    if (!group && c.lastSeenRule == 1) tr('Last seen dikhta', 'Last seen shown'),
  ];
  return parts.isEmpty ? tr('Ticks aur last seen: Settings jaisa', 'Ticks and last seen: as in Settings') : parts.join(' · ');
}

/// Ticks and last seen for one chat, beating the general privacy settings.
class ChatPrivacyPage extends StatelessWidget {
  final String chatId;
  final String title;
  const ChatPrivacyPage({super.key, required this.chatId, required this.title});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final group = SocialDb.isGroupId(chatId);
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Privacy: $title', 'Privacy: $title'))),
      body: StreamBuilder<Chat?>(
        stream: s.db.watchChat(chatId),
        builder: (context, snap) {
          final c = snap.data;
          if (c == null) return const SizedBox.shrink();
          Widget section(String head, String note, int value, String on, String off, Future<void> Function(int) set, {bool enabled = true}) =>
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 2),
                  child: Text(head, style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.crimson)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(note, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                ),
                RadioGroup<int>(
                  groupValue: value,
                  onChanged: (v) {
                    if (enabled && v != null) set(v);
                  },
                  child: Column(children: [
                    for (final v in const [0, 1, 2])
                      RadioListTile<int>(value: v, enabled: enabled, dense: true, title: Text(_choice(v, on, off))),
                  ]),
                ),
              ]);
          return ListView(children: [
            section(
              tr('Double ticks (pohanch gaya)', 'Double ticks (delivered)'),
              tr('Band karne par is chat mein bhejne wale ko sirf ek tick dikhega, chahe message aap tak pohanch jaye. Neeli ticks bhi nahi jayengi.',
                  'When off, the sender in this chat sees only one tick, even after the message reaches you. No blue ticks go either.'),
              c.deliveryReceipts, tr('On', 'On'), tr('Band', 'Off'), (v) => s.db.setDeliveryReceipts(chatId, v)),
            section(
              tr('Neeli ticks (parh liya)', 'Blue ticks (read)'),
              tr('Band karne par bhejne wale ko double ticks tak dikhega, neeli nahi. Phir aap bhi is chat mein doosre ki neeli ticks nahi dekhenge.',
                  'When off, the sender sees up to double ticks, never blue. Then you won\'t see their blue ticks in this chat either.'),
              c.readReceipts, tr('On', 'On'), tr('Band', 'Off'), (v) => s.db.setReadReceipts(chatId, v),
              enabled: c.deliveryReceipts != 2),
            if (!group)
              section(
                tr('Last seen aur online', 'Last seen and online'),
                tr('Sirf is shakhs se: dikhayein ya chhupayein. Chhupane par aap bhi un ka last seen nahi dekhenge.',
                    'For this person only: show or hide. If you hide it, you won\'t see theirs either.'),
                c.lastSeenRule, tr('Dikhayein', 'Show'), tr('Chhupayein', 'Hide'), (v) async {
                  try {
                    await s.api.setLastSeenRule(chatId, const ['', 'show', 'hide'][v]);
                    await s.db.setLastSeenRule(chatId, v);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr('Server se jur nahi sake, last seen ki setting nahi badli', 'Could not reach the server, so last seen was not changed'))));
                    }
                  }
                }),
            const SizedBox(height: 24),
          ]);
        },
      ),
    ));
  }
}

Future<void> clearChat(BuildContext context, String chatId) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Chat saaf karein?', 'Clear this chat?')),
      content: Text(tr('Is chat ke saare messages is phone se mit jayenge.', 'All messages in this chat are removed from this phone.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Rehne dein', 'Cancel'))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Saaf karein', 'Clear'), style: const TextStyle(color: Brand.crimson))),
      ],
    ),
  );
  if (ok == true && context.mounted) await Services.of(context).db.clearChat(chatId);
}

class _CommonGroups extends StatelessWidget {
  final String userId;
  const _CommonGroups({required this.userId});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return FutureBuilder<List<Group>>(
      future: s.db.commonGroups(userId),
      builder: (context, snap) {
        final gs = snap.data ?? const <Group>[];
        if (gs.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(tr('${gs.length} common groups', '${gs.length} groups in common'), style: TextStyle(color: Theme.of(context).hintColor)),
          ),
          for (final g in gs)
            ListTile(
              leading: Avatar(name: g.name, seed: g.id, size: 40, group: true),
              title: Text(g.name),
              onTap: () => openChat(context, g.id),
            ),
          const Divider(),
        ]);
      },
    );
  }
}

/// Media, documents and links shared in a chat.
class ChatMediaScreen extends StatelessWidget {
  final String chatId;
  final String title;
  const ChatMediaScreen({super.key, required this.chatId, required this.title});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final meta = Theme.of(context).hintColor;
    return DefaultTabController(
      length: 3,
      child: WideFrame(child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          bottom: TabBar(tabs: [Tab(text: tr('Media', 'Media')), Tab(text: tr('Docs', 'Docs')), Tab(text: tr('Links', 'Links'))]),
        ),
        body: TabBarView(children: [
          FutureBuilder<List<Message>>(
            future: s.db.chatMedia(chatId, const ['image', 'video']),
            builder: (context, snap) {
              final ms = [for (final m in snap.data ?? const <Message>[]) if (MediaRef.tryParse(m.body) != null) m];
              if (snap.hasData && ms.isEmpty) return EmptyState(icon: Icons.photo_outlined, title: tr('Koi photo ya video nahi', 'No photos or videos'));
              final items = [for (final m in ms) (MediaRef.tryParse(m.body)!, m.kind == 'video', chatListTime(m.ts))];
              return FutureBuilder<bool>(future: s.db.isGuarded(chatId), builder: (context, guarded) => GridView.builder(
                padding: const EdgeInsets.all(2),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 130, mainAxisSpacing: 2, crossAxisSpacing: 2),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  void open() => openMediaViewer(context, items, i, canSave: guarded.data == false);
                  final (ref, video, _) = items[i];
                  return video
                      ? FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: VideoTile(media: ref, onOpen: open))
                      : FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: EncryptedImage(media: ref, maxHeight: 400, onOpen: open));
                },
              ));
            },
          ),
          FutureBuilder<List<Message>>(
            future: s.db.chatMedia(chatId, const ['file']),
            builder: (context, snap) {
              final ms = [for (final m in snap.data ?? const <Message>[]) if (MediaRef.tryParse(m.body) != null) m];
              if (snap.hasData && ms.isEmpty) return EmptyState(icon: Icons.description_outlined, title: tr('Koi document nahi', 'No documents'));
              return ListView(padding: const EdgeInsets.all(12), children: [
                for (final m in ms)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Expanded(child: FileTile(media: MediaRef.tryParse(m.body)!, meta: meta)),
                      const SizedBox(width: 8),
                      Text(chatListTime(m.ts), style: TextStyle(color: meta, fontSize: 12)),
                    ]),
                  ),
              ]);
            },
          ),
          FutureBuilder<List<Message>>(
            future: s.db.chatLinks(chatId),
            builder: (context, snap) {
              final ms = snap.data ?? const <Message>[];
              if (snap.hasData && ms.isEmpty) return EmptyState(icon: Icons.link_rounded, title: tr('Koi link nahi', 'No links'));
              final re = RegExp(r'(https?://|www\.)\S+');
              return ListView(children: [
                for (final m in ms)
                  for (final link in re.allMatches(m.body).map((x) => x[0]!))
                    ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.link_rounded)),
                      title: Text(link, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.crimson)),
                      subtitle: Text(m.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: Text(chatListTime(m.ts), style: TextStyle(color: meta, fontSize: 12)),
                      onTap: () => openLink(context, link),
                    ),
              ]);
            },
          ),
        ]),
      )),
    );
  }
}
