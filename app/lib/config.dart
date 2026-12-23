import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Build-time settings, passed with --dart-define.
///
///   flutter run -d windows --dart-define=SERVER=http://localhost:8080 --dart-define=PROFILE=alice
///
/// PROFILE keeps a separate database and login per name, so two copies of
/// the app on one machine can act as two different users while testing.
/// On the Android emulator the host machine is http://10.0.2.2:8080.
class Config {
  static const builtInServer = String.fromEnvironment('SERVER', defaultValue: 'http://localhost:8080');
  static const _profileDefine = String.fromEnvironment('PROFILE', defaultValue: 'default');

  /// On the web, `?profile=bob` in the address bar picks the profile, so two
  /// browser tabs can be two users without separate builds.
  static final String profile = Uri.base.queryParameters['profile'] ?? _profileDefine;

  // ---- which server ----
  //
  // Normally the one the app was built for. While signed out, a long press on
  // the logo can point it at another one, such as local-server.ps1 on a PC.

  static const _storage = FlutterSecureStorage();
  static String get _serverKey => 'naaksu.$profile.server';

  static String _server = builtInServer;
  static String get server => _server;
  static bool get isBuiltInServer => _server == builtInServer;

  static Future<void> load() async {
    final saved = await _storage.read(key: _serverKey);
    _server = saved == null ? builtInServer : (parseServer(saved) ?? builtInServer);
  }

  /// Null goes back to the built-in server.
  static Future<void> setServer(String? address) async {
    _server = address ?? builtInServer;
    if (isBuiltInServer) {
      await _storage.delete(key: _serverKey);
    } else {
      await _storage.write(key: _serverKey, value: _server);
    }
  }

  /// Turns what the user typed ("192.168.1.12:8080", "chat.example.com") into
  /// a server address, or null. Unencrypted http is only for this computer and
  /// the home network: anywhere else, others could read the login.
  static String? parseServer(String typed) {
    var s = typed.trim();
    if (s.isEmpty || s.contains(RegExp(r'\s'))) return null;
    final hasScheme = s.contains('://');
    if (!hasScheme) s = 'http://$s';
    final u = Uri.tryParse(s);
    if (u == null || u.host.isEmpty || u.userInfo.isNotEmpty || (u.scheme != 'http' && u.scheme != 'https')) return null;
    final near = isNearby(u.host);
    if (hasScheme && u.scheme == 'http' && !near) return null;
    final scheme = hasScheme ? u.scheme : (near ? 'http' : 'https');
    final port = u.hasPort ? ':${u.port}' : (near && scheme == 'http' ? ':8080' : '');
    return '$scheme://${u.host}$port';
  }

  /// This device, or a private network address.
  static bool isNearby(String host) {
    if (host == 'localhost' || host.endsWith('.local')) return true;
    final p = [for (final x in host.split('.')) int.tryParse(x) ?? -1];
    if (p.length != 4 || p.any((x) => x < 0 || x > 255)) return false;
    return p[0] == 127 || p[0] == 10 || (p[0] == 192 && p[1] == 168) || (p[0] == 172 && p[1] >= 16 && p[1] <= 31);
  }

  static Uri api(String path, [Map<String, String>? query]) =>
      Uri.parse(server).replace(path: path, queryParameters: query);

  /// [quiet]: fetching in the background, not shown to others as online.
  static Uri ws(String token, {bool quiet = false}) {
    final base = Uri.parse(server);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '/v1/ws',
      queryParameters: {'token': token, if (quiet) 'quiet': '1'},
    );
  }
}
