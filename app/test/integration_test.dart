// End-to-end test against the real Go server.
//
//   go build -o naaksu-server.exe ./server && naaksu-server.exe -addr 127.0.0.1:18080 -db t.db -blobs t-blobs
//   flutter test test/integration_test.dart --dart-define=SERVER=http://127.0.0.1:18080
//
// Skipped unless SERVER is given, so a plain `flutter test` never makes
// accounts on the local server someone is using, and when it cannot be reached.
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:naaksu/config.dart';
import 'package:naaksu/data/api.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/db_chats.dart';
import 'package:naaksu/data/db_social.dart';
import 'package:naaksu/data/e2e.dart';
import 'package:naaksu/data/group_rules.dart';
import 'package:naaksu/data/media.dart';
import 'package:naaksu/data/prefs.dart';
import 'package:naaksu/data/rich.dart';
import 'package:naaksu/data/sync.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class Phone {
  final String name;
  final AppDb db;
  final SyncEngine sync;
  Phone(this.name, this.db, this.sync);
  String get id => sync.myId;
}

Future<Phone> signUp(String name, String phone) async {
  final api = Api();
  final otp = await api.requestOtp(phone);
  final (token, user, _) = await api.verify(phone, otp.devCode!, name: name);
  api.token = token;
  final db = AppDb.forTesting(NativeDatabase.memory());
  final sync = SyncEngine(db: db, api: api, e2e: E2E(db, api), myId: user.id, token: token)..start();
  return Phone(name, db, sync);
}

Future<T> waitFor<T>(Future<T?> Function() probe, {String what = 'condition', int seconds = 20}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end)) {
    final v = await probe();
    if (v != null && v != false) return v;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  throw TimeoutException('timed out waiting for $what');
}

Future<List<Message>> msgs(Phone p, String chat) => p.db.watchMessages(chat, 100).first;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  var reachable = false;

  setUpAll(() async {
    try {
      reachable = const bool.hasEnvironment('SERVER') && (await http.get(Uri.parse('${Config.server}/healthz'))).statusCode == 200;
    } catch (_) {}
  });

  test('three phones: chats, groups, media, reactions, deletes, status, calls', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92300$n');
    final bob = await signUp('Bob', '+92301$n');
    final carol = await signUp('Carol', '+92302$n');
    final all = [alice, bob, carol];
    addTearDown(() async {
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
    }
    // Everyone knows everyone (as after "new chat" by phone number).
    for (final a in all) {
      for (final b in all) {
        if (a != b) await a.db.upsertContact(b.id, '', b.name);
      }
    }

    // ---- one-to-one ----
    await alice.sync.sendText(bob.id, 'Salam Bob');
    final got = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'Salam Bob').firstOrNull,
        what: 'bob gets 1:1');
    expect(got.kind, 'text');
    await waitFor(() async => (await msgs(alice, bob.id)).first.status >= MsgStatus.delivered, what: 'delivered tick');

    // ---- reply ----
    await bob.sync.sendText(alice.id, 'Walaikum salam', replyTo: got.id);
    final reply = await waitFor(
        () async => (await msgs(alice, bob.id)).where((m) => m.body == 'Walaikum salam').firstOrNull,
        what: 'reply');
    expect(reply.replyTo, got.id);

    // ---- group ----
    final gid = await alice.sync.createGroup('Dost', [bob.id, carol.id]);
    for (final p in [bob, carol]) {
      final g = await waitFor(() => p.db.group(gid), what: '${p.name} joins group');
      expect(g.name, 'Dost');
      expect((await p.db.groupMemberIds(gid)).toSet(), {alice.id, bob.id, carol.id});
    }
    await alice.sync.sendText(gid, 'Sab ko salam');
    for (final p in [bob, carol]) {
      final m = await waitFor(() async => (await msgs(p, gid)).where((m) => m.body == 'Sab ko salam').firstOrNull,
          what: '${p.name} gets group msg');
      expect(m.senderId, alice.id);
    }
    final groupMsg = (await msgs(alice, gid)).firstWhere((m) => m.body == 'Sab ko salam');
    await waitFor(() async => (await alice.db.messageById(groupMsg.id))!.status >= MsgStatus.delivered,
        what: 'group delivered to all');
    // Carol opens the group: Alice sees read only once everyone has read.
    await carol.sync.openChat(gid);
    await waitFor(() async {
      final r = await alice.db.groupReceiptsFor(groupMsg.id);
      return r.any((x) => x.userId == carol.id && x.status == MsgStatus.read);
    }, what: 'carol read receipt');
    expect((await alice.db.messageById(groupMsg.id))!.status, MsgStatus.delivered);
    await bob.sync.openChat(gid);
    await waitFor(() async => (await alice.db.messageById(groupMsg.id))!.status == MsgStatus.read,
        what: 'group read by all');

    await bob.sync.sendText(gid, 'Walaikum salam sab');
    for (final p in [alice, carol]) {
      await waitFor(() async => (await msgs(p, gid)).any((m) => m.body == 'Walaikum salam sab' && m.senderId == bob.id),
          what: '${p.name} gets bob group msg');
    }

    // ---- reaction ----
    await carol.sync.react(gid, groupMsg.id, '❤️');
    await waitFor(() async => (await alice.db.watchReactions(gid).first)[groupMsg.id]?.first.emoji == '❤️',
        what: 'reaction');

    // ---- delete for everyone (only the sender can) ----
    await bob.sync.deleteForEveryone(gid, groupMsg.id); // not Bob's message: ignored
    await alice.sync.deleteForEveryone(gid, groupMsg.id);
    for (final p in [bob, carol]) {
      await waitFor(() async => (await p.db.messageById(groupMsg.id))?.kind == 'deleted', what: '${p.name} sees delete');
    }

    // ---- voice note (encrypted blob) ----
    final audio = Uint8List.fromList(List.generate(5000, (i) => i % 251));
    await alice.sync.sendMedia(bob.id, 'voice', audio, 'audio/webm', durationMs: 3200);
    final voice = await waitFor(
        () async => (await msgs(bob, alice.id)).where((m) => m.kind == 'voice').firstOrNull,
        what: 'voice note');
    final ref = MediaRef.tryParse(voice.body)!;
    expect(ref.uploaded, isTrue);
    expect(ref.local, isNull);
    expect(ref.durationMs, 3200);
    expect(await bob.sync.media.bytes(ref), audio);

    // ---- status ----
    // Status goes to people Bob chats with one-to-one (not every group member).
    await bob.sync.sendText(carol.id, 'Carol, salam');
    await waitFor(() async => (await msgs(carol, bob.id)).any((m) => m.body == 'Carol, salam') ? true : null, what: 'Bob to Carol');
    await bob.sync.postStatus(text: 'Aaj mausam acha hai', color: 0xFF19C39C);
    for (final p in [alice, carol]) {
      final s = await waitFor(
          () async => (await p.db.watchStatuses().first).where((s) => s.userId == bob.id).firstOrNull,
          what: '${p.name} gets status');
      expect(s.body, 'Aaj mausam acha hai');
      expect(s.viewed, isFalse);
    }

    // ---- call signalling ----
    final signal = bob.sync.callSignals.first;
    expect(await alice.sync.sendCallSignal(bob.id, {'t': 'offer', 'call': 'c1', 'sdp': 'v=0'}), isTrue);
    final s = await signal.timeout(const Duration(seconds: 10));
    expect(s.from, alice.id);
    expect(s.data['t'], 'offer');

    // ---- nothing left in any outbox ----
    for (final p in all) {
      await waitFor(() async => (await p.db.pendingControls()).isEmpty && (await p.db.outbox()).isEmpty,
          what: '${p.name} outbox empty');
    }
    expect(jsonEncode(true), 'true');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a new phone gets the messages that were locked for the old one', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final old = await signUp('Alice', '+92304$n');
    final bob = await signUp('Bob', '+92305$n');
    final open = [old, bob];
    addTearDown(() async {
      for (final p in open) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    await waitFor(() async => old.sync.isOnline && bob.sync.isOnline, what: 'online');
    await old.db.upsertContact(bob.id, '', 'Bob');
    await bob.db.upsertContact(old.id, '', 'Alice');
    // Both directions, so the session is past its first (prekey) messages.
    await bob.sync.sendText(old.id, 'pehla');
    await waitFor(() async => (await msgs(old, bob.id)).any((m) => m.body == 'pehla'), what: 'first message');
    await old.sync.sendText(bob.id, 'jawab');
    await waitFor(() async => (await msgs(bob, old.id)).any((m) => m.body == 'jawab'), what: 'reply');
    final gid = await bob.sync.createGroup('Ghar', [old.id]);
    await waitFor(() => old.db.group(gid), what: 'group');

    // The old phone goes dark; Bob keeps writing to it.
    await old.sync.stop();
    await bob.sync.sendText(old.id, 'offline ek');
    await bob.sync.sendText(old.id, 'offline do');
    await bob.sync.sendText(gid, 'group offline');
    await waitFor(() async => (await bob.db.outbox()).isEmpty, what: 'sent to server');

    // Same account, new phone, no backup.
    final fresh = await signUp('Alice', '+92304$n');
    open.add(fresh);
    expect(fresh.id, old.id);
    await waitFor(() async {
      final got = [for (final m in await msgs(fresh, bob.id)) if (m.kind == 'text') m.body];
      return got.contains('offline ek') && got.contains('offline do');
    }, what: 'locked messages arrive again');
    await waitFor(() async => (await msgs(fresh, gid)).any((m) => m.body == 'group offline'), what: 'group message');
    await waitFor(() async => (await fresh.db.group(gid))?.name == 'Ghar', what: 'group name');
    // In order, once each, and no placeholder is left behind.
    final chat = (await msgs(fresh, bob.id)).where((m) => m.kind != 'system').toList()..sort((a, b) => a.ts - b.ts);
    expect([for (final m in chat) m.body], ['offline ek', 'offline do']);

    // Normal chat goes on both ways.
    await bob.sync.sendText(fresh.id, 'ab theek hai');
    await waitFor(() async => (await msgs(fresh, bob.id)).any((m) => m.body == 'ab theek hai'), what: 'next message');
    await fresh.sync.sendText(bob.id, 'haan');
    await waitFor(() async => (await msgs(bob, fresh.id)).any((m) => m.body == 'haan'), what: 'answer');

    // The old phone finds out it is logged out instead of fighting over keys.
    old.sync.start();
    await waitFor(() async => old.sync.revoked.value, what: 'old phone logged out');
    await bob.sync.sendText(fresh.id, 'abhi bhi theek');
    await waitFor(() async => (await msgs(fresh, bob.id)).any((m) => m.body == 'abhi bhi theek'), what: 'still fine');
    await waitFor(() async => (await bob.db.pendingControls()).isEmpty && (await bob.db.outbox()).isEmpty, what: 'outbox empty');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('edit, pin, forward, a document and a video reach the other phone', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92306$n');
    final bob = await signUp('Bob', '+92307$n');
    final carol = await signUp('Carol', '+92308$n');
    final all = [alice, bob, carol];
    addTearDown(() async {
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
      for (final o in all) {
        if (o != p) await p.db.upsertContact(o.id, '', o.name);
      }
    }

    await alice.sync.sendText(bob.id, 'kal 4 baje');
    final m = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'kal 4 baje').firstOrNull, what: 'first');
    // Edit
    final mine = (await msgs(alice, bob.id)).firstWhere((x) => x.id == m.id);
    expect(await alice.sync.editText(bob.id, mine.id, 'kal 5 baje'), isTrue);
    await waitFor(() async => (await bob.db.messageById(m.id))?.body == 'kal 5 baje', what: 'edit arrives');
    expect((await bob.db.messageById(m.id))!.editedAt, greaterThan(0));
    // Bob cannot edit Alice's message on her phone
    await bob.sync.editText(alice.id, m.id, 'hacked');
    await Future<void>.delayed(const Duration(seconds: 1));
    expect((await alice.db.messageById(m.id))!.body, 'kal 5 baje');
    // Pin
    await bob.sync.pin(alice.id, m.id);
    await waitFor(() async => (await alice.db.watchPinned(bob.id).first)?.id == m.id, what: 'pin arrives');
    // A document and a video
    await alice.sync.sendMedia(bob.id, 'file', Uint8List.fromList(List.filled(3000, 7)), 'application/pdf', name: 'bill.pdf');
    await alice.sync.sendMedia(bob.id, 'video', Uint8List.fromList(List.filled(5000, 9)), 'video/mp4', durationMs: 4200, thumb: 'AAAA');
    final doc = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.kind == 'file').firstOrNull, what: 'document');
    final vid = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.kind == 'video').firstOrNull, what: 'video');
    final docRef = MediaRef.tryParse(doc.body)!;
    expect((docRef.name, docRef.size), ('bill.pdf', 3000));
    expect((await bob.sync.media.bytes(docRef)).length, 3000, reason: 'downloads and decrypts');
    expect(MediaRef.tryParse(vid.body)!.durationMs, 4200);
    // Forward the document to Carol: same file, marked forwarded
    await bob.sync.forward([doc], [carol.id]);
    final fw = await waitFor(() async => (await msgs(carol, bob.id)).where((m) => m.kind == 'file').firstOrNull, what: 'forward');
    expect(fw.forwarded, isTrue);
    expect((await carol.sync.media.bytes(MediaRef.tryParse(fw.body)!)).first, 7);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('disappearing messages and live typing work between two phones', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92309$n');
    final bob = await signUp('Bob', '+92310$n');
    final all = [alice, bob];
    addTearDown(() async {
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
      for (final o in all) {
        if (o != p) await p.db.upsertContact(o.id, '', o.name);
      }
    }
    // A first message sets up the encrypted session both ways.
    await alice.sync.sendText(bob.id, 'salam');
    await waitFor(() async => (await msgs(bob, alice.id)).any((m) => m.body == 'salam') ? true : null, what: 'first message');

    // Disappearing messages: Bob is told, and the message carries its end.
    await alice.sync.setTimer(bob.id, 86400);
    await waitFor(() async => (await bob.db.chat(alice.id))?.timer == 86400 ? true : null, what: 'timer on Bob');
    expect((await msgs(bob, alice.id)).any((m) => m.kind == 'system' && m.body.contains('24 ghante')), isTrue);
    await alice.sync.sendText(bob.id, 'ye mit jayega');
    final gone = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'ye mit jayega').firstOrNull, what: 'timed message');
    expect(gone.expiresAt, greaterThan(DateTime.now().millisecondsSinceEpoch + 86000 * 1000));
    expect(await bob.db.expireMessages(now: gone.expiresAt + 1), 1);
    expect(await bob.db.messageById(gone.id), isNull);

    // Live typing: nothing shows until both turn it on.
    await alice.sync.setLive(bob.id, true);
    await waitFor(() async => (await bob.db.chat(alice.id))!.peerLiveKey.isNotEmpty ? true : null, what: 'Bob knows Alice turned it on');
    alice.sync.sendLive(bob.id, 'kya haal');
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(bob.sync.live.value[alice.id], isNull, reason: 'Bob has not turned it on');
    await bob.sync.setLive(alice.id, true);
    await waitFor(() async => (await alice.db.chat(bob.id))!.peerLiveKey.isNotEmpty ? true : null, what: 'Alice knows Bob turned it on');
    alice.sync.sendLive(bob.id, 'kya haal hai');
    expect(await waitFor(() async => bob.sync.live.value[alice.id], what: 'live text'), 'kya haal hai');
    alice.sync.sendLive(bob.id, '');
    await waitFor(() async => bob.sync.live.value[alice.id] == null ? true : null, what: 'live text cleared');
    // Turned off: Bob stops seeing it.
    await alice.sync.setLive(bob.id, false);
    await waitFor(() async => (await bob.db.chat(alice.id))!.peerLiveKey.isEmpty ? true : null, what: 'Alice off on Bob');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('live typing turned on before the first message; an app off screen shows last seen', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92313$n');
    final bob = await signUp('Bob', '+92314$n');
    addTearDown(() async {
      for (final p in [alice, bob]) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    await waitFor(() async => alice.sync.isOnline && bob.sync.isOnline ? true : null, what: 'both online');
    await alice.db.upsertContact(bob.id, '', 'Bob');
    await bob.db.upsertContact(alice.id, '', 'Alice');

    await alice.sync.setLive(bob.id, true);
    await waitFor(() async => (await bob.db.chat(alice.id))?.peerLiveKey.isNotEmpty == true ? true : null, what: 'Bob knows');
    await bob.sync.setLive(alice.id, true);
    await waitFor(() async => (await alice.db.chat(bob.id))?.peerLiveKey.isNotEmpty == true ? true : null, what: 'Alice knows');
    for (final (from, to) in [(alice, bob), (bob, alice)]) {
      from.sync.sendLive(to.id, 'salam');
      expect(await waitFor(() async => to.sync.live.value[from.id], what: 'live text from ${from.name}'), 'salam');
    }

    // Bob leaves the app: still connected, but Alice sees "last seen".
    await alice.sync.openChat(bob.id);
    await waitFor(() async => alice.sync.presence.value[bob.id]?.online == true ? true : null, what: 'Bob online');
    bob.sync.setAway(true);
    await waitFor(() async => alice.sync.presence.value[bob.id]?.online == false ? true : null, what: 'Bob away');
    expect(alice.sync.presence.value[bob.id]!.lastSeen, greaterThan(DateTime.now().millisecondsSinceEpoch - 60000));
    await alice.sync.sendText(bob.id, 'phir bhi milta hai');
    await waitFor(() async => (await msgs(bob, alice.id)).any((m) => m.body == 'phir bhi milta hai') ? true : null, what: 'message while away');
    bob.sync.setAway(false);
    await waitFor(() async => alice.sync.presence.value[bob.id]?.online == true ? true : null, what: 'Bob back');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a chat left open while the app is not in front: notified and unread, read on coming back', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92304$n');
    final bob = await signUp('Bob', '+92305$n');
    addTearDown(() async {
      for (final p in [alice, bob]) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    await waitFor(() async => alice.sync.isOnline && bob.sync.isOnline, what: 'online');
    await alice.db.upsertContact(bob.id, '', 'Bob');
    await bob.db.upsertContact(alice.id, '', 'Alice');
    final told = <String>{}, seen = <String>[];
    var sent = 0;
    bob.sync.onIncoming = told.addAll;
    bob.sync.onSeen = seen.add;
    alice.sync.onSent = () => sent++;
    await bob.sync.openChat(alice.id);

    await alice.sync.sendText(bob.id, 'dekh raha hai');
    await waitFor(() async => (await msgs(alice, bob.id)).first.status == MsgStatus.read, what: 'read at once');
    expect(sent, 1);
    expect(seen, [alice.id]);
    expect(told, isEmpty);

    bob.sync.setLooking(false); // home button; the chat stays open behind
    await alice.sync.sendText(bob.id, 'nahi dekh raha');
    await waitFor(() async => told.contains(alice.id), what: 'a notification');
    await waitFor(() async => (await msgs(alice, bob.id)).first.status >= MsgStatus.delivered, what: 'delivered');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect((await msgs(alice, bob.id)).first.status, MsgStatus.delivered, reason: 'no blue ticks for what was not seen');
    expect((await bob.db.unreadForNotification(alice.id)).single.body, 'nahi dekh raha');

    bob.sync.setLooking(true);
    await waitFor(() async => (await msgs(alice, bob.id)).first.status == MsgStatus.read, what: 'read on coming back');
    expect(await bob.db.unreadForNotification(alice.id), isEmpty);
  });

  test('a phone woken in the background fetches quietly and is told what is new', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92311$n');
    final bob = await signUp('Bob', '+92312$n');
    addTearDown(() async {
      for (final p in [alice, bob]) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in [alice, bob]) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
      await p.db.upsertContact(p == alice ? bob.id : alice.id, '', p == alice ? 'Bob' : 'Alice');
    }
    // Alice watches Bob's online status.
    await alice.sync.openChat(bob.id);
    alice.sync.closeChat(bob.id);
    // New messages in a chat that is not open are reported; in the open one not.
    final told = <String>{};
    bob.sync.onIncoming = told.addAll;
    await alice.sync.sendText(bob.id, 'pehla');
    await waitFor(() async => told.contains(alice.id) ? true : null, what: 'Bob told about Alice');
    told.clear();
    await bob.sync.openChat(alice.id);
    await alice.sync.sendText(bob.id, 'doosra');
    await waitFor(() async => (await msgs(bob, alice.id)).any((m) => m.body == 'doosra') ? true : null, what: 'second message');
    expect(told, isEmpty, reason: 'the chat was open');
    bob.sync.closeChat(alice.id);

    // Bob's app closes. A message waits; a background fetch picks it up
    // without Alice seeing Bob online.
    await bob.sync.stop();
    await waitFor(() async => alice.sync.presence.value[bob.id]?.online == false ? true : null, what: 'Bob offline');
    await alice.sync.sendText(bob.id, 'teesra');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final api = Api()..token = bob.sync.token;
    final quiet = SyncEngine(db: bob.db, api: api, e2e: E2E(bob.db, api), myId: bob.id, token: bob.sync.token, quiet: true);
    final fresh = <String>{};
    quiet.onIncoming = fresh.addAll;
    quiet.start();
    addTearDown(quiet.stop);
    await waitFor(() async => quiet.synced.value > 0 ? true : null, what: 'synced');
    await waitFor(() async => (await msgs(bob, alice.id)).any((m) => m.body == 'teesra') ? true : null, what: 'fetched in background');
    expect(fresh, {alice.id});
    expect(await bob.db.unreadForNotification(alice.id), isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(alice.sync.presence.value[bob.id]?.online, isFalse, reason: 'a background fetch is not "online"');
    // "Mark as read" from the notification: Alice sees blue ticks.
    await quiet.markRead(alice.id);
    final sent = (await msgs(alice, bob.id)).firstWhere((m) => m.body == 'teesra');
    await waitFor(() async => (await alice.db.messageById(sent.id))?.status == MsgStatus.read ? true : null, what: 'read ticks');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('privacy, two-step PIN and who may add me to groups', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92313$n');
    final bob = await signUp('Bob', '+92314$n');
    final carol = await signUp('Carol', '+92315$n');
    final all = [alice, bob, carol];
    addTearDown(() async {
      Prefs.groupAdd.value = 'all';
      Prefs.declinedGroups.value = {};
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
      for (final o in all) {
        if (o != p) await p.db.upsertContact(o.id, '', o.name);
      }
    }
    final aApi = Api()..token = alice.sync.token;
    // About only for contacts: Alice chats with Bob, not with Carol.
    await aApi.updateProfile(name: 'Alice', about: 'kaam par', photo: '');
    await aApi.setPrivacy(const PrivacySettings(about: 'contacts'));
    await alice.sync.sendText(bob.id, 'salam');
    await waitFor(() async => (await msgs(bob, alice.id)).isNotEmpty ? true : null, what: 'first message');
    await aApi.setContacts(await alice.db.contactIds());
    expect((await (Api()..token = bob.sync.token).user(alice.id)).about, 'kaam par');
    expect((await (Api()..token = carol.sync.token).user(alice.id)).about, '');

    // Two-step PIN: the sign-in code alone is not enough.
    await aApi.setPin('482910');
    expect((await aApi.privacy()).pin, isTrue);
    final fresh = Api();
    final otp = await fresh.requestOtp('+92313$n');
    PinNeeded? need;
    try {
      await fresh.verify('+92313$n', otp.devCode!);
    } on PinNeeded catch (p) {
      need = p;
    }
    expect(need, isNotNull);
    await expectLater(fresh.verifyPin(need!.ticket, '000000'), throwsA(isA<ApiException>().having((e) => e.data['triesLeft'], 'tries left', 4)));
    final (token, user, _) = await fresh.verifyPin(need.ticket, '482910');
    expect(user.id, alice.id);
    expect(token, isNotEmpty);

    // Who can add me to groups: my contacts. Carol (no chat with Bob) cannot.
    Prefs.groupAdd.value = 'contacts';
    final gid = await carol.sync.createGroup('Carol ka group', [bob.id]);
    await waitFor(() async => (await msgs(bob, carol.id)).any((m) => m.kind == 'system' && m.body.contains('privacy')) ? true : null, what: 'declined notice');
    expect(await bob.db.group(gid), isNull);
    expect(Prefs.declinedGroups.value, contains(gid));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('groups: admins, removing, only admins send, invite links', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92316$n');
    final bob = await signUp('Bob', '+92317$n');
    final carol = await signUp('Carol', '+92318$n');
    final dave = await signUp('Dave', '+92319$n');
    final all = [alice, bob, carol, dave];
    addTearDown(() async {
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
      for (final o in all) {
        if (o != p) await p.db.upsertContact(o.id, '', o.name);
      }
    }
    final gid = await alice.sync.createGroup('Dost', [bob.id, carol.id]);
    for (final p in [bob, carol]) {
      await waitFor(() async => (await p.db.groupMemberIds(gid)).length == 3 ? true : null, what: '${p.name} in the group');
    }
    // Bob is not an admin: his attempt to remove Carol is ignored by everyone.
    expect((await bob.db.group(gid))!.isAdmin(bob.id), isFalse);
    await bob.sync.removeGroupMember(gid, carol.id);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(await carol.db.groupMemberIds(gid), contains(carol.id));

    // Alice makes Bob an admin; Bob sees it.
    await alice.sync.setGroupAdmin(gid, bob.id, true);
    await waitFor(() async => (await bob.db.group(gid))!.isAdmin(bob.id) ? true : null, what: 'Bob admin');

    // Only admins may send: Carol's message is dropped by the others.
    await alice.sync.setGroupPerms(gid, const GroupPerms(send: 'admins'));
    await waitFor(() async => (await carol.db.group(gid))!.rules.send == 'admins' ? true : null, what: 'rule reached Carol');
    await carol.sync.sendText(gid, 'mera message');
    await bob.sync.sendText(gid, 'admin ka message');
    await waitFor(() async => (await msgs(alice, gid)).any((m) => m.body == 'admin ka message') ? true : null, what: 'admin message');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect((await msgs(alice, gid)).any((m) => m.body == 'mera message'), isFalse);

    // Dave joins with the invite link; Alice's phone adds him.
    final link = await alice.sync.groupInviteLink(gid);
    expect(link, contains('/join#'));
    expect(await dave.sync.joinByLink(link!), 'Dost');
    await waitFor(() async => (await dave.db.groupMemberIds(gid)).contains(dave.id) ? true : null, what: 'Dave joined');
    await waitFor(() async => (await carol.db.groupMemberIds(gid)).contains(dave.id) ? true : null, what: 'Carol sees Dave');

    // An admin removes Carol: she is told and is out.
    await alice.sync.removeGroupMember(gid, carol.id);
    await waitFor(() async => (await msgs(carol, gid)).any((m) => m.kind == 'system' && m.body.contains('nikal diya')) ? true : null, what: 'Carol told');
    expect(await carol.db.groupMemberIds(gid), isNot(contains(carol.id)));
    await waitFor(() async => (await bob.db.groupMemberIds(gid)).contains(carol.id) ? null : true, what: 'Bob sees Carol gone');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('location, contact, poll votes, sticker, link preview and a scheduled message', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92320$n');
    final bob = await signUp('Bob', '+92321$n');
    final carol = await signUp('Carol', '+92322$n');
    final all = [alice, bob, carol];
    addTearDown(() async {
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
      for (final o in all) {
        if (o != p) await p.db.upsertContact(o.id, '', o.name);
      }
    }
    Future<Message> arrives(Phone p, String chat, bool Function(Message) test, String what) =>
        waitFor(() async => (await msgs(p, chat)).where(test).firstOrNull, what: what);

    await alice.sync.sendLocation(bob.id, const Place(24.8607, 67.0011, 'Karachi'));
    final loc = await arrives(bob, alice.id, (m) => m.kind == 'location', 'location');
    expect(Place.tryParse(loc.body)!.name, 'Karachi');
    expect(AppDb.previewOf(loc), contains('Karachi'));

    await alice.sync.sendContact(bob.id, SharedContact(carol.id, 'Carol', '+92322$n'));
    final card = await arrives(bob, alice.id, (m) => m.kind == 'contact', 'contact');
    expect(SharedContact.tryParse(card.body)!.id, carol.id);

    await alice.sync.sendSticker(bob.id, const Sticker('😂'));
    await arrives(bob, alice.id, (m) => m.kind == 'sticker', 'sticker');

    // The page's title travels with the message; Bob's phone never opens the link.
    await alice.sync.sendText(bob.id, 'parho ${Config.server}/privacy');
    final linked = await arrives(bob, alice.id, (m) => m.body.contains('/privacy'), 'link');
    expect(LinkPreview.tryParse(linked.preview)?.title, isNotEmpty);

    // A group poll: everyone sees everyone's vote.
    final gid = await alice.sync.createGroup('Plan', [bob.id, carol.id]);
    await waitFor(() async => (await carol.db.groupMemberIds(gid)).length == 3 ? true : null, what: 'group');
    await alice.sync.sendPoll(gid, const Poll('Kab milein?', ['Hafta', 'Itwar']));
    final poll = await arrives(carol, gid, (m) => m.kind == 'poll', 'poll');
    await bob.sync.vote(gid, (await arrives(bob, gid, (m) => m.kind == 'poll', 'poll on Bob')).id, [1]);
    await carol.sync.vote(gid, poll.id, [0]);
    final votes = await waitFor(() async {
      final v = await alice.db.watchVotes(poll.id).first;
      return v.length == 2 ? v : null;
    }, what: 'votes on Alice');
    expect(votes[bob.id], [1]);
    expect(votes[carol.id], [0]);

    // Scheduled: sent once it is due.
    await alice.sync.schedule(bob.id, 'yaad dihani', DateTime.now().subtract(const Duration(seconds: 1)));
    await alice.sync.sendDue();
    await arrives(bob, alice.id, (m) => m.body == 'yaad dihani', 'scheduled message');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a call signal sent while the connection is down still arrives, once; a photo sticker opens on the other phone', () async {
    if (!reachable) return markTestSkipped('no server');
    final n = Random().nextInt(8999999) + 1000000;
    final bob = await signUp('Bob', '+92311$n');
    // Ali's connection can be cut from here.
    final api = Api();
    final otp = await api.requestOtp('+92312$n');
    final (token, user, _) = await api.verify('+92312$n', otp.devCode!, name: 'Ali');
    api.token = token;
    final db = AppDb.forTesting(NativeDatabase.memory());
    WebSocketChannel? ch;
    final ali = Phone('Ali', db, SyncEngine(db: db, api: api, e2e: E2E(db, api), myId: user.id, token: token, connect: (u) => ch = WebSocketChannel.connect(u))..start());
    await waitFor(() async => ali.sync.isOnline && bob.sync.isOnline, what: 'both online');
    final got = <String>[];
    bob.sync.callSignals.listen((s) => got.add('${s.data['t']}'));

    expect(await ali.sync.sendCallSignal(bob.id, {'t': 'offer', 'call': 'c1'}), isTrue);
    await waitFor(() async => got.length == 1, what: 'the first signal');
    await ch!.sink.close();
    await waitFor(() async => !ali.sync.isOnline, what: 'ali offline');
    final sent = ali.sync.sendCallSignal(bob.id, {'t': 'ice', 'call': 'c1'});
    expect(await sent, isTrue, reason: 'it waits for the connection');
    await waitFor(() async => got.length == 2, what: 'the signal after reconnecting');
    // Cut right after sending: sent again if it was lost, never handled twice.
    unawaited(ali.sync.sendCallSignal(bob.id, {'t': 'end', 'call': 'c1'}).then((_) => ch!.sink.close()));
    await waitFor(() async => got.contains('end'), what: 'the last signal');
    await waitFor(() async => ali.sync.isOnline, what: 'ali online again');
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(got, ['offer', 'ice', 'end']);

    final png = Uint8List.fromList(List.generate(90000, (i) => i % 251));
    await ali.sync.sendMedia(bob.id, 'sticker', png, 'image/png', name: MediaRef.stickerName);
    final m = await waitFor(() async => (await msgs(bob, ali.id)).where((m) => m.kind == 'sticker').firstOrNull, what: 'sticker');
    final photo = Sticker.tryParse(m.body)!.photo!;
    expect(photo.local, isNull);
    expect(await bob.sync.media.bytes(photo), png);
    await ali.sync.stop();
    await bob.sync.stop();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('status: only chosen people get it, views come back, replies land in the chat', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92323$n');
    final bob = await signUp('Bob', '+92324$n');
    final carol = await signUp('Carol', '+92325$n');
    final all = [alice, bob, carol];
    addTearDown(() async {
      Prefs.statusAudience.value = 'contacts';
      Prefs.statusList.value = {};
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
      for (final o in all) {
        if (o != p) await p.db.upsertContact(o.id, '', o.name);
      }
    }
    // Alice chats with both, then shares her status only with Bob.
    for (final o in [bob, carol]) {
      await alice.sync.sendText(o.id, 'salam');
      await waitFor(() async => (await msgs(o, alice.id)).isNotEmpty ? true : null, what: 'hello to ${o.name}');
    }
    Prefs.statusAudience.value = 'only';
    Prefs.statusList.value = {bob.id};
    expect(await alice.sync.statusAudience(), [bob.id]);
    await alice.sync.postStatus(text: 'aaj chutti');
    final st = await waitFor(() async => (await bob.db.watchStatuses().first).where((s) => s.userId == alice.id).firstOrNull, what: 'status on Bob');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect((await carol.db.watchStatuses().first).where((s) => s.userId == alice.id), isEmpty, reason: 'Carol was not chosen');

    // Bob views it: Alice sees him among the viewers. He replies in the chat.
    await bob.sync.statusSeen(st);
    await waitFor(() async => (await (alice.db.select(alice.db.statusViews)..where((v) => v.statusId.equals(st.id))).get()).isNotEmpty ? true : null, what: 'view');
    await bob.sync.replyToStatus(st, 'mubarak');
    final reply = await waitFor(() async => (await msgs(alice, bob.id)).where((m) => m.body.contains('mubarak')).firstOrNull, what: 'reply');
    expect(reply.body, contains('aaj chutti'));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('ticks privacy per chat, and when each message was delivered and read', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92316$n');
    final bob = await signUp('Bob', '+92317$n');
    final all = [alice, bob];
    addTearDown(() async {
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
    }
    await alice.db.upsertContact(bob.id, '', 'Bob');
    await bob.db.upsertContact(alice.id, '', 'Alice');

    // Normal: delivered then read, each with its time.
    await alice.sync.sendText(bob.id, 'pehla');
    final first = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'pehla').firstOrNull, what: 'first');
    await waitFor(() async => ((await alice.db.messageById(first.id))!.deliveredAt ?? 0) > 0 ? true : null, what: 'delivered time');
    await bob.sync.markRead(alice.id);
    final read = await waitFor(() async {
      final m = await alice.db.messageById(first.id);
      return m!.status == MsgStatus.read && (m.readAt ?? 0) > 0 ? m : null;
    }, what: 'read time');
    expect(read.readAt!, greaterThanOrEqualTo(read.deliveredAt!));

    // Bob turns off blue ticks for Alice only: she sees up to double ticks.
    await bob.db.setReadReceipts(alice.id, 2);
    await alice.sync.sendText(bob.id, 'doosra');
    final second = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'doosra').firstOrNull, what: 'second');
    await waitFor(() async => (await alice.db.messageById(second.id))!.status == MsgStatus.delivered ? true : null, what: 'double tick');
    await bob.sync.markRead(alice.id);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect((await alice.db.messageById(second.id))!.status, MsgStatus.delivered, reason: 'no blue ticks');

    // Bob turns off double ticks for Alice: one tick only.
    await bob.db.setDeliveryReceipts(alice.id, 2);
    await alice.sync.sendText(bob.id, 'teesra');
    final third = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'teesra').firstOrNull, what: 'third');
    await bob.sync.markRead(alice.id);
    await Future<void>.delayed(const Duration(seconds: 2));
    final t = (await alice.db.messageById(third.id))!;
    expect((t.status, t.deliveredAt), (MsgStatus.sent, null), reason: 'one tick only');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('delete for everyone turned off, Naaksu reactions, and the AI account', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92326$n');
    final bob = await signUp('Bob', '+92327$n');
    addTearDown(() async {
      for (final p in [alice, bob]) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in [alice, bob]) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
    }
    await alice.db.upsertContact(bob.id, '', 'Bob');
    await bob.db.upsertContact(alice.id, '', 'Alice');

    await alice.sync.sendText(bob.id, 'wada');
    final m = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'wada').firstOrNull, what: 'message');

    // Bob turns it off: Alice's copy goes, his stays, and nobody is told.
    await alice.sync.sendText(bob.id, 'raaz');
    final kept = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'raaz').firstOrNull, what: 'second message');
    await bob.sync.setKeep(alice.id, true);
    await alice.sync.deleteForEveryone(bob.id, kept.id);
    expect((await alice.db.messageById(kept.id))!.kind, 'deleted');
    await alice.sync.sendText(bob.id, 'baad'); // arrives after the delete
    await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.body == 'baad').firstOrNull, what: 'the one after');
    expect((await bob.db.messageById(kept.id))!.body, 'raaz');
    for (final (p, o) in [(alice, bob), (bob, alice)]) {
      expect((await msgs(p, o.id)).where((x) => x.kind == 'system'), isEmpty, reason: '${p.name} sees no notice');
    }

    // Back on: deleting works again.
    await bob.sync.setKeep(alice.id, false);
    await bob.sync.react(alice.id, m.id, 'n:love');
    await waitFor(() async => (await alice.db.watchReactions(bob.id).first)[m.id]?.first.emoji == 'n:love' ? true : null, what: 'Naaksu reaction');
    await alice.sync.deleteForEveryone(bob.id, m.id);
    await waitFor(() async => (await bob.db.messageById(m.id))!.kind == 'deleted' ? true : null, what: 'deleted for both');

    final acc = await alice.sync.api.aiAccount();
    expect((acc.credits, acc.freeLeft), (0.0, acc.freePerDay));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('view once, events, tags, advanced privacy and usernames between phones', () async {
    if (!reachable) {
      markTestSkipped('no server at ${Config.server}');
      return;
    }
    final n = Random().nextInt(9000000) + 1000000;
    final alice = await signUp('Alice', '+92328$n');
    final bob = await signUp('Bob', '+92329$n');
    final carol = await signUp('Carol', '+92330$n');
    final all = [alice, bob, carol];
    addTearDown(() async {
      for (final p in all) {
        await p.sync.stop();
        await p.db.close();
      }
    });
    for (final p in all) {
      await waitFor(() async => p.sync.isOnline, what: '${p.name} online');
    }

    // Found by username, which needs its key; the number stays hidden.
    final name = 'bob_$n';
    await bob.sync.api.setUsername('@$name', key: 'chai1');
    expect(await bob.sync.api.username(), (name, 'chai1'));
    await expectLater(alice.sync.startChatWithPhone('@$name'), throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)));
    expect(await alice.sync.startChatWithPhone(name, key: 'chai1'), bob.id);
    expect((await alice.db.contact(bob.id))!.phone, '@$name');
    await carol.sync.startChatWithPhone('+92329$n');
    expect((await carol.db.contact(bob.id))!.phone, '+92329$n');

    // View once: Bob opens it, and it is gone on both phones.
    final photo = Uint8List.fromList(List.generate(4000, (i) => i % 251));
    await alice.sync.sendMedia(bob.id, 'image', photo, 'image/jpeg', once: true);
    final once = await waitFor(() async => (await msgs(bob, alice.id)).where((m) => m.kind == 'once').firstOrNull, what: 'view once');
    final ref = MediaRef.tryParse(once.body)!;
    expect(await bob.sync.media.bytes(ref), photo);
    final mine = MediaRef.tryParse((await alice.db.messageById(once.id))!.body)!;
    expect(alice.sync.media.peek(mine), null, reason: 'the sender keeps no copy');
    await bob.sync.forward([once], [carol.id]);
    await bob.sync.onceOpened(once);
    await bob.sync.media.forget(ref);
    expect(bob.sync.media.peek(ref), null);
    expect(MediaRef.tryParse((await bob.db.messageById(once.id))!.body)!.gone, true);
    await waitFor(() async => MediaRef.tryParse((await alice.db.messageById(once.id))!.body)!.gone ? true : null, what: 'Alice sees Opened');
    expect((await msgs(bob, carol.id)).where((m) => m.kind == 'once'), isEmpty, reason: 'never forwarded');

    // Advanced chat privacy, for both.
    await alice.sync.setGuarded(bob.id, true);
    await waitFor(() async => await bob.db.isGuarded(alice.id) ? true : null, what: 'guarded for Bob');

    // A tag, also for someone added later; an event with a +1.
    final gid = await alice.sync.createGroup('Team', [bob.id]);
    await waitFor(() => bob.db.group(gid), what: 'Bob joins');
    await bob.sync.setMyTag(gid, 'Coach');
    await waitFor(() async => await alice.db.tagOf(gid, bob.id) == 'Coach' ? true : null, what: 'tag');
    await alice.sync.addGroupMembers(gid, [carol.id]);
    await waitFor(() async => await carol.db.tagOf(gid, bob.id) == 'Coach' ? true : null, what: 'tag for the new member');
    await alice.sync.sendEvent(gid, ChatEvent('Match', DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch));
    final ev = await waitFor(() async => (await msgs(bob, gid)).where((m) => m.kind == 'event').firstOrNull, what: 'event');
    await bob.sync.vote(gid, ev.id, [ChatEvent.going, ChatEvent.plusOne]);
    await waitFor(() async => (await alice.db.watchVotes(ev.id).first)[bob.id]?.length == 2 ? true : null, what: 'going +1');

    // A closed poll takes no more votes.
    await alice.sync.sendPoll(gid, const Poll('Kab?', ['Aaj', 'Kal'], endsAt: 1000));
    final poll = await waitFor(() async => (await msgs(bob, gid)).where((m) => m.kind == 'poll').firstOrNull, what: 'poll');
    await bob.sync.vote(gid, poll.id, [0]);
    await bob.sync.sendText(gid, 'vote ke baad');
    await waitFor(() async => (await msgs(alice, gid)).where((m) => m.body == 'vote ke baad').firstOrNull, what: 'after the vote');
    expect(await alice.db.watchVotes(poll.id).first, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
