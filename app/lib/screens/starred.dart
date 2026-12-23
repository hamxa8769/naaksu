import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../widgets/common.dart';
import 'chat.dart';

/// Messages starred in any chat, newest first.
class StarredScreen extends StatelessWidget {
  const StarredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Starred messages', 'Starred messages'))),
      body: StreamBuilder<List<Message>>(
        stream: s.db.watchStarred(),
        builder: (context, snap) {
          final msgs = snap.data ?? const <Message>[];
          if (snap.hasData && msgs.isEmpty) {
            return EmptyState(
              icon: Icons.star_outline_rounded,
              title: tr('Koi starred message nahi', 'No starred messages'),
              text: tr('Kisi message ko dabaye rakhein aur ⭐ dabayein, taake woh yahan mil jaye.',
                  'Touch and hold a message and tap ⭐ to find it here later.'),
            );
          }
          return StreamBuilder<List<ChatRow>>(
            stream: s.db.watchChats(),
            builder: (context, chats) {
              final titles = {for (final r in chats.data ?? const <ChatRow>[]) r.chat.peerId: r};
              return ListView.separated(
                itemCount: msgs.length,
                separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
                itemBuilder: (context, i) {
                  final m = msgs[i];
                  final chat = titles[m.chatId];
                  final title = chat?.title ?? '';
                  return ListTile(
                    leading: Avatar(name: title, seed: m.chatId, size: 44, photo: chat?.contact?.photo ?? ''),
                    title: Row(children: [
                      Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Text(chatListTime(m.ts), style: Theme.of(context).textTheme.bodySmall),
                    ]),
                    subtitle: Text(
                      '${m.fromMe ? '${tr('Aap', 'You')}: ' : ''}${AppDb.previewOf(m)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: tr('Star hatayein', 'Unstar'),
                      icon: const Icon(Icons.star_rounded, color: Color(0xFFF5B301)),
                      onPressed: () => s.db.setStarred([m.id], false),
                    ),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peerId: m.chatId))),
                  );
                },
              );
            },
          );
        },
      ),
    ));
  }
}
