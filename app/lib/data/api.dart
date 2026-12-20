import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../calls/ringer.dart' show RingCall;
import '../config.dart';
import 'e2e.dart' show KeyServer, KeyStatus;
import 'media.dart' show BlobServer;
import '../l10n.dart';

class ApiException implements Exception {
  final int status;
  final String message;
  ApiException(this.status, this.message);
  @override
  String toString() => message;
}

class RemoteUser {
  final String id, phone, email, name, about, photo;
  final int lastSeen;
  RemoteUser(this.id, this.phone, this.name, this.lastSeen, {this.email = '', this.about = '', this.photo = ''});
  factory RemoteUser.fromJson(Map<String, dynamic> j) => RemoteUser(
        j['id'] as String,
        (j['phone'] ?? '') as String,
        (j['name'] ?? '') as String,
        (j['lastSeen'] ?? 0) as int,
        email: (j['email'] ?? '') as String,
        about: (j['about'] ?? '') as String,
        photo: (j['photo'] ?? '') as String,
      );

  /// How to show who this is when there is no name: phone, else email.
  String get handle => phone.isNotEmpty ? phone : email;
}

/// A phone number or an email address (whatever the user signs in with).
class Handle {
  final String value;
  const Handle(this.value);
  bool get isEmail => value.contains('@');
  Map<String, String> get json => {isEmail ? 'email' : 'phone': value.trim()};
}

class OtpRequest {
  final String handle; // normalised phone or email
  final String? devCode; // only filled by a server running in dev mode
  final int resendIn; // seconds before a new code may be asked for
  OtpRequest(this.handle, this.devCode, this.resendIn);
}

class Api implements KeyServer, BlobServer {
  final http.Client _http;
  String? token;
  Api([http.Client? client]) : _http = client ?? http.Client();

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<Map<String, dynamic>> _send(Future<http.Response> req, {Duration timeout = const Duration(seconds: 15)}) async {
    final http.Response r;
    try {
      r = await req.timeout(timeout);
    } catch (_) {
      throw ApiException(0, tr('Server tak nahi pohanch sakay. Internet ya server check karein.', 'Cannot reach the server. Check your internet or the server.'));
    }
    final body = r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body) as Map<String, dynamic>;
    if (r.statusCode >= 400) {
      throw ApiException(r.statusCode, L10n.known((body['error'] ?? 'Error ${r.statusCode}') as String));
    }
    return body;
  }

  /// Which sign-in ways this server can send codes to. Both, if it cannot say.
  Future<({bool phone, bool email})> signInMethods() async {
    try {
      final j = await _send(_http.get(Config.api('/v1/auth/methods')));
      return (phone: j['phone'] != false, email: j['email'] != false);
    } catch (_) {
      return (phone: true, email: true);
    }
  }

  /// [handle] is a phone number (+92...) or an email address.
  Future<OtpRequest> requestOtp(String handle) async {
    final j = await _send(_http.post(Config.api('/v1/auth/request-otp'), headers: _headers, body: jsonEncode(Handle(handle).json)));
    return OtpRequest((j['phone'] ?? j['email']) as String, j['devCode'] as String?, (j['resendIn'] ?? 30) as int);
  }

  /// Returns the session token, the account, and whether it was just created.
  Future<(String, RemoteUser, bool)> verify(String handle, String code, {String name = ''}) async {
    final j = await _send(_http.post(Config.api('/v1/auth/verify'),
        headers: _headers, body: jsonEncode({...Handle(handle).json, 'code': code, 'name': name})));
    return (j['token'] as String, RemoteUser.fromJson(j['user'] as Map<String, dynamic>), j['isNew'] == true);
  }

  /// Registers this device for push notifications.
  Future<void> registerPush(String token, {String platform = 'android'}) async {
    await _send(_http.put(Config.api('/v1/push'), headers: _headers, body: jsonEncode({'token': token, 'platform': platform})));
  }

  Future<void> unregisterPush(String token) async {
    await _send(_http.delete(Config.api('/v1/push'), headers: _headers, body: jsonEncode({'token': token})));
  }

  /// Who is calling this account right now (or just was), after a call push.
  Future<({RingCall call, bool ended})?> ringing() async {
    try {
      final j = await _send(_http.get(Config.api('/v1/calls/ringing'), headers: _headers));
      return (
        call: RingCall(
          id: j['call'] as String,
          peerId: j['from'] as String,
          name: (j['name'] ?? '') as String,
          video: j['video'] == true,
        ),
        ended: j['ended'] == true,
      );
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  /// Refuses a call without opening the encrypted session with the caller.
  Future<void> declineCall(String id) async {
    await _send(_http.post(Config.api('/v1/calls/${Uri.encodeComponent(id)}/decline'), headers: _headers));
  }

  /// Reports abuse. [messages] are the last few messages of the chat, sent
  /// only when the user agreed to include them.
  Future<void> report(String userId, String reason,
      {String note = '', List<Map<String, Object>> messages = const [], bool block = false}) async {
    await _send(_http.post(Config.api('/v1/reports'),
        headers: _headers,
        body: jsonEncode({'userId': userId, 'reason': reason, 'note': note, 'messages': messages, 'block': block})));
  }

  /// Deletes the account and everything the server holds about it.
  Future<void> deleteAccount() async {
    await _send(_http.delete(Config.api('/v1/me'), headers: _headers, body: jsonEncode({'confirm': 'DELETE'})));
  }

  /// Ids of the people this account has blocked.
  Future<Set<String>> blocked() async {
    final j = await _send(_http.get(Config.api('/v1/blocks'), headers: _headers));
    return {...(j['blocked'] as List? ?? const []).cast<String>()};
  }

  Future<void> setBlocked(String userId, bool blocked) async {
    final url = Config.api('/v1/blocks/${Uri.encodeComponent(userId)}');
    await _send(blocked ? _http.put(url, headers: _headers) : _http.delete(url, headers: _headers));
  }

  Future<RemoteUser> updateProfile({required String name, String about = '', String photo = ''}) async =>
      RemoteUser.fromJson(await _send(_http.put(Config.api('/v1/me'),
          headers: _headers, body: jsonEncode({'name': name, 'about': about, 'photo': photo}))));

  Future<RemoteUser> me() async => RemoteUser.fromJson(await _send(_http.get(Config.api('/v1/me'), headers: _headers)));

  Future<RemoteUser> lookup(String handle) async =>
      RemoteUser.fromJson(await _send(_http.get(Config.api('/v1/users/lookup', Handle(handle).json), headers: _headers)));

  Future<RemoteUser> user(String id) async =>
      RemoteUser.fromJson(await _send(_http.get(Config.api('/v1/users/$id'), headers: _headers)));

  // ---- encrypted attachments ----

  @override
  Future<String> uploadBlob(Uint8List bytes) async {
    final j = await _send(_http.post(Config.api('/v1/blobs'), headers: _headersNoJson, body: bytes),
        timeout: const Duration(minutes: 3));
    return j['id'] as String;
  }

  @override
  Future<Uint8List> downloadBlob(String id) async {
    final http.Response r;
    try {
      r = await _http.get(Config.api('/v1/blobs/$id'), headers: _headersNoJson).timeout(const Duration(seconds: 60));
    } catch (_) {
      throw ApiException(0, tr('Download nahi ho saka. Internet check karein.', 'Could not download. Check your internet.'));
    }
    if (r.statusCode != 200) throw ApiException(r.statusCode, tr('File ab server par nahi (30 din baad mit jati hai).', 'The file is no longer on the server (files are deleted after 30 days).'));
    return r.bodyBytes;
  }

  // ---- encrypted chat backup ----

  /// When the backup was made and its size, or null if there is none.
  Future<({DateTime at, int size})?> backupInfo() async {
    try {
      final j = await _send(_http.get(Config.api('/v1/backup/info'), headers: _headers));
      return (at: DateTime.fromMillisecondsSinceEpoch(j['updatedAt'] as int), size: j['size'] as int);
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<void> uploadBackup(Uint8List bytes) async {
    await _send(_http.put(Config.api('/v1/backup'), headers: _headersNoJson, body: bytes),
        timeout: const Duration(minutes: 5));
  }

  Future<Uint8List> downloadBackup() async {
    final http.Response r;
    try {
      r = await _http.get(Config.api('/v1/backup'), headers: _headersNoJson).timeout(const Duration(minutes: 5));
    } catch (_) {
      throw ApiException(0, tr('Backup download nahi ho saka. Internet check karein.', 'Could not download the backup. Check your internet.'));
    }
    if (r.statusCode != 200) throw ApiException(r.statusCode, tr('Backup nahi mila.', 'Backup not found.'));
    return r.bodyBytes;
  }

  Future<void> deleteBackup() async {
    await _send(_http.delete(Config.api('/v1/backup'), headers: _headers));
  }

  Map<String, String>? get _headersNoJson => token == null ? null : {'Authorization': 'Bearer $token'};

  // ---- AI agent (smart mode) ----

  /// Which online AI smart mode uses (e.g. "Google Gemini"), or null if the
  /// server has it switched off or cannot be reached.
  Future<String?> agentName() async {
    try {
      final r = await _http.get(Config.api('/v1/agent/info'), headers: _headers).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final b = jsonDecode(r.body) as Map<String, dynamic>;
      final name = b['name'] as String? ?? '';
      return b['enabled'] == true && name.isNotEmpty ? name : null;
    } catch (_) {
      return null;
    }
  }

  /// One step of the agent: sends the conversation, returns the model's reply
  /// (role, content blocks, stop_reason) in the server's common format.
  Future<Map<String, dynamic>> agentStep(List<Map<String, dynamic>> messages) async {
    final http.Response r;
    try {
      r = await _http
          .post(Config.api('/v1/agent/step'), headers: _headers, body: jsonEncode({'messages': messages}))
          .timeout(const Duration(minutes: 3));
    } catch (_) {
      throw ApiException(0, tr('Server tak nahi pohanch sakay. Internet check karein.', 'Cannot reach the server. Check your internet.'));
    }
    final body = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (r.statusCode >= 400) throw ApiException(r.statusCode, L10n.known((body['error'] ?? 'Error ${r.statusCode}') as String));
    return body;
  }

  // ---- public key directory (end-to-end encryption) ----

  @override
  Future<void> uploadKeys(Map<String, dynamic> keys) async {
    await _send(_http.put(Config.api('/v1/keys'), headers: _headers, body: jsonEncode(keys)));
  }

  @override
  Future<KeyStatus> keyStatus() async {
    final j = await _send(_http.get(Config.api('/v1/keys'), headers: _headers));
    final ik = (j['identityKey'] ?? '') as String;
    return KeyStatus(ik.isEmpty ? null : ik, (j['preKeys'] ?? 0) as int);
  }

  @override
  Future<Map<String, dynamic>> fetchBundle(String userId) =>
      _send(_http.get(Config.api('/v1/keys/$userId'), headers: _headers));
}
