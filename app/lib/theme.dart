import 'package:material_ui/material_ui.dart';

/// Naaksu's look: hooded-figure logo, charcoal and crimson, mint "read" ticks.
class Brand {
  static const crimson = Color(0xFFE63946);
  static const crimsonDark = Color(0xFFC92A37);
  static const charcoal = Color(0xFF1A1B24);
  static const mint = Color(0xFF19C39C);

  static const bgLight = Color(0xFFF6F4F5);
  static const bgDark = Color(0xFF0E0F14);
  static const surfaceDark = Color(0xFF171A23);

  static const outLight = Color(0xFFFFE1E4);
  static const outDark = Color(0xFF5B1D26);
  static const inLight = Colors.white;
  static const inDark = Color(0xFF20232F);

  static const avatarGradients = <List<Color>>[
    [Color(0xFFE63946), Color(0xFFFF8A93)],
    [Color(0xFF19C39C), Color(0xFF5EEAD4)],
    [Color(0xFFFF6B8B), Color(0xFFFFA3B5)],
    [Color(0xFFFF9F43), Color(0xFFFFD08A)],
    [Color(0xFF3B82F6), Color(0xFF93C5FD)],
    [Color(0xFFE056FD), Color(0xFFF0A6FF)],
  ];
}

class ChatColors extends ThemeExtension<ChatColors> {
  final Color outgoing, incoming, outgoingText, incomingText, meta, wallpaper, wallpaperDots, inputBar;
  const ChatColors({
    required this.outgoing,
    required this.incoming,
    required this.outgoingText,
    required this.incomingText,
    required this.meta,
    required this.wallpaper,
    required this.wallpaperDots,
    required this.inputBar,
  });

  static const light = ChatColors(
    outgoing: Brand.outLight,
    incoming: Brand.inLight,
    outgoingText: Color(0xFF2A0F13),
    incomingText: Color(0xFF1B1B1F),
    meta: Color(0xFF7A7690),
    wallpaper: Color(0xFFF3F1F2),
    wallpaperDots: Color(0x12E63946),
    inputBar: Colors.white,
  );

  static const dark = ChatColors(
    outgoing: Brand.outDark,
    incoming: Brand.inDark,
    outgoingText: Color(0xFFFFEEF0),
    incomingText: Color(0xFFE8E8EE),
    meta: Color(0xFF9A97AE),
    wallpaper: Color(0xFF0C0E14),
    wallpaperDots: Color(0x0FFFFFFF),
    inputBar: Color(0xFF1C1F2A),
  );

  @override
  ChatColors copyWith() => this;

  @override
  ChatColors lerp(ChatColors? other, double t) => t < 0.5 ? this : (other ?? this);
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.crimson,
    brightness: b,
    primary: dark ? const Color(0xFFFF6B76) : Brand.crimson,
    surface: dark ? Brand.surfaceDark : Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? Brand.bgDark : Brand.bgLight,
    extensions: [dark ? ChatColors.dark : ChatColors.light],
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? Brand.bgDark : Brand.bgLight,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: dark ? Colors.white : const Color(0xFF16131F),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Brand.crimson,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? Brand.surfaceDark : Colors.white,
      indicatorColor: Brand.crimson.withValues(alpha: 0.16),
      surfaceTintColor: Colors.transparent,
      height: 68,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1C1F2A) : Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
