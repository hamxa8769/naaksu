import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';

import '../data/db.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Picks up to [max] chats to forward messages to. Returns their ids.
Future<List<String>?> pickForwardTargets(BuildContext context, {int max = 5}) =>
    Navigator.of(context).push<List<String>>(MaterialPageRoute(builder: (_) => _ForwardScreen(max: max)));

class _ForwardScreen extends StatefulWidget {
  final int max;
  const _ForwardScreen({required this.max});

  @override
  State<_ForwardScreen> createState() => _ForwardScreenState();
}

class _ForwardScreenState extends State<_ForwardScreen> {
  final _picked = <String>[];
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return WideFrame(child: Scaffold(
      appBar: AppBar(
        title: Text(_picked.isEmpty ? tr('Forward karein', 'Forward to') : tr('${_picked.length} chune', '${_picked.length} selected')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: TextField(
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              decoration: InputDecoration(hintText: tr('Talaash karein…', 'Search…'), prefixIcon: const Icon(Icons.search_rounded)),
            ),
          ),
        ),
      ),
      floatingActionButton: _picked.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: tr('Bhejein', 'Send'),
              onPressed: () => Navigator.pop(context, List.of(_picked)),
              child: const Icon(Icons.send_rounded),
            ),
      body: StreamBuilder<List<ChatRow>>(
        stream: s.db.watchChats(),
        builder: (context, snap) {
          final rows = [
            for (final r in snap.data ?? const <ChatRow>[])
              if (_q.isEmpty || r.title.toLowerCase().contains(_q)) r,
          ];
          if (snap.hasData && rows.isEmpty) {
            return EmptyState(icon: Icons.forum_outlined, title: tr('Koi chat nahi', 'No chats'), text: '');
          }
          return ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final r = rows[i];
              final id = r.chat.peerId;
              final on = _picked.contains(id);
              return CheckboxListTile(
                value: on,
                onChanged: (v) {
                  if (v == true && _picked.length >= widget.max) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(
                          content: Text(tr('Ek waqt mein ${widget.max} chats tak', 'Up to ${widget.max} chats at a time'))));
                    return;
                  }
                  setState(() => v == true ? _picked.add(id) : _picked.remove(id));
                },
                activeColor: Brand.crimson,
                secondary: Avatar(name: r.title, seed: id, size: 44, photo: r.contact?.photo ?? ''),
                title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: r.chat.isGroup ? Text(tr('Group', 'Group')) : null,
              );
            },
          );
        },
      ),
    ));
  }
}
