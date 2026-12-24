/// Browsers do not let a page look around the network.
Future<List<String>> privateAddresses() async => const [];
Future<bool> answers(String host, int port, Duration wait) async => false;
