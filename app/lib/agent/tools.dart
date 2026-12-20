import 'dart:convert';

import 'package:drift/drift.dart';

import '../calls/call_manager.dart';
import '../data/db.dart';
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

  static const actions = {'send_message', 'start_call', 'create_group', 'post_status'};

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
        _ => m.body,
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
          'last_message': r.chat.lastText,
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

  Future<Object> _read(String chatId, int limit) async {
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
    return [
      for (final m in rows)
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
