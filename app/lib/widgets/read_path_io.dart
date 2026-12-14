import 'dart:io';
import 'dart:typed_data';

/// Reads a finished recording (a file path on desktop and mobile).
Future<Uint8List> readRecording(String path) async {
  final f = File(path);
  final bytes = await f.readAsBytes();
  try {
    await f.delete(); // the encrypted copy in the app database is what we keep
  } catch (_) {}
  return bytes;
}
