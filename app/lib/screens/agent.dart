import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../agent/agent.dart';
import '../data/session.dart';
import '../theme.dart';
import '../l10n.dart';
import '../widgets/naaksu_stickers.dart';
import 'agent_extras.dart';

/// "Agent" tab: talk or type; the assistant reads chats and, with your tap,
/// sends messages, calls, makes groups and posts status.
class AgentTab extends StatefulWidget {
  const AgentTab({super.key});

  @override
  State<AgentTab> createState() => _AgentTabState();
}

class _AgentTabState extends State<AgentTab> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _speech = SpeechToText();
  final _tts = FlutterTts();
  bool _speechReady = false;
  bool _listening = false;
  bool _speakReplies = false;
  int _spokenUpTo = 0;

  AgentController get _agent => Services.of(context).agent;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  void _send([String? text]) {
    final t = text ?? _input.text;
    if (t.trim().isEmpty) return;
    _input.clear();
    _agent.send(t, smart: AppPrefs.agentMode.value == 'smart');
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    _speechReady = _speechReady ||
        await _speech.initialize(
          onStatus: (s) {
            if (s == 'done' || s == 'notListening') setState(() => _listening = false);
          },
          onError: (_) => setState(() => _listening = false),
        );
    if (!_speechReady) {
      _toast(tr('Is device par awaaz se likhna dastyab nahi (mic ya ijazat nahi).', 'Voice typing is not available on this device (no microphone or no permission).'));
      return;
    }
    setState(() {
      _listening = true;
      _speakReplies = true; // spoke to it: answer out loud too
    });
    await _speech.listen(
      listenOptions: SpeechListenOptions(partialResults: true, pauseFor: const Duration(seconds: 3)),
      onResult: (r) {
        _input.text = r.recognizedWords;
        if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
          setState(() => _listening = false);
          _send(r.recognizedWords);
        }
      },
    );
  }

  void _speakNew(List<AgentItem> items) {
    if (!_speakReplies) {
      _spokenUpTo = items.length;
      return;
    }
    for (var i = _spokenUpTo; i < items.length; i++) {
      final it = items[i];
      if (it.role == 'assistant' || it.role == 'approval') {
        _tts.speak(it.role == 'approval' ? tr('${it.text}. Ijazat dein?', '${it.text}. Do you allow it?') : it.text);
      }
    }
    _spokenUpTo = items.length;
  }

  void _toast(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));

  Future<void> _setMode(String mode) async {
    if (mode == 'smart') {
      final services = Services.of(context);
      final name = await services.api.agentName();
      if (!mounted) return;
      if (name == null) {
        _toast(tr('Smart mode abhi server par dastyab nahi.', 'Smart mode is not available on the server right now.'));
        return;
      }
      AppPrefs.agentAI.value = name;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.auto_awesome_rounded, color: Brand.crimson),
          title: Text(tr('Smart mode on karein?', 'Turn on Smart mode?')),
          content: Text(
            tr('Smart mode mein agent $name istemal karta hai. Jab aap kuch poochte hain, '
            'to jo chats agent ko parhni hon woh us waqt $name ko bheji jati hain.\n\n'
            'Private mode mein sab kuch sirf aap ke phone par rehta hai, lekin agent sirf seedhe commands samajhta hai.\n\n'
            'Message, call, group ya status se pehle agent hamesha aap se poochega.', 'In Smart mode the agent uses $name. When you ask something, the chats the agent needs to read are sent to $name for that request.\n\nIn Private mode everything stays on your phone, but the agent only understands simple commands.\n\nThe agent always asks you before a message, call, group or status.'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Private rehne dein', 'Stay private'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Smart on karein', 'Turn on'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    await AppPrefs.setAgentMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final agent = _agent;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Row(children: [
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: AppPrefs.agentMode,
              builder: (_, mode, _) => SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'private', icon: Icon(Icons.lock_rounded, size: 18), label: Text('Private')),
                  ButtonSegment(value: 'smart', icon: Icon(Icons.auto_awesome_rounded, size: 18), label: Text('Smart')),
                ],
                selected: {mode},
                onSelectionChanged: (v) => _setMode(v.first),
              ),
            ),
          ),
          IconButton(
            tooltip: _speakReplies ? tr('Awaaz band', 'Voice off') : tr('Jawab bol kar sunao', 'Read answers aloud'),
            icon: Icon(_speakReplies ? Icons.volume_up_rounded : Icons.volume_off_rounded),
            onPressed: () {
              setState(() => _speakReplies = !_speakReplies);
              if (!_speakReplies) _tts.stop();
            },
          ),
          IconButton(
            tooltip: tr('Tasks aur yaad-dihaniyan', 'Tasks and reminders'),
            icon: const Icon(Icons.alarm_rounded),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TasksScreen())),
          ),
          IconButton(tooltip: tr('Nayi baat', 'New conversation'), icon: const Icon(Icons.refresh_rounded), onPressed: agent.clear),
        ]),
      ),
      ValueListenableBuilder<String>(
        valueListenable: AppPrefs.agentMode,
        builder: (_, mode, _) => mode == 'smart' ? const ModelBar() : const SizedBox.shrink(),
      ),
      Expanded(
        child: ValueListenableBuilder<List<AgentItem>>(
          valueListenable: agent.items,
          builder: (context, items, _) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _speakNew(items);
              if (_scroll.hasClients) {
                _scroll.animateTo(_scroll.position.maxScrollExtent,
                    duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
              }
            });
            if (items.isEmpty) return _Intro(onPick: _send);
            return ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              itemCount: items.length,
              itemBuilder: (context, i) => _ItemView(item: items[i], onDecide: agent.decide),
            );
          },
        ),
      ),
      ValueListenableBuilder<bool>(
        valueListenable: agent.busy,
        builder: (_, busy, _) => busy ? const LinearProgressIndicator(minHeight: 2) : const SizedBox(height: 2),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
          child: Row(children: [
            Expanded(
              child: CallbackShortcuts(
                bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: _listening ? tr('Sun raha hoon…', 'Listening…') : tr('Agent se kahein…', 'Ask the agent…'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            FloatingActionButton.small(
              heroTag: null,
              tooltip: tr('Bol kar kahein', 'Speak'),
              backgroundColor: _listening ? Brand.crimson : null,
              onPressed: _toggleMic,
              child: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded, color: _listening ? Colors.white : null),
            ),
            FloatingActionButton.small(heroTag: null, tooltip: tr('Bhejein', 'Send'), onPressed: _send, child: const Icon(Icons.send_rounded)),
          ]),
        ),
      ),
    ]);
  }
}

class _Intro extends StatelessWidget {
  final void Function(String) onPick;
  const _Intro({required this.onPick});

  @override
  Widget build(BuildContext context) {
    final examples = [
      tr('Naye messages', 'New messages'),
      tr('Ali ko message bhejo ke main 5 baje aaunga', 'Message Ali that I will come at 5'),
      tr('Ali ko call karo', 'Call Ali'),
      tr('Status lagao: aaj chhutti hai', 'Post status: day off today'),
    ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      const SizedBox(height: 8),
      const Center(child: NaaksuStickerView(id: 'salam', size: 170)),
      const SizedBox(height: 10),
      const Text('Naaksu Agent', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Text(textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor, height: 1.4),
        tr('Likh kar ya bol kar kahein. Message, call, group aur status se pehle main hamesha aap se poochunga.', 'Type or speak. I always ask you before a message, call, group or status.'),
      ),
      const SizedBox(height: 18),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        for (final e in examples) ActionChip(label: Text(e), onPressed: () => onPick(e)),
      ]),
    ]);
  }
}

class _ItemView extends StatelessWidget {
  final AgentItem item;
  final void Function(AgentItem, bool) onDecide;
  const _ItemView({required this.item, required this.onDecide});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    switch (item.role) {
      case 'user':
        return Align(
          alignment: Alignment.centerRight,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
            decoration: BoxDecoration(color: c.outgoing, borderRadius: BorderRadius.circular(18)),
            child: Text(item.text, style: TextStyle(color: c.outgoingText, fontSize: 15.5)),
          ),
        );
      case 'tool':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
          child: Row(children: [
            Icon(Icons.manage_search_rounded, size: 16, color: c.meta),
            const SizedBox(width: 6),
            Text(item.text, style: TextStyle(color: c.meta, fontSize: 13, fontStyle: FontStyle.italic)),
          ]),
        );
      case 'approval':
        final a = item.action!;
        final pending = item.approved == null;
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: pending ? Brand.crimson : Colors.transparent, width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(switch (a.kind) {
                  'send_message' => Icons.send_rounded,
                  'start_call' => Icons.call_rounded,
                  'create_group' => Icons.group_add_rounded,
                  'schedule_task' => Icons.alarm_rounded,
                  _ => Icons.blur_circular_rounded,
                }, color: Brand.crimson),
                const SizedBox(width: 8),
                Expanded(child: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              ]),
              if (a.detail.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: c.incoming, borderRadius: BorderRadius.circular(10)),
                  child: Text(a.detail),
                ),
              ],
              const SizedBox(height: 10),
              if (pending)
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(onPressed: () => onDecide(item, false), child: Text(tr('Nahi', 'No'))),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => onDecide(item, true),
                    icon: const Icon(Icons.check_rounded),
                    label: Text(tr('Haan, karo', 'Yes, do it')),
                  ),
                ])
              else
                Text(item.approved! ? tr('✅ Ijazat di', '✅ Allowed') : tr('✖ Mana kar diya', '✖ Declined'), style: TextStyle(color: c.meta)),
            ]),
          ),
        );
      case 'error':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            const Icon(Icons.error_outline_rounded, color: Brand.crimson, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text(item.text, style: const TextStyle(color: Brand.crimson))),
          ]),
        );
      default:
        return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          const Padding(padding: EdgeInsets.only(right: 8, bottom: 4), child: MascotFace(size: 32)),
          Flexible(
            child: Container(
              margin: const EdgeInsets.only(top: 4, bottom: 4, right: 24),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              constraints: const BoxConstraints(maxWidth: 620),
              decoration: BoxDecoration(color: c.incoming, borderRadius: BorderRadius.circular(18)),
              child: SelectableText(item.text, style: TextStyle(color: c.incomingText, fontSize: 15.5, height: 1.35)),
            ),
          ),
        ]);
    }
  }
}
