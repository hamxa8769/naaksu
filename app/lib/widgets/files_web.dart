import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:video_player/video_player.dart';

// The browser build: no file system. Files are downloaded instead of opened.

Future<String> tempFileFor(Uint8List bytes, String key, String name) async => '';

Future<void> dropTempFile(String key) async {}

Future<bool> openWithSystem(String path) async => false;

Future<bool> saveCopy(Uint8List bytes, String name) async =>
    await FilePicker.saveFile(fileName: name, bytes: bytes) != null;

Future<(int, Uint8List?)> videoInfo(String path) async => (0, null);

VideoPlayerController videoController(String path) => VideoPlayerController.networkUrl(Uri.parse(path));
