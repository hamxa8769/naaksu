import 'dart:convert';

import 'db.dart';

/// Who may do what in a group: "all" members or only "admins".
class GroupPerms {
  final String edit; // name, description, photo
  final String send; // send messages
  final String add; // add members (and share the invite link)
  final String del; // delete their own messages for everyone
  const GroupPerms({this.edit = 'all', this.send = 'all', this.add = 'all', this.del = 'all'});

  factory GroupPerms.parse(String raw) {
    if (raw.isEmpty) return const GroupPerms();
    try {
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      String v(String k) => j[k] == 'admins' ? 'admins' : 'all';
      return GroupPerms(edit: v('edit'), send: v('send'), add: v('add'), del: v('del'));
    } catch (_) {
      return const GroupPerms();
    }
  }

  String encode() => jsonEncode(toJson());
  Map<String, String> toJson() => {'edit': edit, 'send': send, 'add': add, 'del': del};

  GroupPerms copyWith({String? edit, String? send, String? add, String? del}) =>
      GroupPerms(edit: edit ?? this.edit, send: send ?? this.send, add: add ?? this.add, del: del ?? this.del);
}

extension GroupRules on Group {
  /// Admins; a group from before admins existed has its creator as admin.
  Set<String> get adminIds => admins.isEmpty ? {createdBy} : admins.split(',').where((s) => s.isNotEmpty).toSet();
  bool isAdmin(String userId) => adminIds.contains(userId);
  GroupPerms get rules => GroupPerms.parse(perms);
  bool canEdit(String userId) => rules.edit == 'all' || isAdmin(userId);
  bool canSend(String userId) => rules.send == 'all' || isAdmin(userId);
  bool canAdd(String userId) => rules.add == 'all' || isAdmin(userId);
  bool canDeleteForAll(String userId) => rules.del == 'all' || isAdmin(userId);
}

/// An invite link carries the group, an admin to ask, the secret and the
/// name to show. It is all after "#", so it never reaches a web server.
class GroupInvite {
  final String groupId, adminId, secret, name;
  const GroupInvite(this.groupId, this.adminId, this.secret, this.name);

  String link(String server) {
    final data = base64Url.encode(utf8.encode(jsonEncode({'g': groupId, 'a': adminId, 's': secret, 'n': name}))).replaceAll('=', '');
    return '${server.replaceAll(RegExp(r'/+$'), '')}/join#$data';
  }

  static GroupInvite? parse(String text) {
    final i = text.indexOf('/join#');
    if (i < 0) return null;
    var data = text.substring(i + 6).trim().split(RegExp(r'\s')).first;
    data += '=' * ((4 - data.length % 4) % 4);
    try {
      final j = (jsonDecode(utf8.decode(base64Url.decode(data))) as Map).cast<String, dynamic>();
      final g = j['g'] as String, a = j['a'] as String, s = j['s'] as String;
      if (!g.startsWith('g_') || a.isEmpty || s.length < 16) return null;
      return GroupInvite(g, a, s, (j['n'] ?? 'Group') as String);
    } catch (_) {
      return null;
    }
  }
}
