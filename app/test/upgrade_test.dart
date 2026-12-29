import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/db_chats.dart';

void main() {
  test('chats from the version before (database 9) survive the update', () async {
    final dir = await Directory.systemTemp.createTemp('naaksu-upgrade');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/old.db');
    final a = AppDb.forTesting(NativeDatabase(file));
    await a.ensureChat('ali');
    await a.setTimer('ali', 3600);
    await a.close();
    // Take it back to what version 9 looked like.
    final b = AppDb.forTesting(NativeDatabase(file, setup: (raw) {
      raw.execute('ALTER TABLE chats DROP COLUMN keep_mine');
      raw.execute('ALTER TABLE chats DROP COLUMN keep_theirs');
      raw.execute('ALTER TABLE chats DROP COLUMN guarded');
      raw.execute('DROP TABLE member_tags');
      raw.execute('DROP TABLE agent_jobs');
      raw.execute('PRAGMA user_version = 9');
    }));
    addTearDown(b.close);
    final c = (await b.chat('ali'))!;
    expect((c.timer, c.keepMine, c.keepTheirs, c.guarded), (3600, false, false, false));
    await b.setTag('g_1', 'ali', 'Coach');
    expect(await b.tagOf('g_1', 'ali'), 'Coach');
    await b.saveJob(const AgentJob(id: '1', what: 'chai', at: 5, repeat: 'none', reminder: true));
    expect((await b.jobs()).single.what, 'chai');
  });
}
