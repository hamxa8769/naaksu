import 'package:web/web.dart' as web;

import 'updater.dart';

/// The web app updates by loading the newest version of the page.
Future<String?> install(AppUpdate u, void Function(double) onProgress) async {
  web.window.location.reload();
  return null;
}
