import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';

import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/prefs.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/chat_lock.dart';
import '../widgets/companion.dart' show MascotHub, MascotPerch;
import 'agent_extras.dart' show MascotFace, NaaksuChatScreen;
import '../widgets/chat_pane.dart';
import '../widgets/update_ui.dart';
import '../widgets/common.dart';
import 'chat.dart';
import 'group.dart' show GroupAvatar, GroupInfoScreen, askText;
import '../data/media.dart';
import '../widgets/photo_view.dart';
import '../widgets/profile_photo.dart';

enum ChatFilter { all, unread, favorites, groups }

/// Which chats the list shows.
enum ChatShelf { main, archived, locked }

bool isMuted(Chat c) => c.mutedUntil > DateTime.now().millisecondsSinceEpoch;

/// Opens a chat, asking for the fingerprint or PIN first if it is locked.
Future<void> openChat(BuildContext context, String peerId, {bool unlocked = false}) async {
  final c = await Services.of(context).db.chat(peerId);
  if (!unlocked && (c?.locked ?? false) && !await ChatLock.unlock()) return;
  if (!context.mounted) return;
  final pane = ChatPaneScope.read(context);
  if (pane != null) {
    pane.value = peerId; // a computer: open it beside the list
    return;
  }
  if (context.mounted) await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: peerId)));
}

/// The chats, with filters, archived and locked chats, choosing several, and
/// search through names and messages.
class ChatList extends StatefulWidget {
  final String query;
  final ChatShelf shelf;
  final ValueNotifier<Set<String>> selection;
  const ChatList({super.key, required this.query, required this.selection, this.shelf = ChatShelf.main});

  @override
  State<ChatList> createState() => _ChatListState();
}

class _ChatListState extends State<ChatList> {
  ChatFilter _filter = ChatFilter.all;
  String? _list; // one of my own lists, in place of a filter
  Future<List<Message>>? _found;
  String _foundFor = '';

  bool _shows(ChatRow r) {
    final c = r.chat;
    return switch (widget.shelf) {
      ChatShelf.main => !c.archived && !c.locked,
      ChatShelf.archived => c.archived && !c.locked,
      ChatShelf.locked => c.locked,
    };
  }

  bool _passes(ChatRow r) => _list != null ? (Prefs.chatLists.value[_list]?.contains(r.chat.peerId) ?? false) : switch (_filter) {
        ChatFilter.all => true,
        ChatFilter.unread => r.chat.unread > 0 || r.chat.markedUnread,
        ChatFilter.favorites => r.chat.favorite,
        ChatFilter.groups => r.chat.isGroup,
      };

/// The chat's picture: a contact's profile photo or a group's photo.
  Future<Uint8List?> _photoOf(ChatRow r) async {
    final g = r.group;
    if (g != null) {
      final ref = MediaRef.tryParse(g.photo);
      return ref == null || !ref.uploaded ? null : Services.of(context).sync.media.bytes(ref);
    }
    final p = r.contact?.photo ?? '';
    return p.isEmpty ? null : PhotoCache.load(p);
  }

  /// A tap on the picture: the photo big, with chat and info buttons.
  void _avatar(ChatRow r) {
    if (widget.selection.value.isNotEmpty) return _tap(r);
    final id = r.chat.peerId;
    showPhotoPopup(
      context,
      title: r.title,
      bytes: _photoOf(r),
      fallback: r.group != null ? GroupAvatar(group: r.group!, size: 240) : Avatar(name: r.title, seed: id, size: 240, group: r.chat.isGroup),
      actions: [
        (Icons.chat_rounded, tr('Chat', 'Chat'), () => _tap(r)),
        (Icons.info_outline_rounded, tr('Info', 'Info'), () {
          r.chat.isGroup
              ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => GroupInfoScreen(groupId: id)))
              : openSecurity(context, id);
        }),
      ],
    );
  }

  void _tap(ChatRow r) {
    final sel = widget.selection;
    if (sel.value.isNotEmpty) {
      final next = {...sel.value};
      next.contains(r.chat.peerId) ? next.remove(r.chat.peerId) : next.add(r.chat.peerId);
      sel.value = next;
      return;
    }
    openChat(context, r.chat.peerId, unlocked: widget.shelf == ChatShelf.locked);
  }

  Future<void> _editList(String name) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: Text(tr('Naam badlein', 'Rename')), onTap: () => Navigator.pop(ctx, 'name')),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: Brand.crimson),
            title: Text(tr('List hatayein (chats rahengi)', 'Remove list (chats stay)')),
            onTap: () => Navigator.pop(ctx, 'remove'),
          ),
        ]),
      ),
    );
    if (v == null || !mounted) return;
    final lists = {...Prefs.chatLists.value};
    if (v == 'remove') {
      lists.remove(name);
    } else {
      final to = (await askText(context, title: tr('List ka naam', 'List name'), initial: name))?.trim() ?? '';
      if (to.isEmpty || lists.containsKey(to)) return;
      lists[to] = lists.remove(name)!;
    }
    await Prefs.setChatLists(lists);
    if (mounted) setState(() => _list = null);
  }

  void _hold(ChatRow r) => widget.selection.value = {...widget.selection.value, r.chat.peerId};

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final q = widget.query;
    if (q.length >= 2 && q != _foundFor) {
      _foundFor = q;
      _found = s.db.searchMessages(q);
    } else if (q.length < 2) {
      _foundFor = '';
      _found = null;
    }
    return StreamBuilder<List<ChatRow>>(
      stream: s.db.watchChats(),
      builder: (context, snap) {
        final everything = snap.data ?? const <ChatRow>[];
        final mine = everything.where(_shows).toList();
        var rows = mine.where(_passes).toList();
        if (q.isNotEmpty) rows = rows.where((r) => r.title.toLowerCase().contains(q) || r.chat.lastText.toLowerCase().contains(q)).toList();
        final archived = everything.where((r) => r.chat.archived && !r.chat.locked).length;
        final locked = everything.where((r) => r.chat.locked).length;
        final main = widget.shelf == ChatShelf.main;
        final titles = {for (final r in everything) r.chat.peerId: r};

        return ValueListenableBuilder(
          valueListenable: widget.selection,
          builder: (context, selected, _) => ValueListenableBuilder(
            valueListenable: s.sync.presence,
            builder: (context, presence, _) => ValueListenableBuilder(
              valueListenable: s.sync.typing,
              builder: (context, typing, _) => CustomScrollView(slivers: [
                if (widget.shelf == ChatShelf.main) const SliverToBoxAdapter(child: UpdateBanner()),
                if (main && q.isEmpty)
                  SliverToBoxAdapter(
                    child: MascotPerch(id: 'filters', child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                      child: Row(children: [
                        for (final (f, label) in [
                          (ChatFilter.all, tr('Sab', 'All')),
                          (ChatFilter.unread, tr('Unread', 'Unread')),
                          (ChatFilter.favorites, tr('Favourites', 'Favourites')),
                          (ChatFilter.groups, tr('Groups', 'Groups')),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(label),
                              selected: _list == null && _filter == f,
                              showCheckmark: false,
                              selectedColor: Brand.crimson.withValues(alpha: 0.16),
                              onSelected: (_) => setState(() {
                                _filter = f;
                                _list = null;
                              }),
                            ),
                          ),
                        for (final name in Prefs.chatLists.value.keys)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onLongPress: () => _editList(name),
                              onSecondaryTap: () => _editList(name),
                              child: ChoiceChip(
                                label: Text(name),
                                selected: _list == name,
                                showCheckmark: false,
                                selectedColor: Brand.crimson.withValues(alpha: 0.16),
                                onSelected: (_) => setState(() {
                                  _filter = ChatFilter.all;
                                  _list = _list == name ? null : name;
                                }),
                              ),
                            ),
                          ),
                        ActionChip(
                          tooltip: tr('Apni list banayein', 'Make your own list'),
                          label: const Icon(Icons.add_rounded, size: 18),
                          onPressed: () async {
                            final name = await newChatList(context);
                            if (name != null && mounted) setState(() => _list = name);
                          },
                        ),
                      ]),
                    )),
                  ),
                if (main && q.isEmpty && _filter == ChatFilter.all && _list == null && MascotHub.shown.value)
                  SliverToBoxAdapter(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      leading: const MascotFace(size: 52),
                      title: const Text('Naaksu', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
                      subtitle: Text(tr('Aap ka AI saathi: poochein, ya kaam dein', 'Your AI buddy: ask me, or give me a task'), maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NaaksuChatScreen())),
                    ),
                  ),
                if (main && q.isEmpty && _filter == ChatFilter.all && _list == null && locked > 0)
                  SliverToBoxAdapter(
                    child: _ShelfRow(
                      icon: Icons.lock_rounded,
                      label: tr('Locked chats', 'Locked chats'),
                      onTap: () async {
                        if (!await ChatLock.unlock() || !context.mounted) return;
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ShelfScreen(shelf: ChatShelf.locked)));
                      },
                    ),
                  ),
                if (main && q.isEmpty && _filter == ChatFilter.all && _list == null && archived > 0)
                  SliverToBoxAdapter(
                    child: _ShelfRow(
                      icon: Icons.archive_outlined,
                      label: tr('Archived', 'Archived'),
                      count: archived,
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ShelfScreen(shelf: ChatShelf.archived))),
                    ),
                  ),
                if (snap.hasData && rows.isEmpty && (q.isEmpty || _found == null) && !(main && q.isEmpty && _filter == ChatFilter.all && _list == null && archived + locked > 0))
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.forum_outlined,
                      title: _list != null ? tr('Yeh list khali hai', 'This list is empty') : q.isNotEmpty || _filter != ChatFilter.all ? tr('Kuch nahi mila', 'Nothing found') : tr('Abhi koi chat nahi', 'No chats yet'),
                      text: _list != null
                          ? tr('Kisi chat ko daba kar rakhein, phir ⋮ se "List mein dalein".', 'Hold a chat, then choose "Add to a list" from ⋮.')
                          : q.isEmpty && _filter == ChatFilter.all && main
                          ? tr('Neeche + dabayein aur kisi ka number ya email likh kar baat shuru karein.', 'Tap + below and enter someone\'s number or email to start.')
                          : '',
                    ),
                  ),
                SliverFixedExtentList(
                  itemExtent: 80,
                  delegate: SliverChildBuilderDelegate(
                    childCount: rows.length,
                    (context, i) => ValueListenableBuilder(
                      valueListenable: Prefs.drafts, // "Draft:" shows as soon as a chat is left
                      builder: (context, _, _) => ChatTile(
                      row: rows[i],
                      online: presence[rows[i].chat.peerId]?.online ?? false,
                      typing: typing[rows[i].chat.peerId],
                      selected: selected.contains(rows[i].chat.peerId),
                      active: ChatPaneScope.maybeOf(context)?.value == rows[i].chat.peerId,
                      onTap: () => _tap(rows[i]),
                      onHold: () => _hold(rows[i]),
                      onAvatar: () => _avatar(rows[i]),
                    ),
                    ),
                  ),
                ),
                if (_found != null)
                  FutureBuilder<List<Message>>(
                    future: _found,
                    builder: (context, found) {
                      final hits = [
                        for (final m in found.data ?? const <Message>[])
                          if (titles[m.chatId] != null && _shows(titles[m.chatId]!)) m,
                      ];
                      return SliverList.list(children: [
                        if (hits.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                            child: Text(tr('Messages', 'Messages'), style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).hintColor)),
                          ),
                        for (final m in hits)
                          ListTile(
                            leading: Avatar(name: titles[m.chatId]!.title, seed: m.chatId, size: 44, photo: titles[m.chatId]!.contact?.photo ?? ''),
                            title: Row(children: [
                              Expanded(child: Text(titles[m.chatId]!.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                              Text(chatListTime(m.ts), style: Theme.of(context).textTheme.bodySmall),
                            ]),
                            subtitle: _Highlight(text: AppDb.previewOf(m), query: q),
                            onTap: () => openChat(context, m.chatId),
                          ),
                      ]);
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// A message with the searched words in bold.
class _Highlight extends StatelessWidget {
  final String text;
  final String query;
  const _Highlight({required this.text, required this.query});

  @override
  Widget build(BuildContext context) {
    final low = text.toLowerCase();
    final at = low.indexOf(query.toLowerCase());
    if (at < 0) return Text(text, maxLines: 2, overflow: TextOverflow.ellipsis);
    final from = at > 30 ? at - 30 : 0;
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: (from > 0 ? '…' : '') + text.substring(from, at)),
        TextSpan(text: text.substring(at, at + query.length), style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.crimson)),
        TextSpan(text: text.substring(at + query.length)),
      ]),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _ShelfRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final VoidCallback onTap;
  const _ShelfRow({required this.icon, required this.label, required this.onTap, this.count = 0});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: SizedBox(width: 52, child: Icon(icon, color: Theme.of(context).hintColor)),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: count > 0 ? Text('$count', style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)) : null,
        onTap: onTap,
      );
}

class ChatTile extends StatelessWidget {
  final ChatRow row;
  final bool online;
  final String? typing;
  final bool active; // open in the chat pane (computers)
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onHold;
  final VoidCallback? onAvatar; // a tap on the picture
  const ChatTile({
    super.key,
    required this.row,
    required this.online,
    required this.onTap,
    required this.onHold,
    this.onAvatar,
    this.typing,
    this.selected = false,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = row.chat;
    final hint = theme.hintColor;
    final muted = isMuted(c);
    final unread = c.unread > 0 || c.markedUnread;
    final badge = muted ? hint : Brand.crimson;
    return Material(
      color: selected ? Brand.crimson.withValues(alpha: 0.12) : (active ? theme.colorScheme.onSurface.withValues(alpha: 0.07) : Colors.transparent),
      child: InkWell(
        onTap: onTap,
        onLongPress: onHold,
        onSecondaryTap: onHold,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Stack(clipBehavior: Clip.none, children: [
              GestureDetector(
                onTap: onAvatar,
                child: Hero(
                  tag: 'avatar-${c.peerId}',
                  child: row.group != null ? GroupAvatar(group: row.group!) : Avatar(name: row.title, seed: c.peerId, online: online, group: c.isGroup, photo: row.contact?.photo ?? ''),
                ),
              ),
              if (selected)
                const Positioned(
                  right: -2,
                  bottom: -2,
                  child: CircleAvatar(radius: 11, backgroundColor: Brand.mint, child: Icon(Icons.check_rounded, size: 15, color: Colors.white)),
                ),
            ]),
            const SizedBox(width: 14),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(row.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
                  ),
                  Text(chatListTime(c.lastTs),
                      style: TextStyle(fontSize: 12, color: unread ? badge : hint, fontWeight: unread ? FontWeight.w700 : FontWeight.w400)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  if (c.timer > 0) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.timer_outlined, size: 15, color: hint)),
                  if (typing == null && c.lastFromMe && row.lastStatus != null)
                    Padding(padding: const EdgeInsets.only(right: 4), child: StatusTicks(status: row.lastStatus!, color: hint, size: 16)),
                  if (typing == null && (Prefs.drafts.value[c.peerId]?.trim().isNotEmpty ?? false))
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: tr('Draft: ', 'Draft: '), style: const TextStyle(color: Brand.mint, fontWeight: FontWeight.w700)),
                          TextSpan(text: Prefs.drafts.value[c.peerId]!.trim().replaceAll('\n', ' ')),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: hint),
                      ),
                    )
                  else
                  Expanded(
                    child: Text(
                      typing != null
                          ? (typing == 'recording' ? tr('voice note record ho raha hai…', 'recording audio…') : tr('likh rahe hain…', 'typing…'))
                          : L10n.known(c.lastText),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: typing != null ? Brand.mint : (unread ? theme.colorScheme.onSurface : hint),
                        fontWeight: typing != null || unread ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (muted) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Icons.volume_off_rounded, size: 17, color: hint)),
                  if (c.pinned) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Icons.push_pin_rounded, size: 15, color: hint)),
                  if (c.unread > 0)
                    Container(
                      margin: const EdgeInsets.only(left: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      constraints: const BoxConstraints(minWidth: 22),
                      decoration: BoxDecoration(color: badge, borderRadius: BorderRadius.circular(11)),
                      child: Text('${c.unread}',
                          textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                    )
                  else if (c.markedUnread)
                    Container(margin: const EdgeInsets.only(left: 8), width: 12, height: 12, decoration: BoxDecoration(color: badge, shape: BoxShape.circle)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Archived or locked chats.
class ShelfScreen extends StatefulWidget {
  final ChatShelf shelf;
  const ShelfScreen({super.key, required this.shelf});

  @override
  State<ShelfScreen> createState() => _ShelfScreenState();
}

class _ShelfScreenState extends State<ShelfScreen> {
  final _sel = ValueNotifier<Set<String>>({});

  @override
  void dispose() {
    _sel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: _sel,
        builder: (context, sel, _) => PopScope(
          canPop: sel.isEmpty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _sel.value = {};
          },
          child: WideFrame(child: Scaffold(
            appBar: sel.isNotEmpty
                ? chatSelectionBar(context, _sel, shelf: widget.shelf)
                : AppBar(title: Text(widget.shelf == ChatShelf.archived ? tr('Archived', 'Archived') : tr('Locked chats', 'Locked chats'))),
            body: ChatList(query: '', selection: _sel, shelf: widget.shelf),
          )),
        ),
      );
}

/// The app bar while chats are chosen: pin, mute, archive, delete and more.
PreferredSizeWidget chatSelectionBar(BuildContext context, ValueNotifier<Set<String>> sel, {ChatShelf shelf = ChatShelf.main}) {
  final s = Services.of(context);
  final ids = sel.value;
  void done() => sel.value = {};
  return AppBar(
    leading: IconButton(tooltip: tr('Band karein', 'Close'), icon: const Icon(Icons.close_rounded), onPressed: done),
    title: Text('${ids.length}'),
    actions: [
      FutureBuilder<List<Chat>>(
        future: Future.wait(ids.map((id) => s.db.chat(id))).then((l) => l.whereType<Chat>().toList()),
        builder: (context, snap) {
          final chats = snap.data ?? const <Chat>[];
          final allPinned = chats.isNotEmpty && chats.every((c) => c.pinned);
          final allMuted = chats.isNotEmpty && chats.every(isMuted);
          final allFav = chats.isNotEmpty && chats.every((c) => c.favorite);
          final anyUnread = chats.any((c) => c.unread > 0 || c.markedUnread);
          return Row(mainAxisSize: MainAxisSize.min, children: [
            if (shelf == ChatShelf.main)
              IconButton(
                tooltip: allPinned ? tr('Unpin', 'Unpin') : tr('Pin', 'Pin'),
                icon: Icon(allPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
                onPressed: () async {
                  for (final id in ids) {
                    await s.db.togglePin(id, !allPinned);
                  }
                  done();
                },
              ),
            IconButton(
              tooltip: allMuted ? tr('Unmute', 'Unmute') : tr('Mute', 'Mute'),
              icon: Icon(allMuted ? Icons.volume_up_rounded : Icons.volume_off_rounded),
              onPressed: () async {
                if (allMuted) {
                  await s.db.setMuted(ids, 0);
                } else {
                  final until = await askMute(context);
                  if (until == null) return;
                  await s.db.setMuted(ids, until);
                }
                done();
              },
            ),
            if (shelf != ChatShelf.locked)
              IconButton(
                tooltip: shelf == ChatShelf.archived ? tr('Unarchive', 'Unarchive') : tr('Archive', 'Archive'),
                icon: Icon(shelf == ChatShelf.archived ? Icons.unarchive_outlined : Icons.archive_outlined),
                onPressed: () async {
                  await s.db.setArchived(ids, shelf != ChatShelf.archived);
                  done();
                },
              ),
            IconButton(
              tooltip: tr('Delete', 'Delete'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(ids.length == 1 ? tr('Chat delete karein?', 'Delete this chat?') : tr('${ids.length} chats delete karein?', 'Delete ${ids.length} chats?')),
                    content: Text(tr('Is phone se messages mit jayenge. Doosron ke phones par rahenge.', 'Messages are removed from this phone. They stay on the other phones.')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Rehne dein', 'Cancel'))),
                      TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Delete', 'Delete'), style: const TextStyle(color: Brand.crimson))),
                    ],
                  ),
                );
                if (ok != true) return;
                for (final id in ids) {
                  // A group keeps its membership: only its messages go.
                  id.startsWith('g_') ? await s.db.clearChat(id) : await s.db.deleteChat(id);
                }
                done();
              },
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'read':
                    for (final id in ids) {
                      await s.db.markChatRead(id);
                    }
                  case 'unread':
                    await s.db.setMarkedUnread(ids, true);
                  case 'fav':
                    await s.db.setFavorite(ids, !allFav);
                  case 'list':
                    if (!await addToChatLists(context, ids)) return;
                  case 'lock':
                    if (!await ChatLock.available()) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr('Is device par screen lock (PIN ya fingerprint) nahi laga', 'This device has no screen lock (PIN or fingerprint)'))));
                      }
                      return;
                    }
                    if (!await ChatLock.unlock()) return;
                    await s.db.setLocked(ids, shelf != ChatShelf.locked);
                }
                done();
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: anyUnread ? 'read' : 'unread', child: Text(anyUnread ? tr('Parha hua mark karein', 'Mark as read') : tr('Unread mark karein', 'Mark as unread'))),
                PopupMenuItem(value: 'fav', child: Text(allFav ? tr('Favourites se hatayein', 'Remove from favourites') : tr('Favourites mein dalein', 'Add to favourites'))),
                PopupMenuItem(value: 'list', child: Text(tr('List mein dalein', 'Add to a list'))),
                PopupMenuItem(value: 'lock', child: Text(shelf == ChatShelf.locked ? tr('Lock hatayein', 'Unlock chat') : tr('Chat lock karein', 'Lock chat'))),
              ],
            ),
          ]);
        },
      ),
    ],
  );
}

/// Asks for a name and makes an empty list; its name, or null.
Future<String?> newChatList(BuildContext context) async {
  final name = (await askText(context, title: tr('Nayi list', 'New list'), hint: tr('Jaise: Family, Kaam', 'Like: Family, Work')))?.trim() ?? '';
  if (name.isEmpty) return null;
  if (!Prefs.chatLists.value.containsKey(name)) await Prefs.setChatLists({...Prefs.chatLists.value, name: const []});
  return name;
}

/// Puts [ids] in one of my lists, or takes them out if they are all there.
Future<bool> addToChatLists(BuildContext context, Iterable<String> ids) async {
  var name = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        for (final e in Prefs.chatLists.value.entries)
          ListTile(
            leading: Icon(ids.every(e.value.contains) ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded),
            title: Text(e.key),
            onTap: () => Navigator.pop(ctx, e.key),
          ),
        ListTile(leading: const Icon(Icons.add_rounded), title: Text(tr('Nayi list', 'New list')), onTap: () => Navigator.pop(ctx, '')),
      ]),
    ),
  );
  if (name == '' && context.mounted) name = await newChatList(context);
  if (name == null || name.isEmpty) return false;
  final now = Prefs.chatLists.value[name] ?? const <String>[];
  final all = ids.every(now.contains);
  await Prefs.setChatLists({...Prefs.chatLists.value, name: all ? [for (final i in now) if (!ids.contains(i)) i] : {...now, ...ids}.toList()});
  return true;
}

/// For how long to mute: 8 hours, a week, always. Returns the end in ms.
Future<int?> askMute(BuildContext context) => showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr('Kitni der mute rahe?', 'Mute notifications for')),
        children: [
          for (final (d, l) in [
            (const Duration(hours: 8), tr('8 ghante', '8 hours')),
            (const Duration(days: 7), tr('1 hafta', '1 week')),
            (null, tr('Hamesha', 'Always')),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, d == null ? ChatsDb.mutedAlways : DateTime.now().add(d).millisecondsSinceEpoch),
              child: Text(l),
            ),
        ],
      ),
    );
