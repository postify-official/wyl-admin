import 'package:flutter/material.dart';

/// Semantic colors of the console. Light is derived from the brand navy used
/// in the passenger and driver apps; dark uses the same midnight family.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.ink,
    required this.muted,
    required this.border,
    required this.good,
    required this.goodBg,
    required this.warn,
    required this.warnBg,
    required this.bad,
    required this.badBg,
    required this.info,
    required this.infoBg,
    required this.live,
    required this.sidebar,
    required this.onSidebar,
    required this.onSidebarMuted,
    required this.sidebarActive,
  });

  final Color primary, onPrimary, primarySoft;
  final Color bg, surface, surfaceAlt;
  final Color ink, muted, border;
  final Color good, goodBg, warn, warnBg, bad, badBg, info, infoBg;

  /// Marks anything that is happening right now (online, live).
  final Color live;
  final Color sidebar, onSidebar, onSidebarMuted, sidebarActive;

  static const light = AppColors(
    primary: Color(0xFF123B5D),
    onPrimary: Colors.white,
    primarySoft: Color(0xFFEAF1F8),
    bg: Color(0xFFF4F6FA),
    surface: Colors.white,
    surfaceAlt: Color(0xFFF8FAFC),
    ink: Color(0xFF172B43),
    muted: Color(0xFF6B788B),
    border: Color(0xFFE2E8F0),
    good: Color(0xFF1B7F5C),
    goodBg: Color(0xFFE6F5EE),
    warn: Color(0xFFB36B00),
    warnBg: Color(0xFFFFF3DD),
    bad: Color(0xFFC23B3B),
    badBg: Color(0xFFFDECEC),
    info: Color(0xFF1F5FA6),
    infoBg: Color(0xFFE8F0FA),
    live: Color(0xFF0FA38F),
    sidebar: Color(0xFF0B2942),
    onSidebar: Colors.white,
    onSidebarMuted: Color(0xFF9DB2C7),
    sidebarActive: Color(0xFF1A4A73),
  );

  static const dark = AppColors(
    primary: Color(0xFF4DA2FF),
    onPrimary: Color(0xFF04101F),
    primarySoft: Color(0xFF152B4F),
    bg: Color(0xFF080D18),
    surface: Color(0xFF111A2C),
    surfaceAlt: Color(0xFF152036),
    ink: Color(0xFFF1F5FB),
    muted: Color(0xFF93A2BC),
    border: Color(0xFF22304A),
    good: Color(0xFF4CD0A0),
    goodBg: Color(0xFF0F2D2A),
    warn: Color(0xFFF0B04A),
    warnBg: Color(0xFF30220F),
    bad: Color(0xFFFF7B7B),
    badBg: Color(0xFF301722),
    info: Color(0xFF7DB8FF),
    infoBg: Color(0xFF152B4F),
    live: Color(0xFF2FD6BE),
    sidebar: Color(0xFF0B1424),
    onSidebar: Color(0xFFF1F5FB),
    onSidebarMuted: Color(0xFF7F90AB),
    sidebarActive: Color(0xFF1B2B47),
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      t < 0.5 ? this : (other is AppColors ? other : this);
}

extension ColorTint on Color {
  /// Same color with the given opacity (0..1) without the deprecated
  /// withOpacity / withValues APIs.
  Color tint(double opacity) =>
      withAlpha((opacity * 255).round().clamp(0, 255).toInt());
}
