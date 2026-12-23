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
  final String? file; // installer for this platform, served at /downloads/<file>
  final String? sha256;
  const AppUpdate({required this.version, required this.build, required this.min, required this.notes, this.file, this.sha256});

  Uri? get url => file == null ? null : Config.api('/downloads/$file');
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

  /// Asks the server. Null when this is the newest version.
  static Future<AppUpdate?> check() async {
    try {
      final r = await http.get(Config.api('/v1/app/version')).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final u = parse(jsonDecode(r.body) as Map<String, dynamic>, platformName, L10n.lang.value == Lang.en ? 'en' : 'ur');
      final mine = await myBuild();
      final fresh = u != null && u.build > mine && mine > 0 ? u : null;
      available.value = fresh;
      return fresh;
    } catch (e) {
      debugPrint('update check: $e');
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
