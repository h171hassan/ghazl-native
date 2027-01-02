import 'package:flutter/material.dart';

/// ألوان وهوية التطبيق: كروت بيضاء بحواف دائرية، أيقونات في مربعات ملوّنة، وخط عربي واضح.
class GhazlTheme {
  // ألوان أساسية ثابتة (بتستخدمها الشاشات القديمة)
  static const navy = Color(0xFF1B4F9C);
  static const navy2 = Color(0xFF2B6CB0);
  static const bg = Color(0xFFF4F6FB);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF0F1E33);
  static const muted = Color(0xFF7A8CA3);
  static const line = Color(0xFFE8EEF7);
  static const danger = Color(0xFFB42318);
  static const tile = Color(0xFFEAF1FC);

  static const double radius = 20;

  static const Map<String, Color> accents = {
    'blue': Color(0xFF1B4F9C),
    'teal': Color(0xFF0F766E),
    'indigo': Color(0xFF4338CA),
    'green': Color(0xFF15803D),
    'maroon': Color(0xFF7F1D1D),
  };

  static ThemeData light({Color accent = const Color(0xFF1B4F9C)}) =>
      _build(Brightness.light, accent);

  static ThemeData dark({Color accent = const Color(0xFF1B4F9C)}) =>
      _build(Brightness.dark, accent);

  static ThemeData _build(Brightness b, Color accent) {
    final isDark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: b).copyWith(
      primary: accent,
      surface: isDark ? const Color(0xFF16233A) : surface,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Tajawal');
    final cardColor = isDark ? const Color(0xFF16233A) : surface;
    final cardLine = isDark ? const Color(0xFF223350) : line;
    return base.copyWith(
      scaffoldBackgroundColor: isDark ? const Color(0xFF0B1420) : bg,
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? const Color(0xFF0B1420) : bg,
        foregroundColor: isDark ? Colors.white : ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: isDark ? Colors.white : ink,
          fontFamily: 'Tajawal',
        ),
        iconTheme: IconThemeData(color: isDark ? Colors.white : ink, size: 22),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: BorderSide(color: cardLine)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        height: 64,
        indicatorColor: accent.withValues(alpha: isDark ? 0.28 : 0.12),
        labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, fontFamily: 'Tajawal')),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 22,
              color: states.contains(WidgetState.selected) ? accent : (isDark ? Colors.white70 : muted),
            )),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, fontFamily: 'Tajawal'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? Colors.white : ink,
          side: BorderSide(color: cardLine),
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, fontFamily: 'Tajawal'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'Tajawal'),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF16233A) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: TextStyle(fontSize: 12.5, color: isDark ? Colors.white54 : muted, fontFamily: 'Tajawal'),
        labelStyle: TextStyle(fontSize: 12.5, color: isDark ? Colors.white70 : muted, fontFamily: 'Tajawal'),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: cardLine)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: cardLine)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: accent, width: 1.4)),
      ),
      dividerTheme: DividerThemeData(color: cardLine, space: 1, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: isDark ? const Color(0xFF223350) : ink,
      ),
      textTheme: base.textTheme
          .apply(bodyColor: isDark ? Colors.white : ink, displayColor: isDark ? Colors.white : ink, fontFamily: 'Tajawal')
          .copyWith(
            titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: isDark ? Colors.white : ink),
            titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: isDark ? Colors.white : ink),
            bodyMedium: TextStyle(fontSize: 13, height: 1.5, color: isDark ? Colors.white : ink),
            bodySmall: TextStyle(fontSize: 11.5, color: isDark ? Colors.white60 : muted),
          ),
    );
  }
}
