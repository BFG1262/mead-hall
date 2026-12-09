import 'package:flutter/material.dart';

/// Runitek colours: black, red and white.
class RK {
  static const black = Color(0xFF0A0A0C);
  static const coal = Color(0xFF141417);
  static const panel = Color(0xFF1B1B20);
  static const panelHigh = Color(0xFF24242B);
  static const red = Color(0xFFD4111E);
  static const redDark = Color(0xFF7A0A12);
  static const redGlow = Color(0x66D4111E);
  static const white = Color(0xFFF5F5F5);
  static const grey = Color(0xFFA9A9B2);
  static const line = Color(0xFF3A3A44);
}

const titleFont = 'Cinzel';
const decoFont = 'CinzelDecorative';

ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: RK.red,
    onPrimary: RK.white,
    primaryContainer: RK.redDark,
    onPrimaryContainer: RK.white,
    secondary: RK.white,
    onSecondary: RK.black,
    secondaryContainer: RK.panelHigh,
    onSecondaryContainer: RK.white,
    tertiary: Color(0xFFFF4D57),
    onTertiary: RK.black,
    error: Color(0xFFFF5C5C),
    onError: RK.black,
    errorContainer: Color(0xFF5A0B10),
    onErrorContainer: RK.white,
    surface: RK.coal,
    onSurface: RK.white,
    onSurfaceVariant: RK.grey,
    surfaceContainerHighest: RK.panelHigh,
    surfaceContainerHigh: RK.panel,
    surfaceContainer: RK.panel,
    surfaceContainerLow: RK.coal,
    surfaceContainerLowest: RK.black,
    outline: RK.line,
    outlineVariant: Color(0xFF2A2A31),
    shadow: Colors.black,
    inverseSurface: RK.white,
    onInverseSurface: RK.black,
    inversePrimary: RK.redDark,
  );

  final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: Brightness.dark);
  TextStyle? t(TextStyle? s, {double? spacing, FontWeight? weight}) =>
      s?.copyWith(fontFamily: titleFont, letterSpacing: spacing, fontWeight: weight);
  final tt = base.textTheme;
  final textTheme = tt.copyWith(
    displayLarge: t(tt.displayLarge, weight: FontWeight.w700),
    displayMedium: t(tt.displayMedium, weight: FontWeight.w700),
    displaySmall: t(tt.displaySmall, weight: FontWeight.w700),
    headlineLarge: t(tt.headlineLarge, weight: FontWeight.w700),
    headlineMedium: t(tt.headlineMedium, weight: FontWeight.w700),
    headlineSmall: t(tt.headlineSmall, weight: FontWeight.w700),
    titleLarge: t(tt.titleLarge, weight: FontWeight.w700),
    titleMedium: t(tt.titleMedium, spacing: 0.6, weight: FontWeight.w700),
    labelLarge: t(tt.labelLarge, spacing: 0.8, weight: FontWeight.w700),
  );

  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
  return base.copyWith(
    scaffoldBackgroundColor: RK.black,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: RK.black,
      foregroundColor: RK.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge?.copyWith(color: RK.white, letterSpacing: 1.2),
      shape: const Border(bottom: BorderSide(color: RK.red, width: 2)),
    ),
    cardTheme: CardThemeData(
      color: RK.panel,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: RK.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: RK.red,
        foregroundColor: RK.white,
        disabledBackgroundColor: RK.panelHigh,
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: textTheme.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: RK.white,
        side: const BorderSide(color: RK.red, width: 1.5),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        textStyle: textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: const Color(0xFFFF6A72), textStyle: textTheme.labelLarge),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: RK.panelHigh,
      selectedColor: RK.redDark,
      side: const BorderSide(color: RK.line),
      checkmarkColor: RK.white,
      labelStyle: textTheme.bodyMedium?.copyWith(color: RK.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    dividerTheme: const DividerThemeData(color: RK.line, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: RK.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: RK.red, width: 1.5),
      ),
      titleTextStyle: textTheme.titleLarge?.copyWith(color: RK.white),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: RK.coal,
      border: OutlineInputBorder(borderSide: BorderSide(color: RK.line)),
      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: RK.line)),
      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: RK.red, width: 2)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? RK.white : RK.grey),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? RK.red : RK.panelHigh),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? RK.red : RK.coal),
        foregroundColor: WidgetStateProperty.all(RK.white),
        side: WidgetStateProperty.all(const BorderSide(color: RK.line)),
        textStyle: WidgetStateProperty.all(textTheme.labelLarge?.copyWith(fontSize: 12)),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: RK.white,
      unselectedLabelColor: RK.grey,
      indicatorColor: RK.red,
      labelStyle: textTheme.labelLarge,
      dividerColor: RK.line,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: RK.panelHigh,
      contentTextStyle: TextStyle(color: RK.white),
      behavior: SnackBarBehavior.floating,
    ),
    listTileTheme: const ListTileThemeData(iconColor: RK.grey),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: RK.red),
  );
}
