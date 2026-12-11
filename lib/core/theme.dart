import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Brand colours taken from the WYL apps (navy to sky blue).
abstract final class Brand {
  static const navy = Color(0xFF0B2942);
  static const primary = Color(0xFF1D6FA5);
  static const sky = Color(0xFF2F80C9);
  static const success = Color(0xFF269B72);
  static const warning = Color(0xFFEC8D58);
  static const danger = Color(0xFFD9363E);
  static const violet = Color(0xFF7A5AF8);
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B2942), Color(0xFF1D6FA5)],
  );
}

/// Colours that change with the light / dark theme.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.ink,
    required this.muted,
    required this.sidebar,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color ink;
  final Color muted;
  final Color sidebar;

  static const light = AppColors(
    background: Color(0xFFF4F6F9),
    surface: Colors.white,
    surfaceAlt: Color(0xFFF0F3F7),
    border: Color(0xFFE3E8EF),
    ink: Color(0xFF0F1B2D),
    muted: Color(0xFF6B7A90),
    sidebar: Color(0xFF0B2942),
  );

  static const dark = AppColors(
    background: Color(0xFF0B1220),
    surface: Color(0xFF121B2E),
    surfaceAlt: Color(0xFF18233A),
    border: Color(0xFF243250),
    ink: Color(0xFFE8EEF8),
    muted: Color(0xFF8D9BB5),
    sidebar: Color(0xFF08101D),
  );

  @override
  AppColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? ink,
    Color? muted,
    Color? sidebar,
  }) =>
      AppColors(
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceAlt: surfaceAlt ?? this.surfaceAlt,
        border: border ?? this.border,
        ink: ink ?? this.ink,
        muted: muted ?? this.muted,
        sidebar: sidebar ?? this.sidebar,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      border: Color.lerp(border, other.border, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
    );
  }
}

extension ThemeX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = dark ? AppColors.dark : AppColors.light;
  final primary = dark ? const Color(0xFF5AA9E6) : Brand.primary;

  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.primary,
    brightness: brightness,
  ).copyWith(
    primary: primary,
    surface: colors.surface,
    error: Brand.danger,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.background,
    extensions: [colors],
    dividerColor: colors.border,
    splashFactory: InkRipple.splashFactory,
  );

  final textTheme = GoogleFonts.interTextTheme(base.textTheme).apply(
    bodyColor: colors.ink,
    displayColor: colors.ink,
  );

  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: c),
      );

  return base.copyWith(
    textTheme: textTheme,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(colors.border),
      enabledBorder: border(colors.border),
      focusedBorder: border(primary),
      errorBorder: border(Brand.danger),
      focusedErrorBorder: border(Brand.danger),
      hintStyle: TextStyle(color: colors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        side: BorderSide(color: colors.border),
        foregroundColor: colors.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A3A5C) : Brand.navy,
        borderRadius: BorderRadius.circular(6),
      ),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
    ),
  );
}
