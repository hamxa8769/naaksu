import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/agent.dart';
import '../data/api.dart';
import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/prefs.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/companion.dart';
import '../widgets/mascot.dart';
import '../widgets/wide_frame.dart';
import 'agent.dart';

String creditsText(double c) => NumberFormat('#,##0.##').format(c);

/// Naaksu's face, for the agent's side of the conversation.
class MascotFace extends StatelessWidget {
  final double size;
  const MascotFace({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Brand.charcoal, borderRadius: BorderRadius.circular(size * 0.34)),
        // The figure is drawn larger than the tile and moved down: head and shoulders.
        child: OverflowBox(
          maxWidth: size * 1.9,
          maxHeight: size * 2.28,
          alignment: const Alignment(0, -0.92),
          child: CustomPaint(size: Size(size * 1.9, size * 2.28), painter: MascotPainter(const MascotPose(yaw: 0.25))),
        ),
      );
}

/// The agent as a chat with Naaksu, opened from the chat list.
class NaaksuChatScreen extends StatelessWidget {
  const NaaksuChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'chat'); // he is in the conversation, not strolling over it
    return WideFrame(
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Row(children: [
            const MascotFace(),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Naaksu', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text(tr('Aap ka AI saathi', 'Your AI buddy'), style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
            ]),
          ]),
        ),
        body: const AgentTab(),
      ),
    );
  }
}

/// Smart mode's model and what is left on it. Tap to change.
class ModelBar extends StatefulWidget {
  const ModelBar({super.key});

  @override
  State<ModelBar> createState() => _ModelBarState();
}

class _ModelBarState extends State<ModelBar> {
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    Services.of(context).agent.refreshAccount();
  }

  @override
  Widget build(BuildContext context) {
    final agent = Services.of(context).agent;
    return ListenableBuilder(
      listenable: Listenable.merge([agent.account, agent.model]),
      builder: (context, _) {
        final a = agent.account.value;
        if (a == null || a.models.isEmpty) return const SizedBox.shrink();
        final m = a.models.firstWhere((x) => x.id == agent.model.value, orElse: () => a.models.first);
        final left = m.free ? tr('aaj ${a.freeLeft} muft sawal baqi', '${a.freeLeft} free questions left today') : tr('${creditsText(a.credits)} credits', '${creditsText(a.credits)} credits');
        return Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
            child: MascotPerch(
              id: 'model',
              child: ActionChip(
                avatar: const Icon(Icons.auto_awesome_rounded, size: 17, color: Brand.crimson),
                label: Text('${m.label} · $left'),
                onPressed: () => pickModel(context, agent),
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<void> pickModel(BuildContext context, AgentController agent) async {
  await agent.refreshAccount();
  final a = agent.account.value;
  if (a == null || !context.mounted) return;
  final hint = Theme.of(context).hintColor;
  final picked = await showModalBottomSheet<AiModel>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
          ListTile(
            title: Text(tr('${creditsText(a.credits)} credits', '${creditsText(a.credits)} credits'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            subtitle: Text(tr('Muft: aaj ${a.freeLeft} / ${a.freePerDay} sawal baqi', 'Free: ${a.freeLeft} of ${a.freePerDay} questions left today')),
          ),
          const Divider(),
          for (final m in a.models)
            ListTile(
              leading: Icon(m.id == agent.model.value ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: m.id == agent.model.value ? Brand.crimson : hint),
              title: Text(m.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(m.free
                  ? tr('Muft, rozana ki had ke saath', 'Free, with a daily limit')
                  : tr('${m.provider} · 1,000 tokens (taqreeban 750 alfaaz): parhna ${creditsText(m.inPer1k)}, likhna ${creditsText(m.outPer1k)} credits',
                      '${m.provider} · per 1,000 tokens (about 750 words): ${creditsText(m.inPer1k)} to read, ${creditsText(m.outPer1k)} to write, in credits')),
              enabled: m.free || a.credits > 0,
              onTap: () => Navigator.pop(ctx, m),
            ),
          if (a.models.any((m) => !m.free) && a.credits <= 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(tr('Credits abhi app mein nahi bikte; Naaksu ki team inhein aap ke account mein daalti hai.', 'Credits are not sold in the app yet; the Naaksu team adds them to your account.'), style: TextStyle(color: hint)),
            ),
          if (a.history.isNotEmpty) ...[
            const Divider(),
            Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 2), child: Text(tr('Hisaab', 'History'), style: const TextStyle(fontWeight: FontWeight.w700))),
            for (final h in a.history)
              ListTile(
                dense: true,
                title: Text(h.kind == 'grant' ? tr('Credits aaye${h.note.isEmpty ? '' : ': ${h.note}'}', 'Added${h.note.isEmpty ? '' : ': ${h.note}'}') : h.note),
                subtitle: Text(DateFormat('d MMM, h:mm a').format(h.at)),
                trailing: Text('${h.credits > 0 ? '+' : ''}${creditsText(h.credits)}', style: TextStyle(fontWeight: FontWeight.w700, color: h.credits > 0 ? Brand.mint : null)),
              ),
          ],
        ]),
      ),
    ),
  );
  if (picked == null || picked.id == agent.model.value || !context.mounted) return;
  // Another company will read what the agent looks at: say so, once each.
  if (!picked.free && !Prefs.aiConsent.value.contains(picked.provider)) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('${picked.label} istemal karein?', 'Use ${picked.label}?')),
        content: Text(tr(
            'Jab aap kuch poochenge, to jo chats agent ko parhni hon woh us waqt ${picked.provider} ko bheji jayengi, jo inhein apni privacy policy ke mutabiq dekhta hai. Har sawal ke credits katenge.',
            'When you ask something, the chats the agent needs to read are sent to ${picked.provider} for that request, under its own privacy policy. Each question uses credits.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Rehne dein', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Theek hai', 'OK'))),
        ],
      ),
    );
    if (ok != true) return;
    await Prefs.addAiConsent(picked.provider);
  }
  agent.setModel(picked.id);
}

/// What the agent will do later, and adding to it by hand.
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  static String _when(AgentJob j) {
    final t = DateTime.fromMillisecondsSinceEpoch(j.at);
    return switch (j.repeat) {
      'daily' => tr('Rozana ${DateFormat('h:mm a').format(t)}', 'Every day at ${DateFormat('h:mm a').format(t)}'),
      'weekly' => tr('Har hafte, agla ${DateFormat('d MMM, h:mm a').format(t)}', 'Every week, next ${DateFormat('d MMM, h:mm a').format(t)}'),
      _ => DateFormat('d MMM y, h:mm a').format(t),
    };
  }

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'tasks');
    final s = Services.of(context);
    return WideFrame(
      child: Scaffold(
        appBar: AppBar(title: Text(tr('Tasks aur yaad-dihaniyan', 'Tasks and reminders'))),
        floatingActionButton: MascotPerch(id: 'new_chat', child: FloatingActionButton(
          heroTag: null,
          tooltip: tr('Naya', 'New'),
          onPressed: () async {
            final r = await showDialog<(String, DateTime, String, bool)>(context: context, builder: (_) => const _NewTask());
            if (r != null) await s.tasks.add(r.$1, r.$2, r.$3, r.$4);
          },
          child: const Icon(Icons.add_rounded),
        )),
        body: StreamBuilder<List<AgentJob>>(
          stream: s.db.watchJobs(),
          builder: (context, snap) {
            final jobs = snap.data ?? const <AgentJob>[];
            if (jobs.isEmpty) {
              return EmptyState(
                icon: Icons.alarm_rounded,
                title: tr('Abhi kuch nahi', 'Nothing here yet'),
                text: tr('+ dabayein, ya Smart mode mein agent se kahein: "kal 5 baje Ali ko call karna yaad dilana".', 'Tap +, or tell the agent in Smart mode: "remind me to call Ali tomorrow at 5".'),
              );
            }
            return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
              for (final j in jobs)
                ListTile(
                  leading: Icon(j.reminder ? Icons.alarm_rounded : Icons.auto_awesome_rounded, color: Brand.crimson),
                  title: Text(j.what),
                  subtitle: Text('${_when(j)} · ${j.reminder ? tr('yaad-dihani', 'reminder') : tr('agent ka kaam', 'agent task')}'),
                  trailing: IconButton(tooltip: tr('Hatayein', 'Remove'), icon: const Icon(Icons.delete_outline_rounded), onPressed: () => s.tasks.remove(j.id)),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                    tr('Phone par yaad-dihani app band ho tab bhi aati hai; computer par app khuli honi chahiye. Agent ka kaam app khuli hone par chalta hai; band ho to notification aata hai aur app khulte hi kaam shuru hota hai. Message ya call se pehle ijazat hamesha maangi jati hai.',
                        'On a phone, reminders come even when the app is closed; on a computer the app must be open. An agent task runs while the app is open; if it is closed you get a notification, and the task starts when you open the app. It always asks before a message or call.'),
                    style: TextStyle(color: Theme.of(context).hintColor)),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _NewTask extends StatefulWidget {
  const _NewTask();

  @override
  State<_NewTask> createState() => _NewTaskState();
}

class _NewTaskState extends State<_NewTask> {
  final _what = TextEditingController();
  late DateTime _at;
  String _repeat = 'none';
  bool _reminder = true;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now().add(const Duration(hours: 1));
    _at = DateTime(n.year, n.month, n.day, n.hour);
  }

  @override
  void dispose() {
    _what.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: _at, firstDate: DateTime(now.year, now.month, now.day), lastDate: now.add(const Duration(days: 365)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_at));
    if (t != null && mounted) setState(() => _at = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final ok = _what.text.trim().isNotEmpty && _at.isAfter(DateTime.now());
    return AlertDialog(
      title: Text(tr('Naya kaam', 'New task')),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
                controller: _what,
                autofocus: true,
                maxLength: 500,
                minLines: 1,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(hintText: tr('Kya yaad dilana ya karna hai?', 'What should I remind you of, or do?'))),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Agent khud kare', 'Let the agent do it')),
              subtitle: Text(_reminder ? tr('Abhi: sirf yaad dilaye', 'Now: only a reminder') : tr('Smart mode chahiye', 'Needs Smart mode')),
              value: !_reminder,
              onChanged: (v) => setState(() => _reminder = !v),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_rounded),
              title: Text(DateFormat('d MMM y, h:mm a').format(_at)),
              subtitle: _at.isAfter(DateTime.now()) ? null : Text(tr('Yeh waqt guzar chuka hai', 'This time has passed'), style: const TextStyle(color: Brand.crimson)),
              onTap: _pickTime,
            ),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'none', label: Text(tr('Ek dafa', 'Once'))),
                ButtonSegment(value: 'daily', label: Text(tr('Rozana', 'Daily'))),
                ButtonSegment(value: 'weekly', label: Text(tr('Hafta', 'Weekly'))),
              ],
              selected: {_repeat},
              onSelectionChanged: (v) => setState(() => _repeat = v.first),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Rehne dein', 'Cancel'))),
        FilledButton(onPressed: ok ? () => Navigator.pop(context, (_what.text.trim(), _at, _repeat, _reminder)) : null, child: Text(tr('Save', 'Save'))),
      ],
    );
  }
}
