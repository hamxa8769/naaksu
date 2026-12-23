import 'package:web/web.dart' as web;

import 'updater.dart';

/// The web app updates by loading the newest version of the page.
Future<bool> canDownload() async => false;
Future<String> download(AppUpdate u, void Function(double) onProgress) async => throw UnsupportedError('web');
Future<String?> apply(String path) async => null;
Future<String?> storeUpdate() async {
  web.window.location.reload();
  return null;
}
