import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n.dart';
import 'updater.dart';

/// Installs [u] on this device. Returns a message when it could not.
Future<String?> install(AppUpdate u, void Function(double) onProgress) async {
  if (Platform.isAndroid && await _fromPlay()) {
    // Installed from Google Play: Play does the update (Play allows nothing else).
    final info = await InAppUpdate.checkForUpdate();
    if (info.updateAvailability != UpdateAvailability.updateAvailable) {
      return tr('Play Store par update abhi nahi aaya. Thori der baad dobara dekhein.', 'The update is not on Google Play yet. Try again later.');
    }
    await InAppUpdate.performImmediateUpdate();
    return null;
  }
  if (Platform.isIOS || Platform.isMacOS) {
    return tr('iPhone par update App Store se hoga.', 'On iPhone, update from the App Store.');
  }
  final url = u.url;
  if (url == null || u.sha256 == null) return tr('Is device ke liye update file nahi mili', 'No update file for this device');
  if (url.scheme != 'https' && url.host != 'localhost' && url.host != '127.0.0.1') {
    return tr('Update sirf mehfooz (https) raste se', 'Updates only over a secure (https) connection');
  }

  final file = await _download(url, u.file!, onProgress);
  final digest = await sha256.bind(file.openRead()).first;
  if (digest.toString().toLowerCase() != u.sha256!.toLowerCase()) {
    await file.delete();
    return tr('Download ki hui file kharab ya badli hui hai, install nahi ki.', 'The downloaded file is damaged or changed, so it was not installed.');
  }

  if (Platform.isAndroid) {
    // Android asks the user to confirm, and checks the APK is signed by us.
    final r = await OpenFilex.open(file.path, type: 'application/vnd.android.package-archive');
    if (r.type != ResultType.done) {
      return tr('Install shuru nahi hua: ${r.message}. Settings mein Naaksu ko "unknown apps install" ki ijazat dein.',
          'Could not start the install: ${r.message}. Allow Naaksu to install unknown apps in Settings.');
    }
    return null;
  }
  if (Platform.isWindows) {
    // The installer closes Naaksu, updates it and opens it again.
    await Process.start(file.path, ['/SILENT', '/NORESTART', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'], mode: ProcessStartMode.detached);
    exit(0);
  }
  return tr('Is device par app ke andar update nahi', 'In-app updates are not available on this device');
}

Future<bool> _fromPlay() async {
  try {
    return (await PackageInfo.fromPlatform()).installerStore == 'com.android.vending';
  } catch (_) {
    return false;
  }
}

Future<File> _download(Uri url, String name, void Function(double) onProgress) async {
  final dir = await getTemporaryDirectory();
  final out = File('${dir.path}${Platform.pathSeparator}$name');
  final client = http.Client();
  try {
    final r = await client.send(http.Request('GET', url));
    if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
    final total = r.contentLength ?? 0;
    final sink = out.openWrite();
    var got = 0;
    await for (final chunk in r.stream) {
      sink.add(chunk);
      got += chunk.length;
      if (total > 0) onProgress(got / total);
    }
    await sink.close();
    return out;
  } finally {
    client.close();
  }
}
