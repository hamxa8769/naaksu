/// Build-time settings, passed with --dart-define.
///
///   flutter run -d windows --dart-define=SERVER=http://localhost:8080 --dart-define=PROFILE=alice
///
/// PROFILE keeps a separate database and login per name, so two copies of
/// the app on one machine can act as two different users while testing.
/// On the Android emulator the host machine is http://10.0.2.2:8080.
class Config {
  static const server = String.fromEnvironment('SERVER', defaultValue: 'http://localhost:8080');
  static const _profileDefine = String.fromEnvironment('PROFILE', defaultValue: 'default');

  /// On the web, `?profile=bob` in the address bar picks the profile, so two
  /// browser tabs can be two users without separate builds.
  static final String profile = Uri.base.queryParameters['profile'] ?? _profileDefine;

  static Uri api(String path, [Map<String, String>? query]) =>
      Uri.parse(server).replace(path: path, queryParameters: query);

  static Uri ws(String token) {
    final base = Uri.parse(server);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '/v1/ws',
      queryParameters: {'token': token},
    );
  }
}
