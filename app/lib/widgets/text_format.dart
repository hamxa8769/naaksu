import 'package:material_ui/material_ui.dart';

/// WhatsApp's way of writing: *bold*, _italic_, ~struck~, `code`, ```code```,
/// and lines beginning with "> ", "- ", "* " or "1. ".
///
/// The marks count only at the edge of a word and around something, so
/// "2*3*4" or "file_name_here" stay as they are.
final _span = RegExp(r'```([\s\S]+?)```|`([^`\n]+)`|(?<![\w*])\*(?!\s)([^*\n]+?)(?<!\s)\*(?![\w*])|(?<!\w)_(?!\s)([^_\n]+?)(?<!\s)_(?!\w)|(?<![\w~])~(?!\s)([^~\n]+?)(?<!\s)~(?![\w~])');
final _link = RegExp(r'https?://\S+');
final _quoteLine = RegExp(r'^> ?(?=\S)', multiLine: true);
final _bulletLine = RegExp(r'^[-*] (?=\S)', multiLine: true);

/// [plain] draws the text inside (mentions and so on).
List<InlineSpan> formatted(String text, List<InlineSpan> Function(String) plain) {
  final lines = text.contains('> ') || text.contains('- ') || text.contains('* ');
  final t = lines ? text.replaceAllMapped(_quoteLine, (_) => '▎ ').replaceAllMapped(_bulletLine, (_) => '•  ') : text;
  return _inline(t, plain);
}

List<InlineSpan> _inline(String t, List<InlineSpan> Function(String) plain) {
  if (!t.contains(RegExp('[*_~`]'))) return plain(t);
  final links = [for (final l in _link.allMatches(t)) (l.start, l.end)];
  final out = <InlineSpan>[];
  var at = 0;
  for (final m in _span.allMatches(t)) {
    if (links.any((l) => m.start >= l.$1 && m.start < l.$2)) continue; // an address with _ in it
    if (m.start > at) out.addAll(plain(t.substring(at, m.start)));
    final code = m[1] ?? m[2];
    out.add(code != null
        ? TextSpan(text: code, style: const TextStyle(fontFamily: 'monospace', fontFamilyFallback: ['Consolas', 'Courier New'], backgroundColor: Color(0x22808080)))
        : TextSpan(
            children: _inline(m[3] ?? m[4] ?? m[5]!, plain),
            style: m[3] != null
                ? const TextStyle(fontWeight: FontWeight.w700)
                : m[4] != null
                    ? const TextStyle(fontStyle: FontStyle.italic)
                    : const TextStyle(decoration: TextDecoration.lineThrough),
          ));
    at = m.end;
  }
  if (at < t.length) out.addAll(plain(t.substring(at)));
  return out;
}
