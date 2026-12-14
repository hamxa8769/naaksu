import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Reads a finished recording (a blob: URL in the browser).
Future<Uint8List> readRecording(String path) async => (await http.get(Uri.parse(path))).bodyBytes;
