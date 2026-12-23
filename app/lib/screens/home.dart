import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/notify.dart';
import '../data/session.dart';
import '../data/sync.dart';
import '../theme.dart';
import 'chat.dart';
import 'chat_list.dart';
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
  final _sel = ValueNotifier<Set<String>>({}); // chats chosen with a long press
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    // A tapped notification opens its chat.
    _taps = Notify.taps.stream.listen(_openFromNotification);
    final first = Notify.launchedFor;
    if (first != null && first.isNotEmpty) {
      Notify.launchedFor = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openFromNotification(first));
    }
  }

  void _openFromNotification(String chatId) {
    Notify.launchedFor = null;
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    openChat(context, chatId);
  }
  String _query = '';
  bool _searching = false;

  @override
  void dispose() {
    _taps?.cancel();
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
          child: _scaffold(context, sel),
        ),
      );

  Widget _scaffold(BuildContext context, Set<String> sel) {
    final s = Services.of(context);
    return Scaffold(
      appBar: sel.isNotEmpty && _tab == 0 ? chatSelectionBar(context, _sel) : AppBar(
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
        ChatList(query: _query, selection: _sel),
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
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          _sel.value = {};
        }),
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

