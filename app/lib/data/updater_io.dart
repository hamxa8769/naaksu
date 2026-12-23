import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n.dart';
import 'updater.dart';

/// Can this device fetch the installer itself (a downloaded APK, Windows)?
/// Google Play, iPhone and Mac update through their stores.
Future<bool> canDownload() async {
  if (Platform.isIOS || Platform.isMacOS) return false;
  if (Platform.isAndroid && await _fromPlay()) return false;
  return Platform.isAndroid || Platform.isWindows;
}

/// Downloads [u]'s installer and checks its SHA-256. Returns the file's path,
/// or throws a message the user can read. A file already downloaded and
/// checked is used again.
Future<String> download(AppUpdate u, void Function(double) onProgress) async {
  final url = u.url;
  if (url == null || u.sha256 == null) throw tr('Is device ke liye update file nahi mili', 'No update file for this device');
  if (url.scheme != 'https' && url.host != 'localhost' && url.host != '127.0.0.1') {
    throw tr('Update sirf mehfooz (https) raste se', 'Updates only over a secure (https) connection');
  }
  final dir = await getTemporaryDirectory();
  final out = File('${dir.path}${Platform.pathSeparator}${u.file!.replaceAll(RegExp(r'[\\/]'), '_')}');
  if (await out.exists() && await _matches(out, u.sha256!)) return out.path;

  final part = File('${out.path}.part');
  final client = http.Client();
  try {
    final r = await client.send(http.Request('GET', url));
    if (r.statusCode != 200) throw tr('Download nahi hua (HTTP ${r.statusCode})', 'Download failed (HTTP ${r.statusCode})');
    final total = r.contentLength ?? 0;
    final sink = part.openWrite();
    var got = 0;
    try {
      await for (final chunk in r.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress(got / total);
      }
    } finally {
      await sink.close();
    }
  } finally {
    client.close();
  }
  if (!await _matches(part, u.sha256!)) {
    await part.delete();
    throw tr('Download ki hui file kharab ya badli hui hai, install nahi ki.', 'The downloaded file is damaged or changed, so it was not installed.');
  }
  if (await out.exists()) await out.delete();
  await part.rename(out.path);
  return out.path;
}

Future<bool> _matches(File f, String sha) async =>
    (await sha256.bind(f.openRead()).first).toString().toLowerCase() == sha.toLowerCase();

/// Installs a file [download] returned. Returns a message when it could not.
Future<String?> apply(String path) async {
  if (Platform.isAndroid) {
    // Android asks the user to confirm, and checks the APK is signed by us.
    final r = await OpenFilex.open(path, type: 'application/vnd.android.package-archive');
    if (r.type != ResultType.done) {
      return tr('Install shuru nahi hua: ${r.message}. Settings mein Naaksu ko "unknown apps install" ki ijazat dein.',
          'Could not start the install: ${r.message}. Allow Naaksu to install unknown apps in Settings.');
    }
    return null;
  }
  if (Platform.isWindows) {
    // The installer closes Naaksu, updates it and opens it again.
    await Process.start(path, ['/SILENT', '/NORESTART', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'], mode: ProcessStartMode.detached);
    exit(0);
  }
  return tr('Is device par app ke andar update nahi', 'In-app updates are not available on this device');
}

/// Google Play, iPhone and Mac: the store does the update.
Future<String?> storeUpdate() async {
  if (Platform.isAndroid && await _fromPlay()) {
    final info = await InAppUpdate.checkForUpdate();
    if (info.updateAvailability != UpdateAvailability.updateAvailable) {
      return tr('Play Store par update abhi nahi aaya. Thori der baad dobara dekhein.', 'The update is not on Google Play yet. Try again later.');
    }
    await InAppUpdate.performImmediateUpdate();
    return null;
  }
  return tr('iPhone par update App Store se hoga.', 'On iPhone, update from the App Store.');
}

Future<bool> _fromPlay() async {
  try {
    return (await PackageInfo.fromPlatform()).installerStore == 'com.android.vending';
  } catch (_) {
    return false;
  }
}
