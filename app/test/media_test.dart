import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/data/db.dart';
import 'package:naaksu/data/media.dart';

class FakeBlobs implements BlobServer {
  final store = <String, Uint8List>{};
  @override
  Future<String> uploadBlob(Uint8List bytes) async {
    final id = 'b${store.length}';
    store[id] = bytes;
    return id;
  }

  @override
  Future<Uint8List> downloadBlob(String id) async => store[id]!;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  test('AES-GCM round trip, wrong key and tampering fail', () {
    final plain = Uint8List.fromList(List.generate(5000, (i) => i % 251));
    final (blob, key) = MediaCrypto.encrypt(plain);
    expect(blob.length, 12 + plain.length + 16);
    expect(MediaCrypto.decrypt(blob, key), plain);
    expect(() => MediaCrypto.decrypt(blob, MediaCrypto.randomBytes(32)), throwsA(anything));
    blob[40] ^= 1;
    expect(() => MediaCrypto.decrypt(blob, key), throwsA(anything));
  });

  test('upload, then another phone downloads and decrypts', () async {
    final server = FakeBlobs();
    final a = AppDb.forTesting(NativeDatabase.memory());
    final b = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(() async {
      await a.close();
      await b.close();
    });
    final sender = MediaStore(a, server);
    final receiver = MediaStore(b, server);
    final audio = Uint8List.fromList(List.generate(3000, (i) => i % 7));

    final local = await sender.keepLocal(audio, 'audio/webm');
    final ref = MediaRef(local: local, mime: 'audio/webm', size: audio.length, durationMs: 1000);
    expect(await sender.bytes(ref), audio);

    final up = await sender.upload(ref);
    expect(up.uploaded, isTrue);
    expect(server.store.values.single, isNot(audio));

    final wire = MediaRef.tryParse(up.encode(forWire: true))!;
    expect(wire.local, isNull);
    expect(await receiver.bytes(wire), audio);
  });
}
