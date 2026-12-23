import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:intl/intl.dart';

import '../data/db.dart';
import '../theme.dart';
import 'profile_photo.dart';
import '../l10n.dart';

class Avatar extends StatelessWidget {
  final String name;
  final String seed;
  final double size;
  final bool online;
  final bool group;
  final String photo; // profile photo blob id
  const Avatar({
    super.key,
    required this.name,
    required this.seed,
    this.size = 52,
    this.online = false,
    this.group = false,
    this.photo = '',
  });

  @override
  Widget build(BuildContext context) {
    final g = Brand.avatarGradients[seed.hashCode.abs() % Brand.avatarGradients.length];
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty
        ? '?'
        : (parts.length == 1 ? parts[0].characters.first : parts[0].characters.first + parts[1].characters.first)
            .toUpperCase();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            // A rounded square ("squircle") instead of a circle: part of Naaksu's own look.
            borderRadius: BorderRadius.circular(size * 0.36),
            gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          alignment: Alignment.center,
          child: group
              ? Icon(Icons.groups_rounded, color: Colors.white, size: size * 0.55)
              : Text(initials,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
        ),
        if (photo.isNotEmpty)
          FutureBuilder<Uint8List?>(
            future: PhotoCache.load(photo),
            builder: (context, snap) => snap.data == null
                ? const SizedBox.shrink()
                : ClipRRect(
                    borderRadius: BorderRadius.circular(size * 0.36),
                    child: Image.memory(snap.data!, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true),
                  ),
          ),
        if (online)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * 0.28,
              height: size * 0.28,
              decoration: BoxDecoration(
                color: Brand.mint,
                shape: BoxShape.circle,
                border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 2.5),
              ),
            ),
          ),
      ]),
    );
  }
}

class StatusTicks extends StatelessWidget {
  final int status;
  final double size;
  final Color color;
  const StatusTicks({super.key, required this.status, required this.color, this.size = 16});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case MsgStatus.pending:
        return Icon(Icons.schedule_rounded, size: size - 2, color: color);
      case MsgStatus.sent:
        return Icon(Icons.check_rounded, size: size, color: color);
      case MsgStatus.delivered:
        return Icon(Icons.done_all_rounded, size: size, color: color);
      default:
        return Icon(Icons.done_all_rounded, size: size, color: Brand.mint);
    }
  }
}

String chatListTime(int ms) {
  if (ms == 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return DateFormat.jm().format(d);
  if (diff == 1) return tr('Kal', 'Yesterday');
  if (diff < 7) return DateFormat.EEEE().format(d);
  return DateFormat('d/M/yy').format(d);
}

String bubbleTime(int ms) => DateFormat.jm().format(DateTime.fromMillisecondsSinceEpoch(ms));

String dayLabel(DateTime d) {
  final now = DateTime.now();
  final diff = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (diff == 0) return tr('Aaj', 'Today');
  if (diff == 1) return tr('Kal', 'Yesterday');
  if (diff < 7) return DateFormat.EEEE().format(d);
  return DateFormat.yMMMd().format(d);
}

String lastSeenLabel(int ms) {
  if (ms == 0) return ''; // hidden by their privacy, or never seen: show nothing
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final diff = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (diff == 0) return tr('aakhri dafa aaj ${DateFormat.jm().format(d)} par', 'last seen today at ${DateFormat.jm().format(d)}');
  if (diff == 1) return tr('aakhri dafa kal ${DateFormat.jm().format(d)} par', 'last seen yesterday at ${DateFormat.jm().format(d)}');
  return tr('aakhri dafa ${DateFormat.MMMd().format(d)} ko', 'last seen ${DateFormat.MMMd().format(d)}');
}

/// Soft dotted wallpaper behind the chat, drawn once and cached.
class ChatWallpaper extends StatelessWidget {
  final Widget child;
  final Color? color; // a chat's own wallpaper colour; null = the dotted default
  const ChatWallpaper({super.key, required this.child, this.color});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<ChatColors>()!;
    if (color != null) return ColoredBox(color: color!, child: child);
    return CustomPaint(
      painter: _DotsPainter(c.wallpaper, c.wallpaperDots),
      isComplex: true,
      willChange: false,
      child: child,
    );
  }
}

class _DotsPainter extends CustomPainter {
  final Color bg, dot;
  _DotsPainter(this.bg, this.dot);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final p = Paint()..color = dot;
    const step = 22.0;
    for (double y = 0; y < size.height; y += step) {
      final shift = ((y / step).round().isOdd) ? step / 2 : 0.0;
      for (double x = shift; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.6, p);
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.bg != bg || old.dot != dot;
}

/// A friendly empty screen: icon, title, one line of help.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, text;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.text = '', this.action});

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(color: Brand.crimson.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(28)),
            child: Icon(icon, size: 40, color: Brand.crimson),
          ),
          const SizedBox(height: 18),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: hint)),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}
