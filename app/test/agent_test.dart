import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/agent/agent.dart';
import 'package:naaksu/agent/tools.dart';
import 'package:naaksu/calls/call_manager.dart';
import 'package:naaksu/calls/ringer.dart';
import 'package:naaksu/data/api.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/e2e.dart';
import 'package:naaksu/data/sync.dart';

/// Plays back scripted Claude replies and records what the app sent.
class ScriptedApi extends Api {
  final List<Map<String, dynamic>> replies;
  final sent = <List<Map<String, dynamic>>>[];
  ScriptedApi(this.replies);

  @override
  Future<Map<String, dynamic>> agentStep(List<Map<String, dynamic>> messages, {String model = 'free'}) async {
    sent.add(jsonDecode(jsonEncode(messages)).cast<Map<String, dynamic>>());
    return replies.removeAt(0);
  }
}

Map<String, dynamic> reply(List<Map<String, dynamic>> content, String stop) =>
    {'role': 'assistant', 'content': content, 'stop_reason': stop};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('private mode commands', () {
    test('Roman Urdu and English', () {
      final send = LocalCommand.parse('Ali ko message bhejo ke main 5 baje aaunga')!;
      expect((send.kind, send.who, send.text), ('send', 'Ali', 'main 5 baje aaunga'));
      final send2 = LocalCommand.parse('Sara ko bolo ki khana tayyar hai.')!;
      expect((send2.kind, send2.who, send2.text), ('send', 'Sara', 'khana tayyar hai'));
      final send3 = LocalCommand.parse('send Ali: running late')!;
      expect((send3.who, send3.text), ('Ali', 'running late'));
      final call = LocalCommand.parse('Ali ko video call karo')!;
      expect((call.kind, call.who, call.video), ('call', 'Ali', true));
      final call2 = LocalCommand.parse('call Ammi')!;
      expect((call2.kind, call2.who, call2.video), ('call', 'Ammi', false));
      expect(LocalCommand.parse('Ali ke messages sunao')!.kind, 'read');
      expect(LocalCommand.parse('naye messages')!.kind, 'unread');
      // The examples the app shows in English.
      final en = LocalCommand.parse('Message Ali that I will come at 5')!;
      expect((en.kind, en.who, en.text), ('send', 'Ali', 'I will come at 5'));
      expect(LocalCommand.parse('Call Ali')!.who, 'Ali');
      expect(LocalCommand.parse('Video call Ali')!.video, isTrue);
      expect(LocalCommand.parse('Read messages from Ali')!.who, 'Ali');
      expect(LocalCommand.parse('New messages')!.kind, 'unread');
      expect(LocalCommand.parse('Post status: day off today')!.text, 'day off today');
      final st = LocalCommand.parse('Status lagao: aaj chhutti hai')!;
      expect((st.kind, st.text), ('status', 'aaj chhutti hai'));
      expect(LocalCommand.parse('aaj mausam kaisa hai'), isNull);
    });
  });

  group('smart mode loop', () {
    late AppDb db;
    late SyncEngine sync;
    late CallManager calls;
    setUp(() async {
      db = AppDb.forTesting(NativeDatabase.memory());
      final api = Api();
      sync = SyncEngine(db: db, api: api, e2e: E2E(db, api), myId: 'me', token: 't');
      calls = CallManager(sync, db, ringer: const Ringer());
      await db.upsertContact('ali1', '+923001111111', 'Ali Khan');
      await db.ensureChat('ali1');
    });
    tearDown(() async {
      await calls.dispose();
      await db.close();
    });

    Future<AgentController> run(ScriptedApi api, String text, {required bool approve}) async {
      final agent = AgentController(api, AgentTools(db, sync, calls, 'me'));
      agent.items.addListener(() {
        for (final i in agent.items.value) {
          if (i.role == 'approval' && i.approved == null) agent.decide(i, approve);
        }
      });
      await agent.send(text, smart: true);
      return agent;
    }

    test('find, ask, send; history round-trips exactly', () async {
      final thinking = {'type': 'thinking', 'thinking': '', 'signature': 'opaque-sig'};
      final api = ScriptedApi([
        reply([
          thinking,
          {'type': 'tool_use', 'id': 't1', 'name': 'find_contact', 'input': {'query': 'ali'}},
        ], 'tool_use'),
        reply([
          {'type': 'tool_use', 'id': 't2', 'name': 'send_message', 'input': {'chat_id': 'ali1', 'text': 'Main 5 baje aaunga'}},
        ], 'tool_use'),
        reply([
          {'type': 'text', 'text': 'Ali ko bhej diya.'},
        ], 'end_turn'),
      ]);
      final agent = await run(api, 'Ali ko batao main 5 baje aaunga', approve: true);

      expect(api.sent, hasLength(3));
      // Step 2 carries the first assistant turn unchanged, then one tool_result.
      final second = api.sent[1];
      expect(second[1]['content'][0], thinking);
      expect(second[2]['role'], 'user');
      final found = jsonDecode(second[2]['content'][0]['content'] as String) as List;
      expect(found.single['chat_id'], 'ali1');

      final out = await db.outbox();
      expect(out.single.body, 'Main 5 baje aaunga');
      expect(out.single.chatId, 'ali1');
      expect(agent.items.value.last.text, 'Ali ko bhej diya.');
      expect(agent.items.value.any((i) => i.role == 'approval' && i.approved == true), isTrue);
    });

    test('declined action sends nothing and tells Claude', () async {
      final api = ScriptedApi([
        reply([
          {'type': 'tool_use', 'id': 't1', 'name': 'send_message', 'input': {'chat_id': 'ali1', 'text': 'hi'}},
        ], 'tool_use'),
        reply([
          {'type': 'text', 'text': 'Theek hai.'},
        ], 'end_turn'),
      ]);
      await run(api, 'Ali ko hi bhejo', approve: false);
      expect(await db.outbox(), isEmpty);
      final result = api.sent[1][2]['content'][0]['content'] as String;
      expect(result, contains('declined'));
    });

    test('unknown chat id is an error result, not a crash', () async {
      final api = ScriptedApi([
        reply([
          {'type': 'tool_use', 'id': 't1', 'name': 'send_message', 'input': {'chat_id': 'nobody', 'text': 'hi'}},
        ], 'tool_use'),
        reply([
          {'type': 'text', 'text': 'Contact nahi mila.'},
        ], 'end_turn'),
      ]);
      await run(api, 'x', approve: true);
      final block = api.sent[1][2]['content'][0];
      expect(block['is_error'], isTrue);
      expect(await db.outbox(), isEmpty);
    });

    test('refusal stops the loop politely', () async {
      final api = ScriptedApi([reply([], 'refusal')]);
      final agent = await run(api, 'x', approve: true);
      expect(agent.items.value.last.role, 'error');
    });
  });
}
