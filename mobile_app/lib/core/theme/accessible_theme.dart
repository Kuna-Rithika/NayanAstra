import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';

/// Material 3 dark theme tailored for NavAstra's accessibility-first Android identity.
///
/// Preserves existing static color constants so existing widgets remain compatible
/// while routing every surface, typography role, and component through
/// [NavAstraTokens].
class AccessibleTheme {
  const AccessibleTheme._();

  static const Color background = NavAstraTokens.canvas;
  static const Color surface = NavAstraTokens.surfaceBase;
  static const Color surfaceBorder = NavAstraTokens.outlineSubtle;
  static const Color primary = NavAstraTokens.brandPrimary;
  static const Color onPrimary = NavAstraTokens.onBrand;
  static const Color textPrimary = NavAstraTokens.textPrimary;
  static const Color textSecondary = NavAstraTokens.textSecondary;
  static const Color danger = NavAstraTokens.critical;
  static const Color success = NavAstraTokens.success;
  static const Color warning = NavAstraTokens.warning;

  static ThemeData buildDarkTheme() {
    const colorScheme = ColorScheme.dark(
      primary: NavAstraTokens.brandPrimary,
      onPrimary: NavAstraTokens.onBrand,
      primaryContainer: NavAstraTokens.brandPrimarySoft,
      onPrimaryContainer: NavAstraTokens.textPrimary,
      secondary: NavAstraTokens.brandSecondary,
      onSecondary: NavAstraTokens.onBrand,
      secondaryContainer: NavAstraTokens.surfaceHigh,
      onSecondaryContainer: NavAstraTokens.textPrimary,
      tertiary: NavAstraTokens.success,
      onTertiary: Color(0xFF042117),
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      surface: NavAstraTokens.surfaceBase,
      onSurface: NavAstraTokens.textPrimary,
      surfaceContainerLowest: NavAstraTokens.canvas,
      surfaceContainerLow: NavAstraTokens.surfaceBase,
      surfaceContainer: NavAstraTokens.surfaceElevated,
      surfaceContainerHigh: NavAstraTokens.surfaceHigh,
      outline: NavAstraTokens.outlineStrong,
      outlineVariant: NavAstraTokens.outlineSubtle,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: NavAstraTokens.canvas,
      canvasColor: NavAstraTokens.canvas,
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: NavAstraTokens.canvas,
        surfaceTintColor: Colors.transparent,
        foregroundColor: NavAstraTokens.textPrimary,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: TextStyle(
          color: NavAstraTokens.textPrimary,
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: NavAstraTokens.surfaceBase,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusLg),
          side: const BorderSide(
            color: NavAstraTokens.outlineSubtle,
            width: 1,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: NavAstraTokens.outlineSubtle,
        thickness: 1,
        space: 1,
      ),
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w800,
          color: NavAstraTokens.textPrimary,
          letterSpacing: -0.5,
          height: 1.1,
        ),
        headlineMedium: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: NavAstraTokens.textPrimary,
          letterSpacing: -0.3,
          height: 1.2,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: NavAstraTokens.textPrimary,
          letterSpacing: -0.2,
          height: 1.25,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: NavAstraTokens.textPrimary,
          height: 1.35,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.45,
          color: NavAstraTokens.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.45,
          color: NavAstraTokens.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
          color: NavAstraTokens.textPrimary,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: NavAstraTokens.textSecondary,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(
            double.infinity,
            NavAstraTokens.buttonPrimaryHeight,
          ),
          elevation: 0,
          backgroundColor: NavAstraTokens.brandPrimary,
          foregroundColor: NavAstraTokens.onBrand,
          disabledBackgroundColor: NavAstraTokens.surfaceHigh,
          disabledForegroundColor: NavAstraTokens.textMuted,
          textStyle: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(
            double.infinity,
            NavAstraTokens.buttonSecondaryHeight,
          ),
          backgroundColor: NavAstraTokens.surfaceElevated,
          foregroundColor: NavAstraTokens.textPrimary,
          disabledForegroundColor: NavAstraTokens.textMuted,
          side: const BorderSide(
            color: NavAstraTokens.outlineStrong,
            width: 1,
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return NavAstraTokens.onBrand;
          }
          return NavAstraTokens.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return NavAstraTokens.brandPrimary;
          }
          return NavAstraTokens.surfaceHigh;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return NavAstraTokens.outlineStrong;
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: NavAstraTokens.surfaceElevated,
        selectedColor: NavAstraTokens.brandPrimarySoft,
        side: const BorderSide(color: NavAstraTokens.outlineSubtle, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusSm),
        ),
        labelStyle: const TextStyle(
          color: NavAstraTokens.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: NavAstraTokens.surfaceElevated,
        labelStyle: const TextStyle(
          color: NavAstraTokens.textSecondary,
          fontSize: 15,
        ),
        hintStyle: const TextStyle(color: NavAstraTokens.textMuted),
        prefixIconColor: NavAstraTokens.textSecondary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: NavAstraTokens.space16,
          vertical: NavAstraTokens.space16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          borderSide: const BorderSide(
            color: NavAstraTokens.outlineSubtle,
            width: 1,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          borderSide: const BorderSide(
            color: NavAstraTokens.outlineSubtle,
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          borderSide: const BorderSide(
            color: NavAstraTokens.brandPrimary,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          borderSide: const BorderSide(
            color: Color(0xFFF87171),
            width: 1.5,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          borderSide: const BorderSide(
            color: Color(0xFFF87171),
            width: 2,
          ),
        ),
        errorStyle: const TextStyle(
          color: NavAstraTokens.criticalBright,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: NavAstraTokens.surfaceHigh,
        contentTextStyle: const TextStyle(
          color: NavAstraTokens.textPrimary,
          fontSize: 15,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusSm),
          side: const BorderSide(color: NavAstraTokens.outlineStrong),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(
          horizontal: NavAstraTokens.space16,
          vertical: NavAstraTokens.space4,
        ),
        iconColor: NavAstraTokens.brandPrimary,
        textColor: NavAstraTokens.textPrimary,
      ),
    );
  }
}
