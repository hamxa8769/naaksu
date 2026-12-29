import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The app speaks Roman Urdu and English; the user picks.
enum Lang {
  ur('Roman Urdu'),
  en('English');

  final String label;
  const Lang(this.label);
}

/// The text in the chosen language. Both versions sit side by side where they
/// are used, so one cannot be changed without seeing the other.
String tr(String ur, String en) => L10n.lang.value == Lang.en ? en : ur;

class L10n {
  static const _storage = FlutterSecureStorage();
  static const _key = 'naaksu.prefs.lang';

  static final lang = ValueNotifier(guess(PlatformDispatcher.instance.locale));

  /// Until the user picks: Roman Urdu in Pakistan or on an Urdu phone.
  static Lang guess(Locale l) => l.languageCode == 'ur' || l.countryCode == 'PK' ? Lang.ur : Lang.en;

  static Future<void> load() async {
    final saved = await _storage.read(key: _key);
    for (final l in Lang.values) {
      if (l.name == saved) lang.value = l;
    }
  }

  static Future<void> set(Lang l) async {
    lang.value = l;
    _rebuildEverything();
    await _storage.write(key: _key, value: l.name);
  }

  /// Texts are read while building, also inside widgets that would otherwise
  /// not rebuild. Open screens, drafts and scroll positions are kept.
  static void _rebuildEverything() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  // ---- texts that were stored or sent in one language ----

  /// Fixed texts that are saved (in Roman Urdu) in the database or come from the server, as
  /// (Roman Urdu, English). Shown in the language of today, not of then.
  static const _pairs = [
    ('Username 3 se 35 huroof ka ho: a-z, 0-9, _ aur .', 'Use 3 to 35 characters: a-z, 0-9, _ and .'),
    ('Username mein kam az kam ek harf ho', 'A username needs at least one letter'),
    ('Username mein . sirf darmiyan mein aa sakta hai', 'A . can only be inside a username'),
    ('Ye username nahi liya ja sakta', 'This username cannot be used'),
    ('Key 4 se 12 huroof ya hindson ki ho', 'The key must be 4 to 12 letters or digits'),
    ('Ye username kisi aur ka hai', 'Someone else has this username'),
    ('Ye username naaksu par nahi hai', 'Nobody on Naaksu has this username'),
    ('Is username ke liye key bhi chahiye', 'This username also needs its key'),
    ('Key ghalat hai', 'Wrong key'),
    ('🎤 Voice message', '🎤 Voice message'),
    ('⏳ Message ka intezar hai', '⏳ Waiting for this message'),
    ('🚫 Ye message delete kar diya gaya', '🚫 This message was deleted'),
    ('Message ka intezar hai. Thori der mein khud aa jayega.', 'Waiting for this message. It will appear by itself shortly.'),
    (
      'Security code badal gaya. Shayad naya phone ya app dobara install hui. Tasdeeq ke liye naam par tap karein.',
      'The security code changed. They may have a new phone or reinstalled the app. Tap the name to verify.',
    ),
    ('Aap ne group chhor diya', 'You left the group'),
    // server
    ('Account delete nahi ho saka, dobara koshish karein', 'Could not delete the account, please try again'),
    ('Khud ko block nahi kar sakte', 'You cannot block yourself'),
    ('AI agent is server par band hai', 'The AI agent is turned off on this server'),
    ('Agent ki had poori ho gayi, thori der baad koshish karein', 'You have reached the agent limit, please try again later'),
    ('AI agent ki API key server par set nahi', 'The AI agent has no API key on this server'),
    (
      'Smart mode abhi band hai: server ke AI account mein credits khatam hain. Private mode istemal karein.',
      'Smart mode is off for now: the AI account has run out of credit. Please use Private mode.',
    ),
    ('AI par is waqt bohat load hai, thori der baad dobara koshish karein', 'The AI is overloaded right now, please try again in a while'),
    ('AI abhi masroof hai, thori der baad koshish karein', 'The AI is busy, please try again in a while'),
    ('AI ne request qabool nahi ki', 'The AI did not accept the request'),
    ('AI se raabta nahi ho saka', 'Could not reach the AI'),
    ('Phone se sign-in abhi dastyab nahi. Email istemal karein.', 'Signing in by phone is not available yet. Please use email.'),
    ('Is server par email se sign-in set nahi', 'Email sign-in is not set up on this server'),
    ('Thora ruk kar dobara code mangein', 'Please wait a moment before asking for another code'),
    ('Email nahi ja saki, dobara koshish karein', 'Could not send the email, please try again'),
    ('Code ghalat hai ya purana ho gaya', 'Wrong or expired code'),
    ('Naam zaroori hai', 'A name is required'),
    ('Ye email Naaksu par nahi hai', 'This email is not on Naaksu'),
    ('Ye number Naaksu par nahi hai', 'This number is not on Naaksu'),
    ('Backup bohat bara hai (max 16 MB)', 'The backup is too large (max 16 MB)'),
    ('Backup upload nahi ho saka', 'Could not upload the backup'),
    ('Backup save nahi ho saka', 'Could not save the backup'),
    ('Koi backup nahi mila', 'No backup found'),
    ('File bohat bari hai (max 16 MB)', 'File too large (max 16 MB)'),
    ('Upload nahi ho saka', 'Upload failed'),
    ('Bohat zyada koshishein. Thori der baad dobara try karein.', 'Too many attempts. Please try again in a while.'),
    ('Report save nahi ho saka', 'Could not save the report'),
    ('User nahi mila', 'User not found'),
    ('Server mein kuch ghalat ho gaya, dobara koshish karein', 'Something went wrong on the server, please try again'),
    ('Number country code ke saath likhein, jaise +923001234567', 'Include the country code, like +923001234567'),
    ('Email theek nahi', 'That email does not look right'),
    ('Ab sirf admins message bhej sakte hain', 'Only admins can send messages now'),
    ('Ab sab members message bhej sakte hain', 'All members can send messages now'),
    ('Group settings badli gayin', 'Group settings changed'),
    ('Aap ab admin nahi', 'You are no longer an admin'),
  ];

  /// Stored notices that carry a name (always saved in Roman Urdu).
  static final _patterns = [
    (RegExp(r'^(.*) ne is chat mein "sab ke liye mitana" band kiya$'), (List<String> a) => '${_who(a[0])} turned off "delete for everyone" in this chat'),
    (RegExp(r'^(.*) ne is chat mein "sab ke liye mitana" wapas on kiya$'), (List<String> a) => '${_who(a[0])} turned "delete for everyone" back on in this chat'),
    (RegExp(r'^Aap ne group "(.*)" banaya$'), (List<String> a) => 'You created the group "${a[0]}"'),
    (RegExp(r'^(.*) ne aap ko group "(.*)" mein shamil kiya$'), (List<String> a) => '${a[0]} added you to the group "${a[1]}"'),
    (RegExp(r'^Group ka naam "(.*)" ho gaya$'), (List<String> a) => 'The group is now called "${a[0]}"'),
    (RegExp(r'^(.*) ne group chhor diya$'), (List<String> a) => '${a[0]} left the group'),
    (RegExp(r'^(.*) ne aap ko group "(.*)" mein add karna chaha. Aap ki privacy setting ki wajah se aap shamil nahi hue.$'), (List<String> a) => '${a[0]} tried to add you to the group "${a[1]}". You were not added because of your privacy setting.'),
    (RegExp(r'^(.*) ne group video call shuru ki$'), (List<String> a) => '${_who(a[0])} started a group video call'),
    (RegExp(r'^(.*) ne group call shuru ki$'), (List<String> a) => '${_who(a[0])} started a group call'),
    (RegExp(r'^Aap ne group ka naam "(.*)" rakha$'), (List<String> a) => 'You named the group "${a[0]}"'),
    (RegExp(r'^(.*) ne aap ko group se nikal diya$'), (List<String> a) => '${a[0]} removed you from the group'),
    (RegExp(r'^(.*) ne aap ko admin banaya$'), (List<String> a) => '${a[0]} made you a group admin'),
    (RegExp(r'^(.*) ne (.*) ko admin banaya$'), (List<String> a) => '${_who(a[0])} made ${_list(a[1])} a group admin'),
    (RegExp(r'^(.*) ab admin nahi$'), (List<String> a) => '${a[0]} is no longer an admin'),
    (RegExp(r'^(.*) ne (.*) ko add kiya$'), (List<String> a) => '${_who(a[0])} added ${_list(a[1])}'),
    (RegExp(r'^(.*) ne (.*) ko nikal diya$'), (List<String> a) => '${_who(a[0])} removed ${_list(a[1])}'),
    (RegExp(r'^(.*) ne group ki tafseel badli$'), (List<String> a) => '${_who(a[0])} changed the group description'),
    (RegExp(r'^(.*) ne group ki photo badli$'), (List<String> a) => '${_who(a[0])} changed the group photo'),
    (RegExp(r'^(.*) ne group ki photo hata di$'), (List<String> a) => '${_who(a[0])} removed the group photo'),
    (RegExp(r'^(.*) link se group mein aaye$'), (List<String> a) => '${a[0]} joined using the invite link'),
    (RegExp(r'^(.*) ne live typing on ki$'), (List<String> a) => '${_who(a[0])} turned on live typing'),
    (RegExp(r'^(.*) ne advanced chat privacy on ki$'), (List<String> a) => '${_who(a[0])} turned on advanced chat privacy'),
    (RegExp(r'^(.*) ne advanced chat privacy band ki$'), (List<String> a) => '${_who(a[0])} turned off advanced chat privacy'),
    (RegExp(r'^(.*) ne live typing band ki$'), (List<String> a) => '${_who(a[0])} turned off live typing'),
    (RegExp(r'^(.*) ne disappearing messages band kar diye$'), (List<String> a) => '${_who(a[0])} turned off disappearing messages'),
    (RegExp(r'^(.*) ne disappearing messages (.*) ke liye on kiye$'), (List<String> a) => '${_who(a[0])} turned on disappearing messages for ${_span(a[1])}'),
  ];

  static String _who(String w) => w == 'Aap' ? 'You' : w;
  static String _list(String names) => names.split(', ').map((n) => n == 'Aap' ? 'you' : n).join(', ');
  static String _span(String s) => s.replaceAll('ghante', 'hours').replaceAll('din', 'days');

  static final _byText = {
    for (final p in _pairs) ...{p.$1.toLowerCase(): p, p.$2.toLowerCase(): p},
  };

  /// What the server's plain error words mean to a user.
  static const _serverWords = {
    'wrong or expired code': 'Wrong or expired code',
    'user not found': 'User not found',
    'aaj ke muft sawal khatam ho gaye. kal dobara milenge, ya credits se koi aur model chunein.': 'You have used today\'s free questions. More come tomorrow, or choose another model with credits.',
    'aap ke credits khatam ho gaye hain. muft model chunein ya credits barhwayein.': 'You are out of credits. Choose the free model, or have credits added.',
    'yeh ai model abhi band hai. koi aur model chunein.': 'This AI model is off right now. Choose another one.',
    'aaj ke muft sawal khatam ho gaye. kal phir baat karenge!': 'That was today\'s last free question. Let\'s talk again tomorrow!',
    'yeh account band kar diya gaya hai': 'This account has been closed',
    'email sign-in is not set up on this server': 'Email sign-in is not set up on this server',
    'file too large (max 16 mb)': 'File too large (max 16 MB)',
    'upload failed': 'Upload failed',
    'email address sahi nahi': 'That email does not look right',
    'phone must be in international format, e.g. +923001234567': 'Include the country code, like +923001234567',
    'error': 'Something went wrong on the server, please try again',
    'internal error': 'Something went wrong on the server, please try again',
  };

  /// A notice, preview or server message in today's language. Anything
  /// unknown, such as what a person wrote, comes back unchanged.
  static String known(String s) {
    final low = s.toLowerCase();
    final p = _byText[low] ?? _byText[_serverWords[low]?.toLowerCase()];
    if (p != null) return tr(p.$1, p.$2);
    if (lang.value == Lang.en) {
      for (final (ur, build) in _patterns) {
        final m = ur.firstMatch(s);
        if (m != null) return build([for (var i = 1; i <= m.groupCount; i++) m[i]!]);
      }
    }
    return s;
  }
}
