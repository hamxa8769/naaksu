import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/updater.dart';

void main() {
  final latest = {
    'version': '1.0.1',
    'build': 2,
    'min': 1,
    'notes': {'ur': 'Naye features', 'en': 'New features'},
    'files': {'android': 'Naaksu-1.0.1.apk', 'windows': 'Naaksu-Setup-1.0.1.exe'},
    'sha256': {'android': 'aa', 'windows': 'bb'},
  };

  test('the server says which file and notes this device gets', () {
    final a = Updater.parse(latest, 'android', 'ur')!;
    expect((a.version, a.build, a.min, a.notes, a.file, a.sha256), ('1.0.1', 2, 1, 'Naye features', 'Naaksu-1.0.1.apk', 'aa'));
    expect(a.url.toString(), endsWith('/downloads/Naaksu-1.0.1.apk'));
    final w = Updater.parse(latest, 'windows', 'en')!;
    expect((w.file, w.notes), ('Naaksu-Setup-1.0.1.exe', 'New features'));
    expect(Updater.parse(latest, 'ios', 'en')!.file, isNull, reason: 'no installer for iPhone');
  });

  test('nothing published means no update', () {
    expect(Updater.parse({'build': 0}, 'android', 'en'), isNull);
  });
}
