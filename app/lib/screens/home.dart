import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../data/session.dart';
import '../data/sync.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'chat.dart';
import 'new_chat.dart';
import 'settings.dart';
import 'starred.dart';
import 'agent.dart';
import 'calls.dart';
import 'group.dart';
import 'status.dart';
import '../l10n.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onSignOut;
  const HomeScreen({super.key, required this.onSignOut});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  String _query = '';
  bool _searching = false;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: InputDecoration(hintText: tr('Talaash karein…', 'Search…'), filled: false, border: InputBorder.none),
                onChanged: (v) => setState(() => _query = v.toLowerCase()),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Naaksu'),
                ValueListenableBuilder(
                  valueListenable: s.sync.state,
                  builder: (_, st, _) => AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    child: st == ConnState.online
                        ? const SizedBox.shrink()
                        : Text(st == ConnState.connecting ? tr('Jor rahe hain…', 'Connecting…') : tr('Offline · messages baad mein chale jayenge', 'Offline · messages will send later'),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Theme.of(context).hintColor)),
                  ),
                ),
              ]),
        actions: [
          IconButton(
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() {
              _searching = !_searching;
              _query = '';
            }),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) {
              if (v == 'logout') widget.onSignOut();
              if (v == 'group') startNewGroup(context);
              if (v == 'starred') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StarredScreen()));
              if (v == 'settings') {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(onSignOut: widget.onSignOut)));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: Text('${s.myName}\n${s.myPhone}')),
              PopupMenuItem(value: 'group', child: Text(tr('Naya group', 'New group'))),
              PopupMenuItem(value: 'starred', child: Text(tr('Starred messages', 'Starred messages'))),
              const PopupMenuItem(value: 'settings', child: Text('Settings')),
              const PopupMenuItem(value: 'logout', child: Text('Log out')),
            ],
          ),
        ],
      ),
      body: IndexedStack(index: _tab, children: [
        _ChatList(query: _query),
        const StatusTab(),
        const CallsTab(),
        const AgentTab(),
      ]),
      floatingActionButton: switch (_tab) {
        0 => FloatingActionButton(
            tooltip: tr('Nayi chat', 'New chat'),
            onPressed: () => _newMenu(context),
            child: const Icon(Icons.add_comment_rounded),
          ),
        1 => FloatingActionButton(
            tooltip: 'Status',
            onPressed: () => composeStatus(context),
            child: const Icon(Icons.camera_alt_rounded),
          ),
        _ => null,
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline_rounded), selectedIcon: Icon(Icons.chat_bubble_rounded), label: 'Chats'),
          NavigationDestination(icon: Icon(Icons.blur_circular_outlined), selectedIcon: Icon(Icons.blur_circular_rounded), label: 'Updates'),
          NavigationDestination(icon: Icon(Icons.call_outlined), selectedIcon: Icon(Icons.call_rounded), label: 'Calls'),
          NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome_rounded), label: 'Agent'),
        ],
      ),
    );
  }

  void _newMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const CircleAvatar(backgroundColor: Brand.crimson, child: Icon(Icons.person_add_rounded, color: Colors.white)),
            title: Text(tr('Nayi chat', 'New chat')),
            subtitle: Text(tr('Number ya email se kisi ko dhoondein', 'Find someone by number or email')),
            onTap: () {
              Navigator.pop(ctx);
              _newChat(context);
            },
          ),
          ListTile(
            leading: const CircleAvatar(backgroundColor: Brand.charcoal, child: Icon(Icons.group_add_rounded, color: Colors.white)),
            title: Text(tr('Naya group', 'New group')),
            subtitle: Text(tr('Encrypted group banayein', 'Create an encrypted group')),
            onTap: () {
              Navigator.pop(ctx);
              startNewGroup(context);
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _newChat(BuildContext context) async {
    final peerId = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const NewChatScreen()));
    if (peerId != null && context.mounted) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: peerId)));
    }
  }
}

class _ChatList extends StatelessWidget {
  final String query;
  const _ChatList({required this.query});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return StreamBuilder<List<ChatRow>>(
      stream: s.db.watchChats(),
      builder: (context, snap) {
        var rows = snap.data ?? const [];
        if (query.isNotEmpty) {
          rows = rows.where((r) => r.title.toLowerCase().contains(query) || r.chat.lastText.toLowerCase().contains(query)).toList();
        }
        if (snap.hasData && rows.isEmpty) {
          return EmptyState(
            icon: Icons.forum_outlined,
            title: query.isEmpty ? tr('Abhi koi chat nahi', 'No chats yet') : tr('Kuch nahi mila', 'Nothing found'),
            text: query.isEmpty ? tr('Neeche + dabayein aur kisi ka number ya email likh kar baat shuru karein.', 'Tap + below and enter someone\'s number or email to start.') : '',
          );
        }
        return ValueListenableBuilder(
          valueListenable: s.sync.presence,
          builder: (context, presence, _) => ValueListenableBuilder(
            valueListenable: s.sync.typing,
            builder: (context, typing, _) => ListView.builder(
              padding: const EdgeInsets.only(top: 4, bottom: 96),
              itemCount: rows.length,
              itemExtent: 80,
              itemBuilder: (context, i) => _ChatTile(
                row: rows[i],
                online: presence[rows[i].chat.peerId]?.online ?? false,
                typing: typing[rows[i].chat.peerId],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChatTile extends StatelessWidget {
  final ChatRow row;
  final bool online;
  final String? typing;
  const _ChatTile({required this.row, required this.online, this.typing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = row.chat;
    final hint = theme.hintColor;
    final unread = c.unread > 0;
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: c.peerId))),
      onLongPress: () => _menu(context),
      onSecondaryTap: () => _menu(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          Hero(tag: 'avatar-${c.peerId}', child: Avatar(name: row.title, seed: c.peerId, online: online, group: c.isGroup, photo: row.contact?.photo ?? '')),
          const SizedBox(width: 14),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(row.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
                ),
                if (c.pinned) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.push_pin_rounded, size: 14, color: hint)),
                Text(chatListTime(c.lastTs),
                    style: TextStyle(fontSize: 12, color: unread ? Brand.crimson : hint, fontWeight: unread ? FontWeight.w700 : FontWeight.w400)),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                if (typing == null && c.lastFromMe && row.lastStatus != null)
                  Padding(padding: const EdgeInsets.only(right: 4), child: StatusTicks(status: row.lastStatus!, color: hint, size: 16)),
                Expanded(
                  child: Text(
                    typing != null ? (typing == 'recording' ? tr('voice note record ho raha hai…', 'recording audio…') : tr('likh rahe hain…', 'typing…')) : L10n.known(c.lastText),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: typing != null ? Brand.mint : (unread ? theme.colorScheme.onSurface : hint),
                      fontWeight: typing != null || unread ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (unread)
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    constraints: const BoxConstraints(minWidth: 22),
                    decoration: BoxDecoration(color: Brand.crimson, borderRadius: BorderRadius.circular(11)),
                    child: Text('${c.unread}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  void _menu(BuildContext context) {
    final s = Services.of(context);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: Icon(row.chat.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
            title: Text(row.chat.pinned ? tr('Chat ko upar se hatayein', 'Unpin chat') : tr('Chat ko upar rakhein', 'Pin chat')),
            onTap: () {
              s.db.togglePin(row.chat.peerId, !row.chat.pinned);
              Navigator.pop(context);
            },
          ),
          ListTile(
            leading: const Icon(Icons.mark_chat_read_outlined),
            title: Text(tr('Parha hua mark karein', 'Mark as read')),
            onTap: () {
              s.db.markChatRead(row.chat.peerId);
              Navigator.pop(context);
            },
          ),
        ]),
      ),
    );
  }
}

