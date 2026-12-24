// The real app, signed in by itself as a test user. Built only by the Android
// emulator test (closed_app_call_test.dart), against a server in dev mode.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:naaksu/data/api.dart';
import 'package:naaksu/data/session.dart';
import 'package:naaksu/main.dart' as app;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (await SessionStore.load() == null) {
    const phone = '+923009990001';
    final api = Api();
    final otp = await api.requestOtp(phone);
    final (token, user, _) = await api.verify(phone, otp.devCode!, name: 'Bob');
    await SessionStore.save(token: token, user: user);
    // Loads the AI magic voice once; the test looks for its line in the log.
    await const MethodChannel('naaksu/media').invokeMethod<bool>('voiceFx', 'woman_ai');
  }
  app.main();
}
