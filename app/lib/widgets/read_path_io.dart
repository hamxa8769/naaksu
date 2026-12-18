import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Where a new recording goes: the app's private temp folder. A bare file name
/// would point at "/" on Android, which is read-only.
Future<String> newRecordingPath() async =>
    '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}.m4a';

/// Reads a finished recording (a file path on desktop and mobile).
Future<Uint8List> readRecording(String path) async {
  final f = File(path);
  final bytes = await f.readAsBytes();
  try {
    await f.delete(); // the encrypted copy in the app database is what we keep
  } catch (_) {}
  return bytes;
}
