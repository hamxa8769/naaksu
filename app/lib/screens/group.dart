import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/media_picker.dart';
import '../widgets/wide_frame.dart';

import '../widgets/companion.dart';

import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/db_social.dart';
import '../data/group_rules.dart';
import '../data/media.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'chat.dart';
import '../l10n.dart';
import 'chat_settings.dart';
import '../widgets/photo_view.dart';

/// Pick contacts (by tapping) — used for new groups and adding members.
class ContactPicker extends StatefulWidget {
  final String title;
  final Set<String> exclude;
  final String? action;
  const ContactPicker({super.key, required this.title, this.exclude = const {}, this.action});

  @override
  State<ContactPicker> createState() => _ContactPickerState();
}

class _ContactPickerState extends State<ContactPicker> {
  final _picked = <String>{};

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      floatingActionButton: _picked.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.pop(context, _picked.toList()),
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text('${widget.action ?? tr("Aage", "Next")} (${_picked.length})'),
            ),
      body: FutureBuilder<List<Contact>>(
        future: s.db.allContacts(),
        builder: (context, snap) {
          final list = (snap.data ?? const <Contact>[]).where((c) => !widget.exclude.contains(c.id) && c.id != s.myId).toList()
            ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          if (snap.hasData && list.isEmpty) {
            return EmptyState(
              icon: Icons.person_search_rounded,
              title: tr('Koi contact nahi', 'No contacts'),
              text: tr('Pehle Chats mein + se kisi ka number daal kar baat shuru karein.', 'First start a chat with someone using + in Chats.'),
            );
          }
          return ListView(children: [
            for (final c in list)
              CheckboxListTile(
                value: _picked.contains(c.id),
                onChanged: (v) => setState(() => v! ? _picked.add(c.id) : _picked.remove(c.id)),
                secondary: Avatar(name: c.name, seed: c.id, size: 44),
                title: Text(c.name.isEmpty ? c.phone : c.name),
                subtitle: Text(c.phone),
              ),
          ]);
        },
      ),
    ));
  }
}

/// New group: pick members, then a name.
Future<void> startNewGroup(BuildContext context) async {
  final s = Services.of(context);
  final members = await Navigator.of(context).push<List<String>>(
    MaterialPageRoute(builder: (_) => ContactPicker(title: tr('Naya group: members chunein', 'New group: choose members'))),
  );
  if (members == null || members.isEmpty || !context.mounted) return;
  final name = await askText(context, title: tr('Group ka naam', 'Group name'), hint: tr('Masalan: Ghar wale', 'For example: Family'));
  if (name == null || name.trim().isEmpty || !context.mounted) return;
  final id = await s.sync.createGroup(name, members);
  if (context.mounted) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: id)));
  }
}

Future<String?> askText(BuildContext context, {required String title, String hint = '', String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: 60,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Rehne dein', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('Theek hai', 'OK'))),
      ],
    ),
  );
}

class GroupInfoScreen extends StatelessWidget {
  final String groupId;
  const GroupInfoScreen({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'group');
    final s = Services.of(context);
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Group info', 'Group info'))),
      body: StreamBuilder<Group?>(
        stream: s.db.watchGroup(groupId),
        builder: (context, gs) {
          final g = gs.data;
          if (g == null) return const SizedBox.shrink();
          return StreamBuilder<List<String>>(
            stream: s.db.watchGroupMemberIds(groupId),
            builder: (context, ms) {
              final members = ms.data ?? const <String>[];
              final inGroup = members.contains(s.myId);
              final admin = g.isAdmin(s.myId);
              final canEdit = inGroup && g.canEdit(s.myId);
              final sorted = [...members]..sort((a, b) => (g.isAdmin(b) ? 1 : 0) - (g.isAdmin(a) ? 1 : 0));
              return ListView(padding: const EdgeInsets.symmetric(vertical: 16), children: [
                Center(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(60),
                    onTap: canEdit ? () => _changePhoto(context, g) : null,
                    child: Stack(clipBehavior: Clip.none, children: [
                      GestureDetector(
                        onTap: () {
                          final ref = MediaRef.tryParse(g.photo);
                          if (ref != null && ref.uploaded) openPhoto(context, g.name, s.sync.media.bytes(ref));
                        },
                        child: Hero(tag: 'avatar-$groupId', child: GroupAvatar(group: g, size: 104)),
                      ),
                      if (canEdit)
                        const Positioned(
                          right: -2,
                          bottom: -2,
                          child: CircleAvatar(radius: 17, backgroundColor: Brand.crimson, child: Icon(Icons.camera_alt_rounded, size: 17, color: Colors.white)),
                        ),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                Center(child: Text(g.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
                Center(child: Text(tr('Group · ${members.length} members', 'Group · ${members.length} members'), style: TextStyle(color: Theme.of(context).hintColor))),
                if (canEdit)
                  Center(
                    child: TextButton.icon(
                      onPressed: () async {
                        final name = await askText(context, title: tr('Naya naam', 'New name'), initial: g.name);
                        if (name != null && name.trim().isNotEmpty) await s.sync.renameGroup(groupId, name);
                      },
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: Text(tr('Naam badlein', 'Change name')),
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.notes_rounded),
                  title: Text(g.description.isEmpty ? (canEdit ? tr('Group ki tafseel likhein', 'Add group description') : tr('Koi tafseel nahi', 'No description')) : g.description),
                  subtitle: g.description.isEmpty ? null : Text(tr('Tafseel', 'Description')),
                  onTap: canEdit
                      ? () async {
                          final d = await askText(context, title: tr('Group ki tafseel', 'Group description'), initial: g.description);
                          if (d != null) await s.sync.setGroupDescription(groupId, d);
                        }
                      : null,
                ),
                const Divider(),
                ChatSettingsSection(chatId: groupId, title: g.name),
                if (admin)
                  ListTile(
                    leading: const Icon(Icons.admin_panel_settings_outlined),
                    title: Text(tr('Group settings', 'Group settings')),
                    subtitle: Text(tr('Kaun naam badle, message bheje, members add kare', 'Who can edit info, send messages, add members')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _GroupSettingsPage(groupId: groupId))),
                  ),
                ListTile(
                  leading: Icon(Icons.lock_rounded, color: Brand.mint),
                  title: const Text('End-to-end encrypted'),
                  subtitle: Text(tr('Har message har member ke liye alag encrypt hota hai. Server ko group ka pata bhi nahi.',
                      'Every message is encrypted separately for every member. The server does not even know about the group.')),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Text(tr('${members.length} members', '${members.length} members'), style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
                ),
                if (inGroup && g.canAdd(s.myId)) ...[
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Brand.crimson, child: Icon(Icons.person_add_rounded, color: Colors.white)),
                    title: Text(tr('Members add karein', 'Add members')),
                    onTap: () async {
                      final add = await Navigator.of(context).push<List<String>>(MaterialPageRoute(
                        builder: (_) => ContactPicker(title: tr('Members add karein', 'Add members'), exclude: members.toSet(), action: tr('Add karein', 'Add')),
                      ));
                      if (add != null && add.isNotEmpty) await s.sync.addGroupMembers(groupId, add);
                    },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Brand.mint, child: Icon(Icons.link_rounded, color: Colors.white)),
                    title: Text(tr('Link se bulayein', 'Invite via link')),
                    onTap: () => _inviteSheet(context, groupId),
                  ),
                ],
                for (final id in sorted)
                  _MemberTile(
                    groupId: groupId,
                    userId: id,
                    admin: g.isAdmin(id),
                    onMenu: admin && id != s.myId && inGroup ? () => _memberMenu(context, g, id) : null,
                  ),
                const Divider(),
                if (inGroup)
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: Brand.crimson),
                    title: Text(tr('Group chhorein', 'Leave group'), style: const TextStyle(color: Brand.crimson)),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(tr('"${g.name}" chhorna hai?', 'Leave "${g.name}"?')),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nahi', 'No'))),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Chhorein', 'Leave'))),
                          ],
                        ),
                      );
                      if (ok == true) await s.sync.leaveGroup(groupId);
                    },
                  )
                else
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(tr('Aap ab is group mein nahi.', 'You are no longer in this group.'), style: TextStyle(color: Theme.of(context).hintColor)),
                  ),
              ]);
            },
          );
        },
      ),
    ));
  }

  Future<void> _changePhoto(BuildContext context, Group g) async {
    final s = Services.of(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(tr('Photo chunein', 'Choose a photo')), onTap: () => Navigator.pop(ctx, 'pick')),
          if (g.photo.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Brand.crimson),
              title: Text(tr('Photo hatayein', 'Remove photo')),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
        ]),
      ),
    );
    if (choice == 'remove') return s.sync.setGroupPhoto(g.id, null);
    if (choice != 'pick') return;
    if (!context.mounted) return;
    final bytes = await pickOnePhoto(context);
    if (bytes == null) return;
    if (bytes.length > 4 * 1024 * 1024) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Photo 4 MB se choti honi chahiye', 'The photo must be under 4 MB'))));
      return;
    }
    await s.sync.setGroupPhoto(g.id, bytes);
  }

  Future<void> _memberMenu(BuildContext context, Group g, String userId) async {
    final s = Services.of(context);
    final c = await s.db.contact(userId);
    final name = (c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? '');
    if (!context.mounted) return;
    final isAdmin = g.isAdmin(userId);
    final v = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700))),
          ListTile(leading: const Icon(Icons.chat_outlined), title: Text(tr('$name ko message', 'Message $name')), onTap: () => Navigator.pop(ctx, 'msg')),
          ListTile(
            leading: Icon(isAdmin ? Icons.remove_moderator_outlined : Icons.add_moderator_outlined),
            title: Text(isAdmin ? tr('Admin se hatayein', 'Dismiss as admin') : tr('Admin banayein', 'Make group admin')),
            onTap: () => Navigator.pop(ctx, 'admin'),
          ),
          ListTile(
            leading: const Icon(Icons.person_remove_outlined, color: Brand.crimson),
            title: Text(tr('$name ko nikalein', 'Remove $name'), style: const TextStyle(color: Brand.crimson)),
            onTap: () => Navigator.pop(ctx, 'remove'),
          ),
        ]),
      ),
    );
    if (!context.mounted) return;
    switch (v) {
      case 'msg':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: userId)));
      case 'admin':
        await s.sync.setGroupAdmin(g.id, userId, !isAdmin);
      case 'remove':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('$name ko group se nikalein?', 'Remove $name from the group?')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Nahi', 'No'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Nikalein', 'Remove'))),
            ],
          ),
        );
        if (ok == true) await s.sync.removeGroupMember(g.id, userId);
    }
  }

  Future<void> _inviteSheet(BuildContext context, String groupId) async {
    final s = Services.of(context);
    var link = await s.sync.groupInviteLink(groupId);
    if (link == null || !context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Group ka invite link', 'Group invite link'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(tr('Jis ke paas ye link ho woh group mein aa sakta hai. Link mein group ka koi message nahi.', 'Anyone with this link can join the group. The link contains no messages.'),
                  style: TextStyle(color: Theme.of(ctx).hintColor)),
              const SizedBox(height: 12),
              SelectableText(link!, style: const TextStyle(color: Brand.crimson)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: link!));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Link copy ho gaya', 'Link copied'))));
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: Text(tr('Copy', 'Copy')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final fresh = await s.sync.groupInviteLink(groupId, reset: true);
                      if (fresh != null) setState(() => link = fresh);
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(tr('Naya link', 'Reset link')),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Admins choose who may edit the group, send messages, and add members.
class _GroupSettingsPage extends StatelessWidget {
  final String groupId;
  const _GroupSettingsPage({required this.groupId});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Group settings', 'Group settings'))),
      body: StreamBuilder<Group?>(
        stream: s.db.watchGroup(groupId),
        builder: (context, snap) {
          final g = snap.data;
          if (g == null) return const SizedBox.shrink();
          final p = g.rules;
          Widget row(String title, String sub, String value, GroupPerms Function(String v) apply) => ListTile(
                title: Text(title),
                subtitle: Text('$sub\n${value == 'admins' ? tr('Sirf admins', 'Only admins') : tr('Sab members', 'All members')}'),
                isThreeLine: true,
                onTap: () async {
                  final v = await showDialog<String>(
                    context: context,
                    builder: (ctx) => SimpleDialog(
                      title: Text(title),
                      children: [
                        RadioGroup<String>(
                          groupValue: value,
                          onChanged: (v) => Navigator.pop(ctx, v),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            RadioListTile<String>(value: 'all', title: Text(tr('Sab members', 'All members'))),
                            RadioListTile<String>(value: 'admins', title: Text(tr('Sirf admins', 'Only admins'))),
                          ]),
                        ),
                      ],
                    ),
                  );
                  if (v != null && v != value) await s.sync.setGroupPerms(groupId, apply(v));
                },
              );
          return ListView(children: [
            row(tr('Group ki maloomat badalna', 'Edit group info'), tr('Naam, photo aur tafseel', 'Name, photo and description'), p.edit, (v) => p.copyWith(edit: v)),
            row(tr('Message bhejna', 'Send messages'), tr('Kaun group mein likh sakta hai', 'Who can write in the group'), p.send, (v) => p.copyWith(send: v)),
            row(tr('Members add karna', 'Add members'), tr('Kaun naye log add kare aur link share kare', 'Who can add people and share the invite link'), p.add, (v) => p.copyWith(add: v)),
            row(tr('Sab ke liye mitana', 'Delete for everyone'), tr('Kaun apna bheja hua message sab ke phone se mita sake', 'Who can remove a message they sent from everyone\'s phone'), p.del, (v) => p.copyWith(del: v)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('Admins hamesha sab kuch kar sakte hain. Admin banane ke liye member par tap karein.', 'Admins can always do all of these. Tap a member to make them an admin.'),
                  style: TextStyle(color: Theme.of(context).hintColor)),
            ),
          ]);
        },
      ),
    ));
  }
}

class _MemberTile extends StatelessWidget {
  final String groupId, userId;
  final bool admin;
  final VoidCallback? onMenu;
  const _MemberTile({required this.groupId, required this.userId, required this.admin, this.onMenu});

  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, String>>(
        stream: Services.of(context).db.watchTags(groupId),
        builder: (context, tags) => _tile(context, tags.data?[userId] ?? ''),
      );

  Widget _tile(BuildContext context, String tag) {
    final s = Services.of(context);
    final label = tag.isEmpty ? null : Text(tag, style: const TextStyle(color: Brand.mint, fontWeight: FontWeight.w600));
    if (userId == s.myId) {
      return ListTile(
        subtitle: label ?? Text(tr('Is group mein apna tag lagayein, jaise "Coach"', 'Add your tag in this group, like "Coach"')),
        onTap: () async {
          final t = await askText(context, title: tr('Mera tag (sab ko dikhega)', 'My tag (everyone sees it)'), hint: tr('Jaise: Coach, Sara ki ammi', 'Like: Coach, Sara\'s mum'), initial: tag);
          if (t != null) await s.sync.setMyTag(groupId, t);
        },
        leading: Avatar(name: s.myName, seed: userId, size: 44),
        title: Text(tr('Aap', 'You')),
        trailing: admin ? const _AdminChip() : null,
      );
    }
    return StreamBuilder<Contact?>(
      stream: s.db.watchContact(userId),
      builder: (context, c) {
        final name = (c.data?.name.isNotEmpty ?? false) ? c.data!.name : (c.data?.phone ?? '…');
        return ListTile(
          leading: Avatar(name: name, seed: userId, size: 44, photo: c.data?.photo ?? ''),
          title: Text(name),
          subtitle: label ?? Text(c.data?.about.isNotEmpty ?? false ? c.data!.about : (c.data?.phone ?? '')),
          trailing: admin ? const _AdminChip() : null,
          onTap: onMenu ?? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: userId))),
          onLongPress: onMenu,
        );
      },
    );
  }
}

class _AdminChip extends StatelessWidget {
  const _AdminChip();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Brand.mint.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
        child: Text(tr('Group admin', 'Group admin'), style: const TextStyle(color: Brand.mint, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

/// A group's picture: its encrypted photo, or its initials.
class GroupAvatar extends StatelessWidget {
  final Group group;
  final double size;
  const GroupAvatar({super.key, required this.group, this.size = 52});

  @override
  Widget build(BuildContext context) {
    final ref = MediaRef.tryParse(group.photo);
    final fallback = Avatar(name: group.name, seed: group.id, size: size, group: true);
    if (ref == null || !ref.uploaded) return fallback;
    return FutureBuilder<Uint8List>(
      future: Services.of(context).sync.media.bytes(ref),
      builder: (context, snap) => snap.hasData
          ? ClipRRect(
              borderRadius: BorderRadius.circular(size * 0.3),
              child: Image.memory(snap.data!, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true),
            )
          : fallback,
    );
  }
}

/// "24 Dec 2026, 12:05 AM".
String fullTime(int ms) => DateFormat('d MMM y, h:mm a').format(DateTime.fromMillisecondsSinceEpoch(ms));

/// Message info: when my message was sent, delivered and read. In a group,
/// for each member.
class MessageInfoSheet extends StatelessWidget {
  final String messageId;
  const MessageInfoSheet({super.key, required this.messageId});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final hint = Theme.of(context).hintColor;
    Widget row(IconData icon, Color color, String label, int? at, {String? none}) => ListTile(
          leading: Icon(icon, color: color),
          title: Text(label),
          subtitle: Text(at != null && at > 0 ? fullTime(at) : (none ?? '—')),
        );
    return SafeArea(
      child: FutureBuilder<(Message?, List<GroupReceipt>)>(
        future: () async {
          final m = await s.db.messageById(messageId);
          return (m, m != null && SocialDb.isGroupId(m.chatId) ? await s.db.groupReceiptsFor(messageId) : const <GroupReceipt>[]);
        }(),
        builder: (context, snap) {
          final m = snap.data?.$1;
          if (m == null) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
          final sent = m.status >= MsgStatus.sent ? (m.serverTs ?? m.ts) : null;
          final group = SocialDb.isGroupId(m.chatId);
          final rows = snap.data!.$2;
          return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 12), children: [
            ListTile(title: Text(tr('Message info', 'Message info'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
            row(Icons.done_rounded, hint, tr('Bheja gaya', 'Sent'), sent, none: tr('Abhi nahi gaya', 'Not sent yet')),
            if (!group) ...[
              row(Icons.done_all_rounded, hint, tr('Pohanch gaya', 'Delivered'), m.deliveredAt,
                  none: tr('Abhi nahi (ya unhon ne double ticks band ki hain)', 'Not yet (or they turned off double ticks)')),
              row(Icons.done_all_rounded, Brand.mint, tr('Parh liya', 'Read'), m.readAt,
                  none: tr('Abhi nahi (ya neeli ticks band hain)', 'Not yet (or blue ticks are off)')),
            ] else
              for (final r in rows)
                FutureBuilder<Contact?>(
                  future: s.db.contact(r.userId),
                  builder: (context, c) => ListTile(
                    leading: Avatar(name: c.data?.name ?? '', seed: r.userId, size: 40),
                    title: Text(c.data?.name ?? '…'),
                    subtitle: Text([
                      if (r.readAt != null) tr('Parha: ${fullTime(r.readAt!)}', 'Read: ${fullTime(r.readAt!)}'),
                      if (r.deliveredAt != null) tr('Pohancha: ${fullTime(r.deliveredAt!)}', 'Delivered: ${fullTime(r.deliveredAt!)}'),
                      if (r.readAt == null && r.deliveredAt == null)
                        switch (r.status) {
                          MsgStatus.read => tr('Parh liya', 'Read'),
                          MsgStatus.delivered => tr('Pohanch gaya', 'Delivered'),
                          MsgStatus.sent => tr('Bheja gaya', 'Sent'),
                          _ => tr('Intezar', 'Waiting'),
                        },
                    ].join('\n')),
                    trailing: StatusTicks(status: r.status, color: r.status == MsgStatus.read ? Brand.mint : hint, size: 18),
                  ),
                ),
          ]);
        },
      ),
    );
  }
}
