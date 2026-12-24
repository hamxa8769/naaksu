import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/api.dart';
import 'tools.dart';
import '../l10n.dart';

/// One line in the agent screen.
class AgentItem {
  final String role; // user | assistant | tool | approval | error
  final String text;
  final AgentAction? action;
  final Completer<bool>? decision; // for approvals still waiting
  bool? approved;
  AgentItem(this.role, this.text, {this.action, this.decision, this.approved});
}

/// The Naaksu assistant.
///
/// * Private mode (default): runs entirely on the phone with a small command
///   parser (Roman Urdu / English). Nothing leaves the device; works offline.
/// * Smart mode (the user opts in): the server's AI plans and uses the same tools. The
///   chats the agent reads are sent to that AI for that request, and only then.
///
/// Either way every action (send, call, group, status) needs the user's tap.
class AgentController {
  final Api api;
  final AgentTools tools;
  AgentController(this.api, this.tools);

  /// The model chosen for smart mode, and what the account has left.
  final model = ValueNotifier('free');
  final account = ValueNotifier<AiAccount?>(null);

  Future<void> refreshAccount() async {
    try {
      final a = await api.aiAccount();
      account.value = a;
      if (!a.models.any((m) => m.id == model.value)) model.value = 'free';
    } catch (e) {
      debugPrint('ai account: $e');
    }
  }

  /// Another model starts a fresh conversation: each provider signs its own
  /// turns, and would refuse the other's.
  void setModel(String id) {
    if (model.value == id) return;
    model.value = id;
    _history.clear();
  }

  final items = ValueNotifier<List<AgentItem>>([]);
  final busy = ValueNotifier(false);

  /// Raw Messages API conversation for smart mode. Assistant turns are kept
  /// exactly as returned (thinking blocks included) and only ever appended.
  final _history = <Map<String, dynamic>>[];
  static const _maxSteps = 12;

  void _add(AgentItem i) => items.value = [...items.value, i];
  void _refresh() => items.value = [...items.value];

  void clear() {
    items.value = [];
    _history.clear();
  }

  Future<bool> _approve(AgentAction a) {
    final c = Completer<bool>();
    _add(AgentItem('approval', a.title, action: a, decision: c));
    return c.future;
  }

  /// Called from the approval card.
  void decide(AgentItem item, bool yes) {
    if (item.decision == null || item.decision!.isCompleted) return;
    item.approved = yes;
    item.decision!.complete(yes);
    _refresh();
  }

  Future<void> send(String text, {required bool smart}) async {
    text = text.trim();
    if (text.isEmpty || busy.value) return;
    _add(AgentItem('user', text));
    busy.value = true;
    try {
      if (smart) {
        await _smart(text);
      } else {
        await _private(text);
      }
    } on ApiException catch (e) {
      _add(AgentItem('error', e.message));
    } catch (e) {
      _add(AgentItem('error', tr('Kuch ghalat ho gaya: $e', 'Something went wrong: $e')));
    } finally {
      busy.value = false;
    }
  }

  // ---------------- smart mode (online AI via the server) ----------------

  Future<void> _smart(String text) async {
    try {
      await _smartSteps(text);
    } on ApiException {
      // Not answered: asking again must not send it twice.
      if (_history.isNotEmpty && _history.last['role'] == 'user') _history.removeLast();
      rethrow;
    } finally {
      unawaited(refreshAccount());
    }
  }

  Future<void> _smartSteps(String text) async {
    _history.add({
      'role': 'user',
      'content': [
        {'type': 'text', 'text': text},
        {'type': 'text', 'text': '(Phone time: ${_phoneTime()})'}, // so "at 5" can be worked out
      ],
    });
    for (var step = 0; step < _maxSteps; step++) {
      final resp = await api.agentStep(_history, model: model.value);
      final content = (resp['content'] as List).cast<Map<String, dynamic>>();
      _history.add({'role': 'assistant', 'content': content});
      for (final b in content) {
        if (b['type'] == 'text' && (b['text'] as String).trim().isNotEmpty) _add(AgentItem('assistant', b['text'] as String));
      }
      final stop = resp['stop_reason'];
      if (stop == 'refusal') {
        _add(AgentItem('error', tr('Ye kaam agent nahi kar sakta.', 'The agent cannot do this.')));
        return;
      }
      if (stop == 'max_tokens') {
        _add(AgentItem('error', tr('Jawab lamba ho gaya aur beech mein ruk gaya.', 'The answer was too long and stopped halfway.')));
        return;
      }
      if (stop != 'tool_use') return;

      // Run every tool call of this turn, then send all results back together.
      final results = <Map<String, dynamic>>[];
      for (final b in content.where((b) => b['type'] == 'tool_use')) {
        final name = b['name'] as String;
        final input = (b['input'] as Map?)?.cast<String, dynamic>() ?? {};
        if (!AgentTools.actions.contains(name)) _add(AgentItem('tool', _toolLabel(name, input)));
        final (out, isError) = await tools.run(name, input, _approve);
        results.add({'type': 'tool_result', 'tool_use_id': b['id'], 'content': out, if (isError) 'is_error': true});
      }
      _history.add({'role': 'user', 'content': results});
    }
    _add(AgentItem('error', tr('Bohat qadam ho gaye, yahin rok diya. Dobara thora wazeh likhein.', 'That took too many steps, so it stopped here. Please ask again a little more clearly.')));
  }

  static String _phoneTime() {
    final n = DateTime.now();
    return '${const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][n.weekday - 1]} ${n.toIso8601String().substring(0, 16).replaceFirst('T', ' ')}';
  }

  /// A line from outside a question: a reminder that came due.
  void note(String text) => _add(AgentItem('assistant', text));

  static String _toolLabel(String name, Map<String, dynamic> input) => switch (name) {
        'list_chats' => tr('Chats dekh raha hoon…', 'Looking at your chats…'),
        'find_contact' => tr('"${input['query']}" dhoond raha hoon…', 'Looking for "${input['query']}"…'),
        'read_messages' => tr('Messages parh raha hoon…', 'Reading messages…'),
        'search_messages' => tr('"${input['query']}" talaash kar raha hoon…', 'Searching for "${input['query']}"…'),
        'list_tasks' => tr('Tasks dekh raha hoon…', 'Looking at your tasks…'),
        'cancel_task' => tr('Task hata raha hoon…', 'Removing the task…'),
        'list_statuses' => tr('Status dekh raha hoon…', 'Looking at status updates…'),
        _ => '$name…',
      };

  // ---------------- private mode (on the phone) ----------------

  Future<void> _private(String text) async {
    final cmd = LocalCommand.parse(text);
    if (cmd == null) {
      _add(AgentItem(
        'assistant',
        tr('Private mode mein main ye kar sakta hoon:\n'
            '• "Ali ko message bhejo ke main 5 baje aaunga"\n'
            '• "Ali ko call karo" / "Ali ko video call karo"\n'
            '• "Ali ke messages sunao"\n'
            '• "Naye messages" (unread)\n'
            '• "Status lagao: aaj chhutti hai"\n'
            'Mushkil kaam (summary, jawab likhna) ke liye upar Smart mode on karein.', 'In Private mode I can do this:\n• "Message Ali that I will come at 5"\n• "Call Ali" / "Video call Ali"\n• "Read messages from Ali"\n• "New messages" (unread)\n• "Post status: day off today"\nFor harder things (summaries, writing replies) turn on Smart mode above.'),
      ));
      return;
    }
    String? target;
    if (cmd.who != null) {
      final found = jsonDecode((await tools.run('find_contact', {'query': cmd.who}, _approve)).$1);
      if (found is! List || found.isEmpty) {
        _add(AgentItem('assistant', tr('"${cmd.who}" naam ka koi contact nahi mila.', 'I found no contact called "${cmd.who}".')));
        return;
      }
      target = (found.first as Map)['chat_id'] as String;
    }
    switch (cmd.kind) {
      case 'send':
        await _say(await tools.run('send_message', {'chat_id': target, 'text': cmd.text}, _approve), tr('Bhej diya ✅', 'Sent ✅'));
      case 'call':
        await _say(await tools.run('start_call', {'chat_id': target, 'video': cmd.video}, _approve), tr('Call laga raha hoon 📞', 'Calling 📞'));
      case 'status':
        await _say(await tools.run('post_status', {'text': cmd.text}, _approve), tr('Status lag gaya ✅', 'Status posted ✅'));
      case 'read':
        final r = jsonDecode((await tools.run('read_messages', {'chat_id': target, 'limit': 8}, _approve)).$1) as Map;
        final lines = [for (final m in (r['messages'] as List)) '${m['from']}: ${m['text']}'];
        _add(AgentItem('assistant', lines.isEmpty ? tr('Is chat mein abhi koi message nahi.', 'There are no messages in this chat yet.') : '${tr('${r['chat']} ke aakhri messages', 'Last messages from ${r['chat']}')}:\n${lines.join('\n')}'));
      case 'unread':
        final r = jsonDecode((await tools.run('list_chats', {'limit': 50}, _approve)).$1) as List;
        final unread = [for (final c in r) if ((c['unread'] as int) > 0) '${c['name']}: ${c['unread']} ${tr('naye', 'new')} (${L10n.known('${c['last_message']}')})'];
        _add(AgentItem('assistant', unread.isEmpty ? tr('Koi naya message nahi 🎉', 'No new messages 🎉') : unread.join('\n')));
    }
  }

  Future<void> _say((String, bool) r, String ok) async {
    final j = jsonDecode(r.$1) as Map;
    if (r.$2) {
      _add(AgentItem('error', '${j['error']}'));
    } else if ((j['result'] as String?)?.startsWith('The user declined') ?? false) {
      _add(AgentItem('assistant', tr('Theek hai, nahi kiya.', 'Okay, I did not do it.')));
    } else {
      _add(AgentItem('assistant', ok));
    }
  }
}

/// A command understood without any AI model (private mode).
class LocalCommand {
  final String kind; // send | call | read | unread | status
  final String? who;
  final String text;
  final bool video;
  const LocalCommand(this.kind, {this.who, this.text = '', this.video = false});

  static final _send = [
    // "Ali ko message bhejo ke/ki ..."  "Ali ko bolo ke ..."  "Ali ko likho: ..."
    RegExp(r'^(.+?)\s+ko\s+(?:ye\s+)?(?:message|msg|paigham)?\s*(?:bhejo|bhej do|bhejain|bhejein|bolo|batao|likho|keh do|kaho)\s*(?:ke|ki|kay|:|-)?\s+(.+)$', caseSensitive: false),
    // "send Ali that ..."  "message Ali: ..."  "tell Ali ..."
    RegExp(r'^(?:send|message|text|tell)\s+(?:a message to\s+)?(\S+(?:\s+\S+)?)\s*(?:that|:|-)\s*(.+)$', caseSensitive: false),
  ];
  static final _call = [
    RegExp(r'^(.+?)\s+ko\s+(video\s+)?call\s*(?:karo|kro|lagao|milao|kar do)?$', caseSensitive: false),
    RegExp(r'^(video\s+)?call\s+(.+)$', caseSensitive: false),
  ];
  static final _read = [
    RegExp(r'^(.+?)\s+(?:ke|ka|ki)\s+(?:messages?|msgs?|chat)\s*(?:sunao|parho|dikhao|batao|kya hain)?$', caseSensitive: false),
    RegExp(r'^read\s+(?:messages\s+from\s+)?(.+)$', caseSensitive: false),
  ];
  static final _status = RegExp(r'^(?:status\s+(?:lagao|daalo|dalo|lagado|post karo)|post status)\s*[:\-]?\s*(.+)$', caseSensitive: false);
  static final _unread = RegExp(r'^(?:naye|nae|unread|new)\s*(?:messages?|msgs?)?(?:\s+(?:hain|dikhao|batao))?\??$', caseSensitive: false);

  static LocalCommand? parse(String input) {
    final s = input.trim().replaceAll(RegExp(r'[.!]+$'), '');
    if (_unread.hasMatch(s)) return const LocalCommand('unread');
    final st = _status.firstMatch(s);
    if (st != null) return LocalCommand('status', text: st.group(1)!.trim());
    for (final r in _send) {
      final m = r.firstMatch(s);
      if (m != null) return LocalCommand('send', who: m.group(1)!.trim(), text: m.group(2)!.trim());
    }
    final c0 = _call[0].firstMatch(s);
    if (c0 != null) return LocalCommand('call', who: c0.group(1)!.trim(), video: c0.group(2) != null);
    final c1 = _call[1].firstMatch(s);
    if (c1 != null) return LocalCommand('call', who: c1.group(2)!.trim(), video: c1.group(1) != null);
    for (final r in _read) {
      final m = r.firstMatch(s);
      if (m != null) return LocalCommand('read', who: m.group(1)!.trim());
    }
    return null;
  }
}
