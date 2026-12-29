import 'dart:convert';

import 'package:drift/drift.dart';

import '../calls/call_manager.dart';
import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/db_social.dart';
import '../data/sync.dart';
import '../l10n.dart';

/// An action the agent wants to take; the user must approve it.
class AgentAction {
  final String kind; // send_message | start_call | create_group | post_status
  final String title; // "Ali ko message"
  final String detail; // the message text, member names...
  const AgentAction(this.kind, this.title, this.detail);
}

typedef Approve = Future<bool> Function(AgentAction action);

/// The agent's tools, run on the phone against the local (decrypted) data.
/// Reading tools run freely; every action waits for the user's approval.
class AgentTools {
  final AppDb db;
  final SyncEngine sync;
  final CallManager calls;
  final String myId;
  AgentTools(this.db, this.sync, this.calls, this.myId);

  static const actions = {'send_message', 'start_call', 'create_group', 'post_status', 'schedule_task'};

  /// Set by [AgentTasks], which keeps the list and wakes up on time.
  Future<void> Function(String what, DateTime at, String repeat, bool reminder)? onSchedule;
  Future<void> Function(String id)? onCancel;

  /// Runs one tool. Returns (result text, isError).
  Future<(String, bool)> run(String name, Map<String, dynamic> input, Approve approve) async {
    try {
      final result = switch (name) {
        'list_chats' => await _listChats(_int(input['limit'], 15, 50)),
        'find_contact' => await _find(_str(input, 'query')),
        'read_messages' => await _read(_str(input, 'chat_id'), _int(input['limit'], 30, 100)),
        'search_messages' => await _search(_str(input, 'query')),
        'list_statuses' => await _statuses(),
        'send_message' => await _send(_str(input, 'chat_id'), _str(input, 'text'), approve),
        'start_call' => await _call(_str(input, 'chat_id'), input['video'] == true, approve),
        'create_group' => await _group(_str(input, 'name'), (input['member_ids'] as List? ?? []).cast<String>(), approve),
        'post_status' => await _status(_str(input, 'text'), approve),
        'schedule_task' => await _schedule(input, approve),
        'list_tasks' => await _tasks(),
        'cancel_task' => await _cancel(_str(input, 'task_id')),
        _ => throw ArgumentError('unknown tool $name'),
      };
      return (jsonEncode(result), false);
    } catch (e) {
      return (jsonEncode({'error': e.toString()}), true);
    }
  }

  static String _str(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is! String || v.trim().isEmpty) throw ArgumentError('$k is required');
    return v.trim();
  }

  static int _int(Object? v, int def, int max) => v is int ? v.clamp(1, max) : def;

  Future<String> nameOf(String id) async {
    if (id == myId) return 'Me';
    if (SocialDb.isGroupId(id)) return (await db.group(id))?.name ?? 'Group';
    final c = await db.contact(id);
    return (c?.name.isNotEmpty ?? false) ? c!.name : (c?.phone ?? 'Unknown');
  }

  static String _text(Message m) => switch (m.kind) {
        'text' => m.body,
        'voice' => '[voice note]',
        'image' => '[photo]',
        'deleted' => '[deleted]',
        'system' => m.body,
        _ => '[${AppDb.previewOf(m)}]', // never the raw body: it holds a file's key
      };

  static String _when(int ts) => DateTime.fromMillisecondsSinceEpoch(ts).toIso8601String().substring(0, 16).replaceFirst('T', ' ');

  Future<Object> _listChats(int limit) async {
    final rows = (await db.watchChats().first).take(limit);
    return [
      for (final r in rows)
        {
          'chat_id': r.chat.peerId,
          'name': r.title,
          'group': r.chat.isGroup,
          'unread': r.chat.unread,
          'last_message': r.chat.guarded ? _guardedNote : r.chat.lastText,
          'last_from_me': r.chat.lastFromMe,
          'time': _when(r.chat.lastTs),
        },
    ];
  }

  Future<Object> _find(String query) async {
    final q = query.toLowerCase();
    final people = [
      for (final c in await db.allContacts())
        if (c.name.toLowerCase().contains(q) || c.phone.toLowerCase().contains(q))
          {'chat_id': c.id, 'name': c.name, 'phone_or_email': c.phone, 'group': false},
    ];
    final groups = [
      for (final g in await db.select(db.groups).get())
        if (g.name.toLowerCase().contains(q)) {'chat_id': g.id, 'name': g.name, 'group': true},
    ];
    final all = [...people, ...groups];
    return all.isEmpty ? {'result': 'No contact or group matches "$query".'} : all;
  }

  static const _guardedNote = '[hidden: advanced chat privacy is on in this chat]';

  Future<Object> _read(String chatId, int limit) async {
    if (await db.isGuarded(chatId)) return {'chat': await nameOf(chatId), 'messages': _guardedNote};
    final msgs = (await db.watchMessages(chatId, limit).first).reversed;
    return {
      'chat': await nameOf(chatId),
      'messages': [
        for (final m in msgs)
          if (m.kind != 'system')
            {
              'from': m.fromMe ? 'Me' : await nameOf(m.senderId ?? m.chatId),
              'text': _text(m),
              'time': _when(m.ts),
            },
      ],
    };
  }

  Future<Object> _search(String query) async {
    final rows = await (db.select(db.messages)
          ..where((m) => m.body.like('%$query%') & m.kind.equals('text'))
          ..orderBy([(m) => OrderingTerm.desc(m.ts)])
          ..limit(30))
        .get();
    final hidden = {for (final c in await (db.select(db.chats)..where((c) => c.guarded.equals(true))).get()) c.peerId};
    return [
      for (final m in rows)
        if (!hidden.contains(m.chatId))
        {
          'chat_id': m.chatId,
          'chat': await nameOf(m.chatId),
          'from': m.fromMe ? 'Me' : await nameOf(m.senderId ?? m.chatId),
          'text': m.body,
          'time': _when(m.ts),
        },
    ];
  }

  Future<Object> _statuses() async => [
        for (final s in await db.watchStatuses().first)
          {'from': await nameOf(s.userId), 'kind': s.kind, 'text': s.kind == 'text' ? s.body : '[photo]', 'time': _when(s.ts)},
      ];

  Future<void> _mustExist(String chatId) async {
    if (SocialDb.isGroupId(chatId) ? await db.group(chatId) == null : await db.contact(chatId) == null) {
      throw ArgumentError('Unknown chat_id. Use find_contact first.');
    }
  }

  Future<Object> _schedule(Map<String, dynamic> input, Approve approve) async {
    final what = _str(input, 'what');
    final at = DateTime.tryParse(_str(input, 'at').replaceFirst(' ', 'T'));
    if (at == null) throw ArgumentError('at must look like "2026-12-24 17:00" (the phone\'s own time)');
    if (at.isBefore(DateTime.now())) throw ArgumentError('That time has passed. The phone\'s time is ${_when(DateTime.now().millisecondsSinceEpoch)}.');
    final repeat = const {'daily', 'weekly'}.contains(input['repeat']) ? input['repeat'] as String : 'none';
    final reminder = input['kind'] != 'task';
    final when = '${_when(at.millisecondsSinceEpoch)}${switch (repeat) { 'daily' => tr(' · rozana', ' · every day'), 'weekly' => tr(' · har hafte', ' · every week'), _ => '' }}';
    final title = reminder ? tr('Yaad dilana', 'Set a reminder') : tr('Waqt par kaam karna', 'Schedule a task');
    if (!await approve(AgentAction('schedule_task', title, '$what\n$when'))) return _declined;
    if (onSchedule == null) throw StateError('Tasks are not available here.');
    await onSchedule!(what, at, repeat, reminder);
    return {'result': 'Saved for $when.'};
  }

  Future<Object> _tasks() async => [
        for (final t in await db.jobs()) {'task_id': t.id, 'what': t.what, 'at': _when(t.at), 'repeat': t.repeat, 'kind': t.reminder ? 'reminder' : 'task'},
      ];

  Future<Object> _cancel(String id) async {
    if (!(await db.jobs()).any((t) => t.id == id)) throw ArgumentError('Unknown task_id. Use list_tasks first.');
    await onCancel?.call(id);
    return {'result': 'Removed.'};
  }

  static const _declined = {'result': 'The user declined. Do not retry this action.'};

  Future<Object> _send(String chatId, String text, Approve approve) async {
    await _mustExist(chatId);
    final name = await nameOf(chatId);
    if (!await approve(AgentAction('send_message', tr('$name ko message', 'Message to $name'), text))) return _declined;
    await sync.sendText(chatId, text);
    return {'result': 'Sent to $name.'};
  }

  Future<Object> _call(String chatId, bool video, Approve approve) async {
    if (SocialDb.isGroupId(chatId)) throw ArgumentError('Group calls are not supported yet; call one person.');
    await _mustExist(chatId);
    final name = await nameOf(chatId);
    if (!await approve(AgentAction('start_call', video ? tr('$name ko video call', 'Video call to $name') : tr('$name ko voice call', 'Voice call to $name'), ''))) return _declined;
    await calls.start(chatId, video: video);
    return {'result': 'Calling $name.'};
  }

  Future<Object> _group(String name, List<String> members, Approve approve) async {
    if (members.isEmpty) throw ArgumentError('member_ids is empty');
    for (final m in members) {
      if (await db.contact(m) == null) throw ArgumentError('Unknown member id $m. Use find_contact first.');
    }
    final names = [for (final m in members) await nameOf(m)];
    if (!await approve(AgentAction('create_group', tr('Naya group "$name"', 'New group "$name"'), names.join(', ')))) return _declined;
    final id = await sync.createGroup(name, members);
    return {'result': 'Group created.', 'chat_id': id};
  }

  Future<Object> _status(String text, Approve approve) async {
    if (!await approve(AgentAction('post_status', tr('Status lagana', 'Post a status'), text))) return _declined;
    await sync.postStatus(text: text);
    return {'result': 'Status posted for 24 hours.'};
  }
}
