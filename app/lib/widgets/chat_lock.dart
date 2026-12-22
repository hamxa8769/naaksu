import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

import '../l10n.dart';

/// Locked chats open with the fingerprint, face, or the device's own PIN.
class ChatLock {
  static final _auth = LocalAuthentication();

  /// Whether this device has a screen lock the app can ask for.
  static Future<bool> available() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Asks the user to prove it is them. True when they did.
  static Future<bool> unlock() async {
    try {
      return await _auth.authenticate(localizedReason: tr('Locked chats kholne ke liye', 'To open your locked chats'));
    } catch (e) {
      debugPrint('chat lock: $e');
      return false;
    }
  }
}
