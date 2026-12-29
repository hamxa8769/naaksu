import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pointycastle/export.dart';

import '../config.dart';
import 'api.dart';
import 'db.dart';
import 'media.dart';
import '../l10n.dart';

/// Wrong password, or a file that was damaged or changed (GCM cannot tell
/// the two apart).
class BackupPasswordException implements Exception {
  @override
  String toString() => tr('Password ghalat hai, ya backup kharab ho gaya hai.', 'Wrong password, or the backup is damaged.');
}

/// A key made from the backup password. Kept on this phone (secure storage)
/// so daily backups do not have to ask for the password again.
class BackupKey {
  final Uint8List key, salt;
  const BackupKey(this.key, this.salt);

  /// scrypt (N=2^15, r=8, p=1) makes guessing passwords slow.
  static Future<BackupKey> derive(String password, [Uint8List? salt]) async {
    final s = salt ?? MediaCrypto.randomBytes(16);
    return BackupKey(await compute(_scrypt, (password, s)), s);
  }

  static Uint8List _scrypt((String, Uint8List) a) =>
      (Scrypt()..init(ScryptParameters(1 << 15, 8, 1, 32, a.$2))).process(Uint8List.fromList(utf8.encode(a.$1)));
}

/// The backup file: "NKB1" | salt (16) | nonce (12) | AES-256-GCM of gzipped
/// JSON. The header is authenticated too.
///
/// Inside are chats, messages, contacts, groups, reactions and the call log.
/// NOT inside: encryption keys (a restored phone makes new ones, as after a
/// reinstall), downloaded media files, and messages that were never sent.
class BackupFile {
  static const _magic = [0x4E, 0x4B, 0x42, 0x31]; // NKB1
  static const _header = 4 + 16 + 12;
  static const _tables = ['contacts', 'chats', 'messages', 'groups', 'group_members', 'group_receipts', 'call_log', 'reactions'];

  static Future<Uint8List> create(AppDb db, String userId, BackupKey k) async {
    final tables = <String, Object>{};
    await db.transaction(() async {
      for (final name in _tables) {
        final where = name == 'messages' ? ' WHERE kind <> \'once\' AND NOT (from_me = 1 AND status = ${MsgStatus.pending})' : '';
        final rows = await db.customSelect('SELECT * FROM "$name"$where').get();
        if (rows.isEmpty) continue;
        final cols = rows.first.data.keys.where((c) => c != 'wire' && c != 'wire_kind').toList();
        tables[name] = {
          'c': cols,
          'r': [for (final r in rows) [for (final c in cols) r.data[c]]],
        };
      }
    });
    final json = jsonEncode({'v': 1, 'user': userId, 'at': DateTime.now().millisecondsSinceEpoch, 'tables': tables});
    final zipped = Uint8List.fromList(GZipEncoder().encode(utf8.encode(json)));
    final head = Uint8List.fromList([..._magic, ...k.salt, ...MediaCrypto.randomBytes(12)]);
    return Uint8List.fromList([...head, ..._gcm(true, k.key, head).process(zipped)]);
  }

  static GCMBlockCipher _gcm(bool encrypt, Uint8List key, Uint8List head) => GCMBlockCipher(AESEngine())
    ..init(encrypt, AEADParameters(KeyParameter(key), 128, Uint8List.sublistView(head, 20, _header), head));

  static Uint8List saltOf(Uint8List file) {
    if (file.length < _header + 16 || !listEquals(file.sublist(0, 4), _magic)) {
      throw FormatException(tr('Ye Naaksu ka backup nahi hai.', 'This is not a Naaksu backup.'));
    }
    return file.sublist(4, 20);
  }

  /// Adds what is in the backup to [db] and returns the number of messages.
  /// Rows already on this phone win, so restoring twice is harmless.
  static Future<int> restore(AppDb db, String userId, Uint8List file, BackupKey k) async {
    saltOf(file);
    final Uint8List zipped;
    try {
      final head = Uint8List.sublistView(file, 0, _header);
      zipped = _gcm(false, k.key, head).process(Uint8List.sublistView(file, _header));
    } catch (_) {
      throw BackupPasswordException();
    }
    final j = jsonDecode(utf8.decode(GZipDecoder().decodeBytes(zipped))) as Map<String, dynamic>;
    if (j['v'] != 1) throw FormatException(tr('Ye backup naye version ka hai. Pehle app update karein.', 'This backup is from a newer version. Update the app first.'));
    if (j['user'] != userId) throw FormatException(tr('Ye backup kisi aur account ka hai.', 'This backup belongs to another account.'));
    final tables = j['tables'] as Map<String, dynamic>;
    var messages = 0;
    await db.transaction(() async {
      for (final info in db.allTables) {
        final name = info.actualTableName;
        if (!_tables.contains(name) || tables[name] == null) continue;
        final t = tables[name] as Map<String, dynamic>;
        final cols = (t['c'] as List).cast<String>();
        // Only columns this version of the app knows; the names come from our
        // own schema, never from the file.
        final use = [for (var i = 0; i < cols.length; i++) if (info.columnsByName.containsKey(cols[i])) i];
        if (use.isEmpty) continue;
        final sql = 'INSERT OR IGNORE INTO "$name" (${use.map((i) => '"${cols[i]}"').join(',')}) '
            'VALUES (${List.filled(use.length, '?').join(',')})';
        for (final row in (t['r'] as List).cast<List>()) {
          await db.customStatement(sql, [for (final i in use) row[i]]);
          if (name == 'messages') messages++;
        }
      }
    });
    db.markTablesUpdated(db.allTables);
    return messages;
  }
}

/// Makes, uploads and restores backups for one account.
class BackupService {
  final AppDb db;
  final Api api;
  final String userId;
  BackupService(this.db, this.api, this.userId);

  static const _storage = FlutterSecureStorage();
  static const maxBytes = 16 * 1024 * 1024;
  static bool _running = false;

  String get _p => 'naaksu.${Config.profile}.backup.$userId';

  Future<BackupKey?> savedKey() async {
    final v = await _storage.read(key: '$_p.key');
    if (v == null) return null;
    final parts = v.split('.');
    return BackupKey(base64Decode(parts[0]), base64Decode(parts[1]));
  }

  Future<void> saveKey(BackupKey k) =>
      _storage.write(key: '$_p.key', value: '${base64Encode(k.key)}.${base64Encode(k.salt)}');

  Future<void> forget() async {
    await _storage.delete(key: '$_p.key');
    await _storage.delete(key: '$_p.last');
  }

  Future<void> run(BackupKey k) async {
    if (_running) return;
    _running = true;
    try {
      final file = await BackupFile.create(db, userId, k);
      if (file.length > maxBytes) throw ApiException(413, tr('Backup 16 MB se bara hai. Kuch purani chats mitayein.', 'The backup is over 16 MB. Delete some old chats.'));
      await api.uploadBackup(file);
      await _storage.write(key: '$_p.last', value: '${DateTime.now().millisecondsSinceEpoch}');
    } finally {
      _running = false;
    }
  }

  /// A backup as a file, to keep wherever the person likes.
  Future<Uint8List> makeFile(BackupKey k) => BackupFile.create(db, userId, k);

  Future<int> restoreFile(Uint8List file, String password) async =>
      BackupFile.restore(db, userId, file, await BackupKey.derive(password, BackupFile.saltOf(file)));

  /// Once a day, quietly, if the user turned backups on. A failure is tried
  /// again the next time the app opens.
  Future<void> autoRun() async {
    try {
      final k = await savedKey();
      if (k == null) return;
      final last = int.tryParse(await _storage.read(key: '$_p.last') ?? '') ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 24).inMilliseconds) return;
      await run(k);
    } catch (e) {
      debugPrint('auto backup: $e');
    }
  }

  /// Downloads and restores; keeps the key so daily backups go on.
  Future<int> restore(String password) async {
    final file = await api.downloadBackup();
    final k = await BackupKey.derive(password, BackupFile.saltOf(file));
    final n = await BackupFile.restore(db, userId, file, k);
    await saveKey(k);
    return n;
  }
}
