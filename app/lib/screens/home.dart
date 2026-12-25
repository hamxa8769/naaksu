import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/companion.dart';
import 'agent_extras.dart';

import '../data/db_chats.dart';
import '../data/notify.dart';
import '../data/session.dart';
import '../data/sync.dart';
import '../theme.dart';
import 'chat.dart';
import 'chat_list.dart';
import '../widgets/chat_lock.dart';
import '../widgets/chat_pane.dart';
import '../widgets/common.dart';
import '../widgets/logo.dart';
import '../widgets/wide_frame.dart';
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
    if (chatId == Notify.agentPayload) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NaaksuChatScreen()));
      return;
    }
    _openHere(chatId);
  }

  /// Beside the list on a computer, over it on a phone.
  Future<void> _openHere(String chatId) async {
    if (!_computer && !twoPane(MediaQuery.sizeOf(context))) return openChat(context, chatId);
    final c = await Services.of(context).db.chat(chatId);
    if ((c?.locked ?? false) && !await ChatLock.unlock()) return;
    if (mounted) _open.value = chatId;
  }
  String _query = '';
  bool _searching = false;

  @override
  void dispose() {
    _taps?.cancel();
    _sel.dispose();
    _open.dispose();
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

  /// The chat open in the right-hand pane on a computer.
  final _open = ValueNotifier<String?>(null);

  // The open chat keeps its place, draft and scroll when the window changes size.
  var _pane = GlobalKey<NavigatorState>();
  String? _paneFor;

  static final _computer = defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS;

  Widget _chatPane(BuildContext context, String id, Size size) {
    if (_paneFor != id) {
      _paneFor = id;
      _pane = GlobalKey<NavigatorState>();
    }
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(size: size), // bubbles and panels fit the pane, not the window
      child: Navigator(key: _pane, onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => ChatScreen(peerId: id))),
    );
  }

  /// A window too small for both: the chat over the list, with a way back.
  Widget _single(BuildContext context, Set<String> sel, Size size) => ValueListenableBuilder<String?>(
        valueListenable: _open,
        builder: (context, id, _) {
          if (id == null && !_computer) return _phone(context, sel);
          return ChatPaneScope(
            current: _open,
            alone: true,
            child: Builder(
              builder: (context) => id == null
                  ? _phone(context, sel)
                  : PopScope(
                      canPop: false,
                      onPopInvokedWithResult: (didPop, _) async {
                        if (!didPop && !(await _pane.currentState?.maybePop() ?? false)) _open.value = null;
                      },
                      child: _chatPane(context, id, size),
                    ),
            ),
          );
        },
      );

  Widget _scaffold(BuildContext context, Set<String> sel) {
    MascotTopics.at(context, const ['chats', 'updates', 'calls', 'agent'][_tab]);
    return LayoutBuilder(
      builder: (context, box) => twoPane(box.biggest) ? _desktop(context, sel, box.biggest) : _single(context, sel, box.biggest),
    );
  }

  /// WhatsApp Desktop's layout: a rail, the list, and the open chat.
  Widget _desktop(BuildContext context, Set<String> sel, Size size) {
    final s = Services.of(context);
    final list = (size.width * 0.38).clamp(250.0, 400.0);
    void go(int i) => setState(() {
          _tab = i;
          _sel.value = {};
        });
    return ChatPaneScope(
      current: _open,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): () => _newChat(context),
          const SingleActivator(LogicalKeyboardKey.keyN, control: true, shift: true): () => startNewGroup(context),
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): () => setState(() {
                _tab = 0;
                _searching = true;
              }),
          const SingleActivator(LogicalKeyboardKey.escape): () => _open.value = null,
          const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(onSignOut: widget.onSignOut))),
          for (var i = 0; i < 4; i++) SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i), control: true): () => go(i),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: Row(children: [
              NavigationRail(
                selectedIndex: _tab,
                onDestinationSelected: go,
                labelType: NavigationRailLabelType.all,
                leading: const Padding(padding: EdgeInsets.only(top: 8, bottom: 12), child: NaaksuLogo(size: 40)),
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (size.height >= 620) IconButton(
                          tooltip: tr('Starred messages', 'Starred messages'),
                          icon: const Icon(Icons.star_outline_rounded),
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StarredScreen())),
                        ),
                        IconButton(
                          tooltip: 'Settings (Ctrl+,)',
                          icon: const Icon(Icons.settings_outlined),
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(onSignOut: widget.onSignOut))),
                        ),
                        if (size.height >= 620) const SizedBox(height: 8),
                        if (size.height >= 620) Tooltip(message: '${s.myName}\n${s.myPhone}', child: Avatar(name: s.myName, seed: s.myId, size: 36)),
                      ]),
                    ),
                  ),
                ),
                destinations: const [
                  NavigationRailDestination(icon: Icon(Icons.chat_bubble_outline_rounded), selectedIcon: Icon(Icons.chat_bubble_rounded), label: Text('Chats')),
                  NavigationRailDestination(icon: Icon(Icons.blur_circular_outlined), selectedIcon: Icon(Icons.blur_circular_rounded), label: Text('Updates')),
                  NavigationRailDestination(icon: Icon(Icons.call_outlined), selectedIcon: Icon(Icons.call_rounded), label: Text('Calls')),
                  NavigationRailDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome_rounded), label: Text('Agent')),
                ],
              ),
              const VerticalDivider(width: 1),
              SizedBox(width: list, child: _phone(context, sel, desktop: true)),
              const VerticalDivider(width: 1),
              Expanded(
                child: ValueListenableBuilder<String?>(
                  valueListenable: _open,
                  builder: (context, id, _) => id == null
                      ? const _DesktopWelcome()
                      : _chatPane(context, id, Size(size.width - list - 82, size.height)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _phone(BuildContext context, Set<String> sel, {bool desktop = false}) {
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
        0 => MascotPerch(id: 'new_chat', child: FloatingActionButton(
            tooltip: tr('Nayi chat', 'New chat'),
            onPressed: () => _newMenu(context),
            child: const Icon(Icons.add_comment_rounded),
          )),
        1 => MascotPerch(id: 'new_chat', child: FloatingActionButton(
            tooltip: 'Status',
            onPressed: () => composeStatus(context),
            child: const Icon(Icons.camera_alt_rounded),
          )),
        _ => null,
      },
      bottomNavigationBar: desktop ? null : MascotPerch(id: 'nav', child: NavigationBar(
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
      )),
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
    if (peerId != null && mounted) await _openHere(peerId);
  }
}


/// The right-hand pane before a chat is chosen.
class _DesktopWelcome extends StatelessWidget {
  const _DesktopWelcome();

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const NaaksuLogo(size: 96),
            const SizedBox(height: 20),
            Text(tr('Naaksu computer par', 'Naaksu for desktop'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Text(tr('Baayen taraf se chat chunein, ya Ctrl+N se nayi chat shuru karein.', 'Pick a chat on the left, or press Ctrl+N to start a new one.'),
                textAlign: TextAlign.center, style: TextStyle(color: hint)),
            const SizedBox(height: 24),
            Wrap(spacing: 18, runSpacing: 8, alignment: WrapAlignment.center, children: [
              for (final (k, v) in [
                ('Ctrl+N', tr('Nayi chat', 'New chat')),
                ('Ctrl+Shift+N', tr('Naya group', 'New group')),
                ('Ctrl+F', tr('Talaash', 'Search')),
                ('Ctrl+1…4', tr('Tabs', 'Tabs')),
                ('Esc', tr('Chat band', 'Close chat')),
                ('Ctrl+,', 'Settings'),
              ])
                Text.rich(TextSpan(children: [
                  TextSpan(text: k, style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: '  $v', style: TextStyle(color: hint)),
                ])),
            ]),
            const SizedBox(height: 32),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_rounded, size: 14, color: hint),
              const SizedBox(width: 6),
              Text(tr('Aap ke messages end-to-end encrypted hain', 'Your messages are end-to-end encrypted'), style: TextStyle(color: hint, fontSize: 13)),
            ]),
          ]),
        ),
      ),
    );
  }
}
