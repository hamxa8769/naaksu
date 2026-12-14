import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'chat.dart';

/// Pick contacts (by tapping) — used for new groups and adding members.
class ContactPicker extends StatefulWidget {
  final String title;
  final Set<String> exclude;
  final String action;
  const ContactPicker({super.key, required this.title, this.exclude = const {}, this.action = 'Aage'});

  @override
  State<ContactPicker> createState() => _ContactPickerState();
}

class _ContactPickerState extends State<ContactPicker> {
  final _picked = <String>{};

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      floatingActionButton: _picked.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.pop(context, _picked.toList()),
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text('${widget.action} (${_picked.length})'),
            ),
      body: FutureBuilder<List<Contact>>(
        future: s.db.allContacts(),
        builder: (context, snap) {
          final list = (snap.data ?? const <Contact>[]).where((c) => !widget.exclude.contains(c.id) && c.id != s.myId).toList()
            ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          if (snap.hasData && list.isEmpty) {
            return const EmptyState(
              icon: Icons.person_search_rounded,
              title: 'Koi contact nahi',
              text: 'Pehle Chats mein + se kisi ka number daal kar baat shuru karein.',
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
    );
  }
}

/// New group: pick members, then a name.
Future<void> startNewGroup(BuildContext context) async {
  final s = Services.of(context);
  final members = await Navigator.of(context).push<List<String>>(
    MaterialPageRoute(builder: (_) => const ContactPicker(title: 'Naya group: members chunein')),
  );
  if (members == null || members.isEmpty || !context.mounted) return;
  final name = await askText(context, title: 'Group ka naam', hint: 'Masalan: Ghar wale');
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
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Theek hai')),
      ],
    ),
  );
}

class GroupInfoScreen extends StatelessWidget {
  final String groupId;
  const GroupInfoScreen({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Group info')),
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
              return ListView(padding: const EdgeInsets.symmetric(vertical: 16), children: [
                Center(child: Hero(tag: 'avatar-$groupId', child: Avatar(name: g.name, seed: groupId, size: 96, group: true))),
                const SizedBox(height: 12),
                Center(child: Text(g.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
                Center(
                  child: Text('Group · ${members.length} members', style: TextStyle(color: Theme.of(context).hintColor)),
                ),
                if (inGroup)
                  Center(
                    child: TextButton.icon(
                      onPressed: () async {
                        final name = await askText(context, title: 'Naya naam', initial: g.name);
                        if (name != null && name.trim().isNotEmpty) await s.sync.renameGroup(groupId, name);
                      },
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text('Naam badlein'),
                    ),
                  ),
                const SizedBox(height: 8),
                const ListTile(
                  leading: Icon(Icons.lock_rounded, color: Brand.mint),
                  title: Text('End-to-end encrypted'),
                  subtitle: Text('Har message har member ke liye alag encrypt hota hai. Server ko group ka pata bhi nahi.'),
                ),
                const Divider(),
                if (inGroup)
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Brand.crimson, child: Icon(Icons.person_add_rounded, color: Colors.white)),
                    title: const Text('Members add karein'),
                    onTap: () async {
                      final add = await Navigator.of(context).push<List<String>>(MaterialPageRoute(
                        builder: (_) => ContactPicker(title: 'Members add karein', exclude: members.toSet(), action: 'Add'),
                      ));
                      if (add != null && add.isNotEmpty) await s.sync.addGroupMembers(groupId, add);
                    },
                  ),
                for (final id in members) _MemberTile(userId: id, admin: id == g.createdBy),
                const Divider(),
                if (inGroup)
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: Brand.crimson),
                    title: const Text('Group chhorein', style: TextStyle(color: Brand.crimson)),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text('"${g.name}" chhorna hai?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nahi')),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Chhorein')),
                          ],
                        ),
                      );
                      if (ok == true) await s.sync.leaveGroup(groupId);
                    },
                  ),
              ]);
            },
          );
        },
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  final String userId;
  final bool admin;
  const _MemberTile({required this.userId, required this.admin});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    if (userId == s.myId) {
      return ListTile(
        leading: Avatar(name: s.myName, seed: userId, size: 44),
        title: const Text('Aap'),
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
          subtitle: Text(c.data?.phone ?? ''),
          trailing: admin ? const _AdminChip() : null,
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: userId))),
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
        child: const Text('Banane wala', style: TextStyle(color: Brand.mint, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

/// Who has my group message: delivered / read per member.
class GroupReceiptsSheet extends StatelessWidget {
  final String messageId;
  const GroupReceiptsSheet({super.key, required this.messageId});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return SafeArea(
      child: FutureBuilder<List<GroupReceipt>>(
        future: s.db.groupReceiptsFor(messageId),
        builder: (context, snap) {
          final rows = snap.data ?? const <GroupReceipt>[];
          return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 12), children: [
            const ListTile(title: Text('Message info', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
            for (final r in rows)
              FutureBuilder<Contact?>(
                future: s.db.contact(r.userId),
                builder: (context, c) => ListTile(
                  leading: Avatar(name: c.data?.name ?? '', seed: r.userId, size: 40),
                  title: Text(c.data?.name ?? '…'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    StatusTicks(status: r.status, color: Theme.of(context).hintColor, size: 18),
                    const SizedBox(width: 6),
                    Text(switch (r.status) {
                      MsgStatus.read => 'Parh liya',
                      MsgStatus.delivered => 'Mil gaya',
                      MsgStatus.sent => 'Bheja gaya',
                      _ => 'Intezar',
                    }),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
