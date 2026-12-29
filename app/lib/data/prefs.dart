import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Settings kept on this device (Privacy, Chats, Storage and data, App lock).
class Prefs {
  static const _storage = FlutterSecureStorage();

  /// Blue ticks. Off: others do not see when I read their messages, and I do
  /// not see theirs (groups still get them, as on WhatsApp).
  static final readReceipts = ValueNotifier(true);
  static final recentStickers = ValueNotifier<List<String>>(const []); // newest first
  static final myStickers = ValueNotifier<List<String>>(const []); // made from photos, newest first
  static final keepDeleted = ValueNotifier(false); // what others delete for everyone stays here
  static final deliveryReceipts = ValueNotifier(true); // double ticks

  /// Calls from people I never wrote to do not ring; they stay in the call list.
  static final silenceUnknown = ValueNotifier(false);

  /// Whom I know, for a call that comes while the app is closed.
  static Set<String> _known = {};
  static bool knows(String userId) => _known.contains(userId);
  static Future<void> setKnown(Iterable<String> ids) async {
    final next = ids.toSet();
    if (setEquals(next, _known)) return;
    _known = next;
    await _write('known', next.join(','));
  }

  static Future<void> addKnown(String id) => _known.contains(id) ? Future.value() : setKnown({..._known, id});

  /// Strangers whose chat I said is fine: no more warnings there.
  static final trusted = ValueNotifier<Set<String>>({});
  static Future<void> setTrusted(String id) async {
    trusted.value = {...trusted.value, id};
    await _write('trusted', trusted.value.join(','));
  }

  /// My own chat lists (name -> chat ids), next to "Unread" and "Groups".
  static final chatLists = ValueNotifier<Map<String, List<String>>>({});
  static Future<void> setChatLists(Map<String, List<String>> lists) async {
    chatLists.value = lists;
    await _write('chatLists', jsonEncode(lists));
  }

  /// Who may add me to groups: "all" or "contacts".
  static final groupAdd = ValueNotifier('all');

  /// App lock: -1 off, else seconds in the background before it locks.
  static final appLock = ValueNotifier(-1);

  /// Auto-download per kind: "always", "wifi" or "never".
  static final autoImage = ValueNotifier('always');
  static final autoAudio = ValueNotifier('always');
  static final autoVideo = ValueNotifier('wifi');
  static final autoFile = ValueNotifier('wifi');

  /// Enter sends the message (default on computers).
  static final enterSends = ValueNotifier(_desktop);

  /// Status privacy: "contacts" (everyone I chat with), "except" (all of
  /// them but [statusList]) or "only" (just [statusList]).
  static final statusAudience = ValueNotifier('contacts');
  static final statusList = ValueNotifier<Set<String>>({});

  /// People whose status updates are muted (shown at the bottom, never first).
  static final mutedStatus = ValueNotifier<Set<String>>({});

  /// Magic voice used at the start of every call ("none" = my own voice).
  static final voiceFx = ValueNotifier('none');

  /// Chat text size: 0.9, 1.0, 1.15 or 1.3.
  static final fontScale = ValueNotifier(1.0);

  /// Groups I was added to against my "who can add me" setting: their
  /// messages are dropped.
  static final declinedGroups = ValueNotifier<Set<String>>({});

  /// AI companies the person agreed to (paid agent models), by name.
  static final aiConsent = ValueNotifier<Set<String>>({});

  static Future<void> addAiConsent(String provider) async {
    aiConsent.value = {...aiConsent.value, provider};
    await _write('aiConsent', aiConsent.value.join(','));
  }

  /// Unsent text left in each chat's message box (chat id -> text).
  static final drafts = ValueNotifier<Map<String, String>>({});

  static Future<void> setDraft(String chatId, String text) async {
    final next = {...drafts.value};
    if (text.trim().isEmpty) {
      if (next.remove(chatId) == null) return;
    } else {
      if (next[chatId] == text) return;
      next[chatId] = text;
    }
    drafts.value = next;
    await _write('drafts', jsonEncode(next));
  }

  /// Groups I asked to join with an invite link: their admin may add me
  /// even if "who can add me" is "My contacts".
  static final joiningGroups = ValueNotifier<Set<String>>({});

  /// Computers and browsers (like WhatsApp Web): Enter sends by default.
  static bool get _desktop =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux;

  static const _p = 'naaksu.prefs.';

  static Future<String?> _read(String k) async {
    try {
      return await _storage.read(key: '$_p$k');
    } catch (_) {
      return null;
    }
  }

  /// Saving a setting must never break what it is part of (a missing
  /// keystore, a test without plugins): the value still applies for now.
  static Future<void> _write(String key, String value) async {
    try {
      await _storage.write(key: '$_p$key', value: value);
    } catch (e) {
      debugPrint('prefs: $key not saved: $e');
    }
  }

  static Future<void> load() async {
    readReceipts.value = await _read('readReceipts') != 'off';
    deliveryReceipts.value = await _read('deliveryReceipts') != 'off';
    recentStickers.value = (await _read('recentStickers') ?? '').split(' ').where((e) => e.isNotEmpty).toList();
    myStickers.value = (await _read('myStickers') ?? '').split(' ').where((e) => e.isNotEmpty).toList();
    keepDeleted.value = await _read('keepDeleted') == 'on';
    groupAdd.value = await _read('groupAdd') ?? 'all';
    silenceUnknown.value = await _read('silenceUnknown') == 'on';
    _known = {...(await _read('known') ?? '').split(',').where((e) => e.isNotEmpty)};
    trusted.value = {...(await _read('trusted') ?? '').split(',').where((e) => e.isNotEmpty)};
    try {
      final raw = await _read('chatLists');
      chatLists.value = raw == null ? {} : (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, (v as List).cast<String>()));
    } catch (_) {
      chatLists.value = {};
    }
    appLock.value = int.tryParse(await _read('appLock') ?? '') ?? -1;
    autoImage.value = await _read('autoImage') ?? 'always';
    autoAudio.value = await _read('autoAudio') ?? 'always';
    autoVideo.value = await _read('autoVideo') ?? 'wifi';
    autoFile.value = await _read('autoFile') ?? 'wifi';
    final e = await _read('enterSends');
    enterSends.value = e == null ? _desktop : e == 'on';
    voiceFx.value = await _read('voiceFx') ?? 'none';
    statusAudience.value = await _read('statusAudience') ?? 'contacts';
    Set<String> ids(String? raw) => {if (raw != null && raw.isNotEmpty) ...raw.split(',')};
    statusList.value = ids(await _read('statusList'));
    mutedStatus.value = ids(await _read('mutedStatus'));
    fontScale.value = double.tryParse(await _read('fontScale') ?? '') ?? 1.0;
    try {
      final raw = await _read('drafts');
      drafts.value = raw == null ? {} : (jsonDecode(raw) as Map).cast<String, String>();
    } catch (_) {
      drafts.value = {};
    }
    aiConsent.value = {...(await _read('aiConsent') ?? '').split(',').where((s) => s.isNotEmpty)};
    final d = await _read('declinedGroups');
    declinedGroups.value = {if (d != null && d.isNotEmpty) ...d.split(',')};
    final j = await _read('joiningGroups');
    joiningGroups.value = {if (j != null && j.isNotEmpty) ...j.split(',')};
  }

  static Future<void> setBool(ValueNotifier<bool> n, String key, bool v) async {
    n.value = v;
    await _write(key, v ? 'on' : 'off');
  }

  static Future<void> setString(ValueNotifier<String> n, String key, String v) async {
    n.value = v;
    await _write(key, v);
  }

  static Future<void> setReadReceipts(bool v) => setBool(readReceipts, 'readReceipts', v);
  static Future<void> setDeliveryReceipts(bool v) => setBool(deliveryReceipts, 'deliveryReceipts', v);
  static Future<void> addRecentSticker(String code) async {
    recentStickers.value = [code, ...recentStickers.value.where((e) => e != code)].take(12).toList();
    await _write('recentStickers', recentStickers.value.join(' '));
  }

  static Future<void> setMySticker(String key, {required bool on}) async {
    myStickers.value = [if (on) key, ...myStickers.value.where((e) => e != key)];
    await _write('myStickers', myStickers.value.join(' '));
    if (!on) {
      recentStickers.value = recentStickers.value.where((e) => e != 'p:$key').toList();
      await _write('recentStickers', recentStickers.value.join(' '));
    }
  }

  static Future<void> setKeepDeleted(bool v) => setBool(keepDeleted, 'keepDeleted', v);
  static Future<void> setSilenceUnknown(bool v) => setBool(silenceUnknown, 'silenceUnknown', v);
  static Future<void> setGroupAdd(String v) => setString(groupAdd, 'groupAdd', v);
  static Future<void> setEnterSends(bool v) => setBool(enterSends, 'enterSends', v);

  static Future<void> setAppLock(int seconds) async {
    appLock.value = seconds;
    await _write('appLock', '$seconds');
  }

  static Future<void> setStatusPrivacy(String audience, Set<String> list) async {
    statusAudience.value = audience;
    statusList.value = list;
    await _write('statusAudience', audience);
    await _write('statusList', list.join(','));
  }

  static Future<void> setStatusMuted(String userId, bool muted) async {
    mutedStatus.value = muted ? {...mutedStatus.value, userId} : ({...mutedStatus.value}..remove(userId));
    await _write('mutedStatus', mutedStatus.value.join(','));
  }

  static Future<void> setVoiceFx(String v) => setString(voiceFx, 'voiceFx', v);

  static Future<void> setFontScale(double v) async {
    fontScale.value = v;
    await _write('fontScale', '$v');
  }

  static Future<void> declineGroup(String id) async {
    declinedGroups.value = {...declinedGroups.value, id};
    await _write('declinedGroups', declinedGroups.value.join(','));
  }

  static Future<void> setJoining(String id, bool on) async {
    joiningGroups.value = on ? {...joiningGroups.value, id} : ({...joiningGroups.value}..remove(id));
    await _write('joiningGroups', joiningGroups.value.join(','));
  }

  /// The auto-download notifier for a message kind.
  static ValueNotifier<String> autoFor(String kind) => switch (kind) {
        'image' => autoImage,
        'voice' => autoAudio,
        'video' => autoVideo,
        _ => autoFile,
      };

  static const autoKeys = {'image': 'autoImage', 'voice': 'autoAudio', 'video': 'autoVideo', 'file': 'autoFile'};
}
