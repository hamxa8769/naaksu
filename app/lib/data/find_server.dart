import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'lan_scan_io.dart' if (dart.library.js_interop) 'lan_scan_web.dart' as lan;
import 'sync.dart';

/// Finding a test server (local-server.bat) on the WiFi, so nobody has to
/// type its address, which changes with every network.
class FindServer {
  /// Off in widget tests, which have no network to look through.
  static bool canScan = !kIsWeb;

  /// Is a Naaksu server there? Only one knows this page.
  static Future<bool> isNaaksu(String server, {Duration wait = const Duration(seconds: 3)}) async {
    try {
      final r = await http.get(Uri.parse('$server/v1/auth/methods')).timeout(wait);
      return r.statusCode == 200 && r.body.contains('"email"');
    } catch (_) {
      return false;
    }
  }

  /// Every Naaksu server on this device's own network(s): about 4 seconds.
  static Future<List<String>> scan({int port = 8080}) async {
    final hosts = <String>{};
    for (final a in await lan.privateAddresses()) {
      if (!Config.isNearby(a)) continue; // mobile data and VPNs: not ours to look through
      final net = a.substring(0, a.lastIndexOf('.'));
      hosts.addAll([for (var i = 1; i < 255; i++) '$net.$i']);
    }
    final queue = hosts.toList();
    final found = <String>[];
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final h = queue.removeLast();
        if (await lan.answers(h, port, const Duration(milliseconds: 700)) && await isNaaksu('http://$h:$port')) found.add('http://$h:$port');
      }
    }

    await Future.wait([for (var i = 0; i < 48; i++) worker()]);
    return found;
  }

  /// Is [server] the very one that gave us [token]? It must prove it; the
  /// token itself is not sent (see server/proof.go).
  static Future<bool> isOurs(String server, String token) async {
    final key = sha256.convert(utf8.encode(token)).toString();
    final r = Random.secure();
    final nonce = [for (var i = 0; i < 32; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    try {
      final res = await http
          .post(Uri.parse('$server/v1/server/proof'),
              headers: {'Content-Type': 'application/json'}, body: jsonEncode({'id': sha256.convert(utf8.encode(key)).toString(), 'nonce': nonce}))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return false;
      return (jsonDecode(res.body) as Map)['proof'] == Hmac(sha256, utf8.encode(key)).convert(utf8.encode(nonce)).toString();
    } catch (_) {
      return false;
    }
  }
}

/// Signed in to a server on the home network that has gone quiet: it has
/// probably got a new address. Looks for it and carries on where it is now.
class ServerFollower {
  final SyncEngine sync;
  ServerFollower(this.sync);

  Timer? _tick;
  DateTime _lastOnline = DateTime.now().subtract(const Duration(seconds: 4)); // at the start, look soon
  DateTime _lastLook = DateTime.fromMillisecondsSinceEpoch(0);
  bool _looking = false;

  void start() => _tick = Timer.periodic(const Duration(seconds: 3), (_) => _check());
  void stop() => _tick?.cancel();

  static bool get _applies {
    final host = Uri.parse(Config.server).host;
    return !kIsWeb && host != 'localhost' && host != '127.0.0.1' && Config.isNearby(host);
  }

  Future<void> _check() async {
    final now = DateTime.now();
    if (sync.isOnline) {
      _lastOnline = now;
      return;
    }
    if (_looking || !_applies || now.difference(_lastOnline).inSeconds < 8 || now.difference(_lastLook).inSeconds < 40) return;
    _looking = true;
    _lastLook = now;
    try {
      for (final s in await FindServer.scan(port: Uri.parse(Config.server).port)) {
        if (sync.isOnline) return;
        if (!await FindServer.isOurs(s, sync.token)) continue;
        debugPrint('server moved to $s');
        await Config.setServer(s);
        sync.kick();
        return;
      }
    } catch (e) {
      debugPrint('looking for the server: $e');
    } finally {
      _looking = false;
    }
  }
}
