import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../config.dart';
import '../l10n.dart';
import 'updater_io.dart' if (dart.library.js_interop) 'updater_web.dart' as platform;

/// A newer version the server offers.
class AppUpdate {
  final String version;
  final int build, min;
  final String notes;
  final String? file; // installer for this platform
  final String? sha256;
  final Uri? source; // where the file is; null = our server's /downloads/<file>
  const AppUpdate({required this.version, required this.build, required this.min, required this.notes, this.file, this.sha256, this.source});

  Uri? get url => file == null ? null : (source ?? Config.api('/downloads/$file'));

  AppUpdate withSource(Uri? u) => AppUpdate(version: version, build: build, min: min, notes: notes, file: file, sha256: sha256, source: u);
}

/// In-app updates: the server says what the newest version is; the app
/// shows what is new and installs it. Android from Google Play uses Play's
/// own update; a downloaded APK or the Windows installer is fetched from our
/// server, checked against its SHA-256, and opened.
class Updater {
  static final available = ValueNotifier<AppUpdate?>(null);
  static final progress = ValueNotifier<double?>(null); // 0..1 while downloading
  static Timer? _timer;
  static int? _myBuild;

  static String get platformName => switch (defaultTargetPlatform) {
        _ when kIsWeb => 'web',
        TargetPlatform.android => 'android',
        TargetPlatform.windows => 'windows',
        TargetPlatform.iOS => 'ios',
        TargetPlatform.macOS => 'macos',
        _ => 'linux',
      };

  static Future<int> myBuild() async {
    if (_myBuild != null) return _myBuild!;
    try {
      _myBuild = int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;
    } catch (_) {
      _myBuild = 0;
    }
    return _myBuild!;
  }

  static Future<String> myVersion() async {
    try {
      final p = await PackageInfo.fromPlatform();
      return '${p.version} (${p.buildNumber})';
    } catch (_) {
      return '';
    }
  }

  /// Checks now, then twice a day while the app runs.
  static void start() {
    _timer?.cancel();
    Timer(const Duration(seconds: 6), check);
    _timer = Timer.periodic(const Duration(hours: 12), (_) => check());
  }

  /// Releases are also published on GitHub (the public repository), so the
  /// app finds updates even while no Naaksu server is online.
  static const repo = String.fromEnvironment('UPDATE_REPO', defaultValue: 'hamxa8769/naaksu');

  static String get _lang => L10n.lang.value == Lang.en ? 'en' : 'ur';

  /// Asks our server and GitHub. Null when this is the newest version.
  static Future<AppUpdate?> check() async {
    final found = (await Future.wait([_fromServer(), _fromGitHub()])).whereType<AppUpdate>().toList()
      ..sort((a, b) => b.build.compareTo(a.build));
    final mine = await myBuild();
    final fresh = found.isNotEmpty && found.first.build > mine && mine > 0 ? found.first : null;
    available.value = fresh;
    return fresh;
  }

  static Future<AppUpdate?> _fromServer() async {
    try {
      final r = await http.get(Config.api('/v1/app/version')).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      return parse(jsonDecode(r.body) as Map<String, dynamic>, platformName, _lang);
    } catch (e) {
      debugPrint('update check (server): $e');
      return null;
    }
  }

  /// The newest GitHub release: its latest.json says the version, notes and
  /// checksums; its assets are the installers.
  static Future<AppUpdate?> _fromGitHub() async {
    if (repo.isEmpty) return null;
    try {
      final r = await http.get(Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
          headers: {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final assets = {
        for (final a in ((jsonDecode(r.body) as Map)['assets'] as List? ?? const []).cast<Map>())
          a['name'] as String: a['browser_download_url'] as String,
      };
      final meta = assets['latest.json'];
      if (meta == null) return null;
      final m = await http.get(Uri.parse(meta)).timeout(const Duration(seconds: 15));
      if (m.statusCode != 200) return null;
      final u = parse(jsonDecode(utf8.decode(m.bodyBytes).replaceFirst('\uFEFF', '')) as Map<String, dynamic>, platformName, _lang);
      final link = u?.file == null ? null : assets[u!.file];
      return link == null ? null : u!.withSource(Uri.parse(link));
    } catch (e) {
      debugPrint('update check (GitHub): $e');
      return null;
    }
  }

  static AppUpdate? parse(Map<String, dynamic> j, String platform, String lang) {
    final build = (j['build'] ?? 0) as int;
    if (build <= 0) return null;
    final notes = (j['notes'] as Map?)?.cast<String, dynamic>() ?? const {};
    final file = (j['files'] as Map?)?[platform] as String?;
    final sha = (j['sha256'] as Map?)?[platform] as String?;
    return AppUpdate(
      version: (j['version'] ?? '') as String,
      build: build,
      min: (j['min'] ?? 0) as int,
      notes: (notes[lang] ?? notes['en'] ?? notes['ur'] ?? '') as String,
      file: file,
      sha256: sha,
    );
  }

  /// This build is too old to keep working: the update cannot be skipped.
  static Future<bool> forced(AppUpdate u) async => (await myBuild()) < u.min;

  /// Downloads and installs. Returns a message if it could not.
  static Future<String?> install(AppUpdate u) async {
    try {
      return await platform.install(u, (p) => progress.value = p);
    } catch (e) {
      return tr('Update nahi ho saka: $e', 'Could not update: $e');
    } finally {
      progress.value = null;
    }
  }
}
