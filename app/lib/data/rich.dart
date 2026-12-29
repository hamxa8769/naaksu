import 'dart:async';
import 'dart:convert';

import 'media.dart';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Message kinds beyond text and media, and what they carry. Their bodies
/// are JSON, end-to-end encrypted like any message.

/// A finished call, as a line in the chat.
class CallNote {
  final bool video;
  final String result; // answered | missed | declined | failed
  final int seconds;
  const CallNote({required this.video, required this.result, this.seconds = 0});

  String encode() => jsonEncode({'v': video, 'r': result, 's': seconds});
  static CallNote? tryParse(String s) {
    try {
      final j = jsonDecode(s) as Map;
      return CallNote(video: j['v'] == true, result: j['r'] as String, seconds: (j['s'] ?? 0) as int);
    } catch (_) {
      return null;
    }
  }

  bool missed(bool outgoing) => !outgoing && result != 'answered' && result != 'declined';

  /// "Voice call", "Missed video call": the same words in both languages.
  String title(bool outgoing) => missed(outgoing) ? 'Missed ${video ? 'video' : 'voice'} call' : (video ? 'Video call' : 'Voice call');
}

/// A place: {lat, lng, name}.
class Place {
  final double lat, lng;
  final String name;
  const Place(this.lat, this.lng, [this.name = '']);

  String encode() => jsonEncode({'lat': lat, 'lng': lng, if (name.isNotEmpty) 'name': name});

  static Place? tryParse(String body) {
    try {
      final j = (jsonDecode(body) as Map).cast<String, dynamic>();
      final lat = (j['lat'] as num).toDouble(), lng = (j['lng'] as num).toDouble();
      if (lat.abs() > 90 || lng.abs() > 180) return null;
      return Place(lat, lng, ((j['name'] ?? '') as String).characters200);
    } catch (_) {
      return null;
    }
  }

  /// Opens in the phone's map app (or Google Maps in a browser).
  Uri get mapUrl => Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
}

/// A shared Naaksu contact: {id, name, handle}.
class SharedContact {
  final String id, name, handle;
  const SharedContact(this.id, this.name, this.handle);

  String encode() => jsonEncode({'id': id, 'name': name, 'handle': handle});

  static SharedContact? tryParse(String body) {
    try {
      final j = (jsonDecode(body) as Map).cast<String, dynamic>();
      final id = j['id'] as String;
      if (id.isEmpty || id.length > 64) return null;
      return SharedContact(id, ((j['name'] ?? '') as String).characters200, ((j['handle'] ?? '') as String).characters200);
    } catch (_) {
      return null;
    }
  }
}

/// A poll: {q, options, multi}.
class Poll {
  final String question;
  final List<String> options;
  final bool multi; // several answers allowed
  final int endsAt; // ms; 0 = open for good
  final bool secret; // only how many voted for what, not who
  const Poll(this.question, this.options, {this.multi = false, this.endsAt = 0, this.secret = false});

  bool over([int? now]) => endsAt > 0 && (now ?? DateTime.now().millisecondsSinceEpoch) >= endsAt;

  String encode() => jsonEncode({'q': question, 'options': options, 'multi': multi, if (endsAt > 0) 'end': endsAt, if (secret) 'secret': true});

  static Poll? tryParse(String body) {
    try {
      final j = (jsonDecode(body) as Map).cast<String, dynamic>();
      final opts = [for (final o in (j['options'] as List).take(12)) (o as String).characters200];
      if (opts.length < 2) return null;
      return Poll(((j['q'] ?? '') as String).characters200, opts,
          multi: j['multi'] == true, endsAt: j['end'] is int ? j['end'] as int : 0, secret: j['secret'] == true);
    } catch (_) {
      return null;
    }
  }
}

/// An event: {n, d, p, at}. Answers travel as votes: [going], [maybe], [no],
/// and [plusOne] next to going.
class ChatEvent {
  static const going = 0, maybe = 1, no = 2, plusOne = 3, answers = 4;
  final String name, details, place;
  final int at; // ms
  const ChatEvent(this.name, this.at, {this.details = '', this.place = ''});

  String encode() => jsonEncode({'n': name, 'at': at, if (details.isNotEmpty) 'd': details, if (place.isNotEmpty) 'p': place});

  static ChatEvent? tryParse(String body) {
    try {
      final j = (jsonDecode(body) as Map).cast<String, dynamic>();
      final name = (j['n'] as String).characters200;
      return name.isEmpty ? null : ChatEvent(name, j['at'] as int, details: ((j['d'] ?? '') as String).characters200, place: ((j['p'] ?? '') as String).characters200);
    } catch (_) {
      return null;
    }
  }
}

/// How many answers a poll or event has, null for any other message.
int? answersOf(String kind, String body) => switch (kind) {
      'poll' => Poll.tryParse(body)?.options.length,
      'event' => ChatEvent.tryParse(body) == null ? null : ChatEvent.answers,
      _ => null,
    };

/// A sticker: a big emoji {e}, or an image (a MediaRef body with "sticker": true).
class Sticker {
  final String emoji;
  final MediaRef? photo; // made from a photo; [emoji] is what older apps show
  final String? naaksu; // one of Naaksu's own ("love"); [emoji] is what older apps show
  final String? text; // words as a sticker, in colour number [color]
  final int color;
  const Sticker(this.emoji, [this.naaksu])
      : photo = null,
        text = null,
        color = 0;
  const Sticker.ofPhoto(MediaRef this.photo)
      : emoji = '🖼️',
        naaksu = null,
        text = null,
        color = 0;
  const Sticker.ofText(String this.text, this.color)
      : emoji = '💬',
        naaksu = null,
        photo = null;
  static const maxText = 60;
  Sticker.ofNaaksu(String id) : this(naaksuPack[id]!, id);
  String encode() => photo?.encode() ?? jsonEncode({'e': emoji, 'n': ?naaksu, 't': ?text, if (text != null) 'c': color});

  /// Naaksu's stickers and emoji, each with the plain emoji it stands for.
  static const naaksuPack = {
    'salam': '👋', 'love': '❤️', 'laugh': '😂', 'sad': '😢', 'angry': '😡', 'shock': '😮', //
    'yes': '👍', 'no': '🙅', 'party': '🎉', 'sleep': '😴', 'attack': '⚔️', 'run': '🏃',
  };

  /// As a reaction, they are written "n:love".
  static String? naaksuId(String emoji) => emoji.startsWith('n:') && naaksuPack.containsKey(emoji.substring(2)) ? emoji.substring(2) : null;
  static Sticker? tryParse(String body) {
    try {
      final j = (jsonDecode(body) as Map).cast<String, dynamic>();
      if (j['blob'] != null || j['local'] != null) {
        final p = MediaRef.tryParse(body);
        return p == null ? null : Sticker.ofPhoto(p);
      }
      if (j['t'] case final String t when t.trim().isNotEmpty && t.length <= maxText) return Sticker.ofText(t, j['c'] is int ? j['c'] as int : 0);
      final e = j['e'];
      final n = j['n'];
      return e is String && e.isNotEmpty && e.length <= 16 ? Sticker(e, naaksuPack.containsKey(n) ? n as String : null) : null;
    } catch (_) {
      return null;
    }
  }

  static const packs = {
    'Mazay': ['😂', '🤣', '😅', '😜', '🤪', '😎', '🥳', '🤩', '😇', '🤭', '🙈', '🤡'],
    'Pyar': ['❤️', '😍', '🥰', '😘', '💕', '💖', '🌹', '🤗', '💐', '😻', '💌', '🫶'],
    'Jazbaat': ['😢', '😭', '😡', '🤯', '😱', '🥺', '😴', '🤔', '😬', '🙄', '😤', '🥹'],
    'Rozana': ['👍', '🙏', '👏', '💪', '🔥', '✅', '🎉', '☕', '🍕', '🌙', '⭐', '💯'],
  };
}

/// A link preview, made on the sender's phone before sending (so the person
/// who receives it never visits the site just by getting the message).
class LinkPreview {
  final String url, title, description, image; // image: small base64 JPEG/PNG, or ''
  const LinkPreview(this.url, this.title, this.description, [this.image = '']);

  String encode() => jsonEncode({'u': url, 't': title, 'd': description, if (image.isNotEmpty) 'i': image});
  Map<String, String> toWire() => {'u': url, 't': title, 'd': description, if (image.isNotEmpty) 'i': image};

  static LinkPreview? tryParse(String raw) {
    if (raw.isEmpty) return null;
    try {
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return fromWire(j);
    } catch (_) {
      return null;
    }
  }

  static LinkPreview? fromWire(Object? o) {
    if (o is! Map) return null;
    final u = o['u'], t = o['t'], d = o['d'], i = o['i'];
    if (u is! String || !u.startsWith('http') || u.length > 2000 || t is! String) return null;
    final img = i is String && i.length <= 120000 ? i : '';
    return LinkPreview(u, t.characters200, d is String ? d.characters200 : '', img);
  }

  static final urlRe = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

  /// Reads the page's title, description and picture (3 seconds at most).
  static Future<LinkPreview?> fetch(String text) async {
    if (kIsWeb) return null; // browsers block reading other sites
    final m = urlRe.firstMatch(text);
    if (m == null) return null;
    final url = m[0]!.replaceAll(RegExp(r'[.,!?)\]]+$'), '');
    try {
      final r = await http.get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0 (compatible; NaaksuLinkPreview)'}).timeout(const Duration(seconds: 3));
      if (r.statusCode != 200 || !(r.headers['content-type'] ?? '').contains('html')) return null;
      final html = utf8.decode(r.bodyBytes.length > 300000 ? r.bodyBytes.sublist(0, 300000) : r.bodyBytes, allowMalformed: true);
      String? meta(String name) {
        final re = RegExp('<meta[^>]+(?:property|name)=["\']$name["\'][^>]*content=["\']([^"\']*)["\']', caseSensitive: false);
        final re2 = RegExp('<meta[^>]+content=["\']([^"\']*)["\'][^>]*(?:property|name)=["\']$name["\']', caseSensitive: false);
        return (re.firstMatch(html) ?? re2.firstMatch(html))?.group(1);
      }

      final title = _unescape(meta('og:title') ?? RegExp(r'<title[^>]*>([^<]*)</title>', caseSensitive: false).firstMatch(html)?.group(1) ?? '').trim();
      if (title.isEmpty) return null;
      final desc = _unescape(meta('og:description') ?? meta('description') ?? '').trim();
      var image = '';
      final img = meta('og:image');
      if (img != null && img.isNotEmpty) {
        try {
          final iu = Uri.parse(url).resolve(img);
          final ir = await http.get(iu).timeout(const Duration(seconds: 3));
          final type = ir.headers['content-type'] ?? '';
          if (ir.statusCode == 200 && (type.contains('jpeg') || type.contains('png') || type.contains('webp')) && ir.bodyBytes.length <= 80000) {
            image = base64Encode(ir.bodyBytes);
          }
        } catch (_) {}
      }
      return LinkPreview(url, title.characters200, desc.characters200, image);
    } catch (_) {
      return null;
    }
  }

  static String _unescape(String s) =>
      s.replaceAll('&amp;', '&').replaceAll('&quot;', '"').replaceAll('&#39;', "'").replaceAll('&lt;', '<').replaceAll('&gt;', '>');
}

extension _Clip on String {
  String get characters200 => length > 200 ? substring(0, 200) : this;
}

// The analyzer does not know these Unicode classes; Dart does (see buddy_test).
// ignore: valid_regexps
final _emojiParts = RegExp(r'(\p{Extended_Pictographic}|\p{Emoji_Modifier}|\u200D|\uFE0F|\p{Regional_Indicator}|\s)', unicode: true);
// ignore: valid_regexps
final _emojiUnits = RegExp(r'\p{Extended_Pictographic}|\p{Regional_Indicator}{2}', unicode: true);

/// One to three emoji and nothing else: shown big in a chat.
bool emojiOnly(String s) {
  final t = s.trim();
  if (t.isEmpty || t.length > 24 || t.replaceAll(_emojiParts, '').isNotEmpty) return false;
  final n = _emojiUnits.allMatches(t).length;
  return n >= 1 && n <= 3;
}
