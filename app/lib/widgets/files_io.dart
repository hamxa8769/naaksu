import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';

/// Writes decrypted attachment bytes to the app's own temp folder (so a player
/// or another app can open them) and returns the path. The same file is
/// reused while it exists.
Future<String> tempFileFor(Uint8List bytes, String key, String name) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}${Platform.pathSeparator}naaksu-open');
  await dir.create(recursive: true);
  final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final f = File('${dir.path}${Platform.pathSeparator}${key.hashCode.toUnsigned(32)}-$safe');
  if (!await f.exists() || await f.length() != bytes.length) await f.writeAsBytes(bytes, flush: true);
  return f.path;
}

/// Removes the copy [tempFileFor] made (view once).
Future<void> dropTempFile(String key) async {
  try {
    final dir = Directory('${(await getTemporaryDirectory()).path}${Platform.pathSeparator}naaksu-open');
    if (!await dir.exists()) return;
    final start = '${key.hashCode.toUnsigned(32)}-';
    await for (final f in dir.list()) {
      if (f is File && f.uri.pathSegments.last.startsWith(start)) await f.delete();
    }
  } catch (e) {
    debugPrint('temp file: $e');
  }
}

/// Opens a file with the phone's or computer's own app for it.
/// Returns false if nothing can open it.
Future<bool> openWithSystem(String path) async {
  final r = await OpenFilex.open(path);
  return r.type == ResultType.done;
}

/// Asks where to save, and saves. Returns false if the user cancelled.
Future<bool> saveCopy(Uint8List bytes, String name) async => await FilePicker.saveFile(fileName: name, bytes: bytes) != null;

/// Length and a small JPEG preview of a video file, where the platform can.
Future<(int, Uint8List?)> videoInfo(String path) async {
  var ms = 0;
  Uint8List? thumb;
  try {
    final c = VideoPlayerController.file(File(path));
    await c.initialize();
    ms = c.value.duration.inMilliseconds;
    await c.dispose();
  } catch (e) {
    debugPrint('video length: $e');
  }
  if (Platform.isAndroid || Platform.isIOS || Platform.isWindows) {
    try {
      thumb = await FcNativeVideoThumbnail().saveThumbnailToBytes(srcFile: path, width: 240, height: 240, quality: 45);
    } catch (e) {
      debugPrint('video preview: $e');
    }
  }
  return (ms, thumb);
}

VideoPlayerController videoController(String path) => VideoPlayerController.file(File(path));
