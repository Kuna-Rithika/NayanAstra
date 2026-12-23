import 'package:flutter/material.dart';

/// Centralized 8-point design tokens for the NavAstra Android design system.
///
/// Palette direction: calm deep obsidian-navy surfaces inspired by modern
/// night-mode navigation tools — minimizing glare for low-vision users while
/// preserving WCAG AAA contrast on critical guidance cues.
class NavAstraTokens {
  const NavAstraTokens._();

  // --- Brand & Neutral Surfaces (layered elevation without heavy borders) ---
  static const Color canvas = Color(0xFF070C14);
  static const Color surfaceBase = Color(0xFF0E1624);
  static const Color surfaceElevated = Color(0xFF152033);
  static const Color surfaceHigh = Color(0xFF1C2A40);
  static const Color surfaceTonal = Color(0xFF102438);
  static const Color outlineSubtle = Color(0xFF26364F);
  static const Color outlineStrong = Color(0xFF3E5476);

  // --- Brand Accents ---
  static const Color brandPrimary = Color(0xFF38BDF8); // Electric Sky Cyan
  static const Color brandPrimarySoft = Color(0xFF0C3554);
  static const Color brandSecondary = Color(0xFF22D3EE); // Intelligent Cyan
  static const Color onBrand = Color(0xFF031525);

  // --- Semantic Feedback Colors ---
  static const Color success = Color(0xFF34D399);
  static const Color successSurface = Color(0xFF073123);
  static const Color warning = Color(0xFFFBBF24);
  static const Color warningSurface = Color(0xFF362605);
  static const Color critical = Color(0xFFEF4444);
  static const Color criticalBright = Color(0xFFFCA5A5);
  static const Color criticalSurface = Color(0xFF450A0A);
  static const Color info = Color(0xFF60A5FA);

  // --- Typography Ink ---
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFFB8C7DC);
  static const Color textMuted = Color(0xFF889BB6);

  // --- 8-Point Spacing System ---
  static const double space2 = 2;
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space20 = 20;
  static const double space24 = 24;
  static const double space32 = 32;

  // --- Corner Radii ---
  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 20;
  static const double radiusXl = 24;
  static const double radiusPill = 999;

  // --- Touch Targets (Android accessibility >= 48dp; primary >= 60dp) ---
  static const double touchMin = 48;
  static const double buttonSecondaryHeight = 56;
  static const double buttonPrimaryHeight = 64;

  // --- Animation Durations (crisp, never delaying safety cues) ---
  static const Duration animFast = Duration(milliseconds: 160);
  static const Duration animMedium = Duration(milliseconds: 240);
}
