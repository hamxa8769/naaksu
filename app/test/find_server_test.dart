// Needs a dev server on this computer's WiFi address:
//   flutter test test/find_server_test.dart --dart-define=LAN_PORT=8080
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/config.dart';
import 'package:naaksu/data/api.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/e2e.dart';
import 'package:naaksu/data/find_server.dart';
import 'package:naaksu/data/sync.dart';

const port = int.fromEnvironment('LAN_PORT');

void main() {
  test('finds the server on the WiFi and follows it to a new address', () async {
    if (port == 0) return markTestSkipped('no LAN_PORT');
    FlutterSecureStorage.setMockInitialValues({});
    final w = Stopwatch()..start();
    final found = await FindServer.scan(port: port);
    expect(found, isNotEmpty);
    expect(w.elapsed.inSeconds, lessThan(12));
    final real = found.first;

    await Config.setServer(real);
    final api = Api();
    final phone = '+92399${DateTime.now().millisecondsSinceEpoch % 10000000}'.padRight(13, '0');
    final otp = await api.requestOtp(phone);
    final (token, user, _) = await api.verify(phone, otp.devCode!, name: 'Ali');
    api.token = token;
    expect(await FindServer.isOurs(real, token), true);
    expect(await FindServer.isOurs(real, 'another login'), false);

    // The WiFi changed: the saved address leads nowhere.
    await Config.setServer('${real.substring(0, real.lastIndexOf('.'))}.254:$port');
    final db = AppDb.forTesting(NativeDatabase.memory());
    final sync = SyncEngine(db: db, api: api, e2e: E2E(db, api), myId: user.id, token: token)..start();
    final follower = ServerFollower(sync)..start();
    for (var i = 0; i < 600 && !sync.isOnline; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect((sync.isOnline, Config.server), (true, real));
    follower.stop();
    await sync.stop();
    await db.close();
  }, timeout: const Timeout(Duration(minutes: 2)));
}
