import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../data/db_social.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/media_widgets.dart';

/// "Calls" tab: the call history, with call-back buttons.
class CallsTab extends StatelessWidget {
  const CallsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return StreamBuilder<List<CallLogData>>(
      stream: s.db.watchCalls(),
      builder: (context, snap) {
        final calls = snap.data ?? const <CallLogData>[];
        if (snap.hasData && calls.isEmpty) {
          return const EmptyState(
            icon: Icons.call_rounded,
            title: 'Abhi koi call nahi',
            text: 'Kisi chat mein upar 📞 ya 🎥 dabayein. Calls end-to-end encrypted hain.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 96),
          itemCount: calls.length,
          itemBuilder: (context, i) => _CallTile(c: calls[i]),
        );
      },
    );
  }
}

class _CallTile extends StatelessWidget {
  final CallLogData c;
  const _CallTile({required this.c});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final missed = !c.outgoing && c.result != 'answered';
    final icon = c.outgoing ? Icons.call_made_rounded : Icons.call_received_rounded;
    final color = missed ? Brand.crimson : Brand.mint;
    final detail = switch (c.result) {
      'answered' => formatDuration(Duration(seconds: c.seconds)),
      'missed' => c.outgoing ? 'Jawab nahi mila' : 'Missed',
      'declined' => c.outgoing ? 'Reject hui' : 'Aap ne reject ki',
      _ => 'Nahi lagi',
    };
    return StreamBuilder<Contact?>(
      stream: s.db.watchContact(c.peerId),
      builder: (context, snap) {
        final name = (snap.data?.name.isNotEmpty ?? false) ? snap.data!.name : (snap.data?.phone ?? '…');
        return ListTile(
          leading: Avatar(name: name, seed: c.peerId, size: 48, photo: snap.data?.photo ?? ''),
          title: Text(name, style: TextStyle(fontWeight: FontWeight.w600, color: missed ? Brand.crimson : null)),
          subtitle: Row(children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Flexible(child: Text('${chatListTime(c.ts)} · $detail', overflow: TextOverflow.ellipsis)),
          ]),
          trailing: IconButton(
            tooltip: c.video ? 'Video call' : 'Voice call',
            icon: Icon(c.video ? Icons.videocam_outlined : Icons.call_outlined, color: Brand.crimson),
            onPressed: () => s.calls.start(c.peerId, video: c.video),
          ),
        );
      },
    );
  }
}
