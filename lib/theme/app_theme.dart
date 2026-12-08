import 'package:material_ui/material_ui.dart';

/// Hybrid palette: brand navy headers over either light or dark content.
///
/// The brand colours are fixed, but every neutral colour resolves against the
/// active brightness, so widgets can keep using `AppColors.x` in both themes.
/// The active brightness is set by the app shell (`AppColors.useDark`).
class AppColors {
  const AppColors._();

  // Brand colours, identical in both themes.
  static const Color navy = Color(0xFF0E1E3C);
  static const Color navyDeep = Color(0xFF081426);
  static const Color lightAccent = Color(0xFF3D7BFF);
  static const Color darkAccent = Color(0xFF6FA0FF);

  static const Color lightBackground = Color(0xFFF4F6FB);
  static const Color darkBackground = Color(0xFF0B1017);
  static const Color lightSurface = Colors.white;
  static const Color darkSurface = Color(0xFF141B26);
  static const Color lightDivider = Color(0xFFE4E8F0);
  static const Color darkDivider = Color(0xFF26303F);
  static const Color lightMuted = Color(0xFF667085);
  static const Color darkMuted = Color(0xFF97A3B6);
  static const Color lightInk = Color(0xFF0E1E3C);
  static const Color darkInk = Color(0xFFE8EDF7);
  static const Color lightBullish = Color(0xFF0F8A5F);
  static const Color darkBullish = Color(0xFF3DD68C);
  static const Color lightBullishSoft = Color(0xFFE2F4EC);
  static const Color darkBullishSoft = Color(0xFF10291F);
  static const Color lightBearish = Color(0xFFC0392B);
  static const Color darkBearish = Color(0xFFFF7B72);
  static const Color lightBearishSoft = Color(0xFFFBE7E4);
  static const Color darkBearishSoft = Color(0xFF2C1413);
  static const Color lightWarning = Color(0xFFB9770E);
  static const Color darkWarning = Color(0xFFF0B429);
  static const Color lightWarningSoft = Color(0xFFFDF1DC);
  static const Color darkWarningSoft = Color(0xFF2A2110);

  static bool _dark = false;

  static bool get isDark => _dark;

  /// Points the palette at the brightness currently being displayed.
  static void useDark(bool value) => _dark = value;

  static Color get accent => _dark ? darkAccent : lightAccent;
  static Color get background => _dark ? darkBackground : lightBackground;
  static Color get surface => _dark ? darkSurface : lightSurface;
  static Color get divider => _dark ? darkDivider : lightDivider;
  static Color get muted => _dark ? darkMuted : lightMuted;

  /// Primary text colour (replaces the old navy-for-text usage).
  static Color get ink => _dark ? darkInk : lightInk;

  static Color get bullish => _dark ? darkBullish : lightBullish;
  static Color get bullishSoft => _dark ? darkBullishSoft : lightBullishSoft;
  static Color get bearish => _dark ? darkBearish : lightBearish;
  static Color get bearishSoft => _dark ? darkBearishSoft : lightBearishSoft;
  static Color get warning => _dark ? darkWarning : lightWarning;
  static Color get warningSoft => _dark ? darkWarningSoft : lightWarningSoft;
}

class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    // Resolve the palette for this brightness without leaking the flag.
    final bool previous = AppColors.isDark;
    AppColors.useDark(brightness == Brightness.dark);
    try {
      final ColorScheme scheme = ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        brightness: brightness,
      ).copyWith(
        primary:
            brightness == Brightness.dark ? AppColors.accent : AppColors.navy,
        secondary: AppColors.accent,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
      );

      return ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: scheme,
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),
        cardTheme: CardThemeData(
          color: AppColors.surface,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(16)),
            side: BorderSide(color: AppColors.divider),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.accent.withValues(alpha: 0.14),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (Set<WidgetState> states) => TextStyle(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w600
                  : FontWeight.w500,
              color: states.contains(WidgetState.selected)
                  ? AppColors.ink
                  : AppColors.muted,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (Set<WidgetState> states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? AppColors.accent
                  : AppColors.muted,
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.surface,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: AppColors.divider),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: AppColors.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: AppColors.accent, width: 1.6),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.navy,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            side: BorderSide(color: AppColors.divider),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        dividerTheme: DividerThemeData(
          color: AppColors.divider,
          thickness: 1,
          space: 1,
        ),
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      AppColors.useDark(previous);
    }
  }
}
