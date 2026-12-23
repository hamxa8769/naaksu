import 'dart:async';

import 'package:naaksu/widgets/mascot.dart';

/// Runs before every test file: the mascot stands still, so tests that wait
/// for animations to finish do not wait forever.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  NaaksuGuide.still = true;
  await testMain();
}
