import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

export 'app_colors.dart';

/// Builds the light and dark [ThemeData]. Typeface: IBM Plex Sans, chosen for
/// its clear numerals (fares, counts and times are the content of this app).
abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light, AppColors.light);
  static ThemeData dark() => _build(Brightness.dark, AppColors.dark);

  static ThemeData _build(Brightness brightness, AppColors c) {
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    final text = GoogleFonts.ibmPlexSansTextTheme(base.textTheme)
        .apply(bodyColor: c.ink, displayColor: c.ink);

    return base.copyWith(
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.surface,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.primary,
        onPrimary: c.onPrimary,
        secondary: c.primary,
        onSecondary: c.onPrimary,
        error: c.bad,
        onError: Colors.white,
        surface: c.surface,
        onSurface: c.ink,
      ),
      textTheme: text,
      primaryTextTheme: text,
      extensions: <ThemeExtension<dynamic>>[c],
      dividerColor: c.border,
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: c.ink, size: 20),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.ink,
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: TextStyle(color: c.bg, fontSize: 12),
        waitDuration: const Duration(milliseconds: 400),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink,
        contentTextStyle: TextStyle(color: c.bg, fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(c.muted.tint(0.4)),
        radius: const Radius.circular(8),
      ),
    );
  }
}

extension AppThemeX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Page title.
  TextStyle get tsH1 => tt.headlineSmall!.copyWith(
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
    color: c.ink,
  );

  /// Section title.
  TextStyle get tsH2 => tt.titleMedium!.copyWith(
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: c.ink,
  );

  TextStyle get tsBody => tt.bodyMedium!.copyWith(color: c.ink, fontSize: 13.5);
  TextStyle get tsBodyStrong => tsBody.copyWith(fontWeight: FontWeight.w600);

  /// Secondary text.
  TextStyle get tsSmall =>
      tt.bodySmall!.copyWith(color: c.muted, fontSize: 12.5, height: 1.4);

  /// Table header and field labels.
  TextStyle get tsLabel => tt.labelMedium!.copyWith(
    color: c.muted,
    fontWeight: FontWeight.w500,
    fontSize: 12,
  );

  /// Large numbers. Tabular figures keep digits aligned.
  TextStyle get tsFigure => tt.headlineMedium!.copyWith(
    fontWeight: FontWeight.w600,
    letterSpacing: -0.8,
    color: c.ink,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  TextStyle get tsNum =>
      tsBody.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

/// Breakpoints shared by the layouts.
abstract final class Breakpoints {
  static const compact = 720.0;
  static const wide = 1100.0;
}
