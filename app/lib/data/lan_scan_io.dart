import 'dart:io';

/// This device's addresses on private networks (WiFi, hotspot, cable).
Future<List<String>> privateAddresses() async => [
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
        for (final a in i.addresses)
          if (!a.isLoopback && !a.isLinkLocal) a.address,
    ];

/// Does anything answer at [host]:[port]?
Future<bool> answers(String host, int port, Duration wait) async {
  try {
    (await Socket.connect(host, port, timeout: wait)).destroy();
    return true;
  } catch (_) {
    return false;
  }
}
