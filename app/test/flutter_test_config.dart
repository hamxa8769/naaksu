import 'dart:async';

import 'package:naaksu/data/find_server.dart';
import 'package:naaksu/data/sounds.dart';
import 'package:naaksu/widgets/mascot.dart';

/// Runs before every test file: the mascot stands still, so tests that wait
/// for animations to finish do not wait forever.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  NaaksuGuide.still = true;
  FindServer.canScan = false;
  Sounds.probe = (_) {};
  await testMain();
}
