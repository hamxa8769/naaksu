import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/foundation.dart';

import '../config.dart';
import '../l10n.dart';
import 'api.dart';
import 'db.dart';
import 'e2e.dart';
import 'notify.dart';
import 'session.dart';
import 'sync.dart';

/// Fetching messages while the app is closed (a push woke it up), and
/// answering from a notification without opening the app.
///
/// Only one connection may decrypt at a time (the encryption ratchet moves
/// on with every message). So when the app itself is running, a background
/// isolate only tells it to look; and when the app starts while a background
/// fetch runs, the app asks it to finish first.
class BgSync {
  static const _mainName = 'naaksu.app';
  static const _bgName = 'naaksu.bg';
  static ReceivePort? _mainPort;

  /// The running app: background isolates hand their work to [handle].
  static void registerApp(void Function(List<Object?> msg) handle) {
    if (kIsWeb) return;
    unregisterApp();
    final port = ReceivePort();
    _mainPort = port;
    IsolateNameServer.removePortNameMapping(_mainName);
    IsolateNameServer.registerPortWithName(port.sendPort, _mainName);
    port.listen((m) {
      if (m is List) handle(m);
    });
  }

  static void unregisterApp() {
    if (kIsWeb) return;
    _mainPort?.close();
    _mainPort = null;
    IsolateNameServer.removePortNameMapping(_mainName);
  }

  /// The app is starting: if a background fetch is running, let it finish.
  static Future<void> waitForBackground() async {
    if (kIsWeb) return;
    final bg = IsolateNameServer.lookupPortByName(_bgName);
    if (bg == null) return;
    bg.send('stop');
    for (var i = 0; i < 50 && IsolateNameServer.lookupPortByName(_bgName) != null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// A push said there are messages.
  static Future<void> fetch() => _run(['kick'], (s, db) async {});

  static Future<void> reply(String chatId, String text) => _run(['reply', chatId, text], (s, db) async {
        await s.sendText(chatId, text);
        await s.markRead(chatId);
        await Notify.cancelChat(chatId);
        // Wait for the server to take it (or give up; it stays queued).
        for (var i = 0; i < 80; i++) {
          final mine = await db.outbox();
          if (mine.isEmpty) break;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });

  static Future<void> markRead(String chatId) => _run(['read', chatId], (s, db) async {
        await s.markRead(chatId);
        await Future<void>.delayed(const Duration(milliseconds: 400)); // let the receipt go out
      });

  static Future<void> _run(List<Object?> forApp, Future<void> Function(SyncEngine s, AppDb db) job) async {
    final app = IsolateNameServer.lookupPortByName(_mainName);
    if (app != null) {
      app.send(forApp); // the app is running: it does this itself
      return;
    }
    if (IsolateNameServer.lookupPortByName(_bgName) != null) return; // another fetch is on it

    final session = await SessionStore.load();
    if (session == null) return;
    await Config.load();
    await L10n.load();
    await NotifyPrefs.load();
    await Notify.init();
    Notify.myName = session['name'] ?? '';

    final stop = ReceivePort();
    IsolateNameServer.registerPortWithName(stop.sendPort, _bgName);
    final stopped = Completer<void>();
    stop.listen((_) {
      if (!stopped.isCompleted) stopped.complete();
    });

    final db = SessionStore.openDb(session['id']!);
    final api = Api()..token = session['token'];
    final s = SyncEngine(db: db, api: api, e2e: E2E(db, api), myId: session['id']!, token: session['token']!, quiet: true);
    final fresh = <String>{};
    s.onIncoming = fresh.addAll;
    try {
      s.start();
      // Wait until the server has sent everything that was waiting.
      final synced = Completer<void>();
      void onSynced() {
        if (s.synced.value > 0 && !synced.isCompleted) synced.complete();
      }

      s.synced.addListener(onSynced);
      await Future.any([synced.future, stopped.future, Future<void>.delayed(const Duration(seconds: 20))]);
      s.synced.removeListener(onSynced);
      // The last batch is decrypted and stored a moment after it arrives.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!stopped.isCompleted && s.isOnline) await job(s, db);
      if (fresh.isNotEmpty) await Notify.showChats(db, fresh);
    } catch (e) {
      debugPrint('background fetch: $e');
    } finally {
      await s.stop();
      await db.close();
      IsolateNameServer.removePortNameMapping(_bgName);
      stop.close();
    }
  }
}
