import 'package:flutter/material.dart';

const kAppBg = Color(0xFF0B0E14);
const kSurface = Color(0xFF131722);
const kElevated = Color(0xFF1E222D);
const kSurfaceControl = Color(0xFF1E222D);
const kBorder = Color(0xFF2A2E39);
const kPrimary = Color(0xFF2962FF);
const kAccent = Color(0xFF2962FF);
const kMuted = Color(0xFF787B86);
const kTextPrimary = Color(0xFFD1D4DC);
const kTextSecondary = Color(0xFF9598A1);
const kTextHint = Color(0xFF5D606B);
const kBull = Color(0xFF26A69A);
const kBear = Color(0xFFEF5350);
const kWarning = Color(0xFFF5A623);
/// Alias kept for files that still reference kAmber.
const kAmber = kWarning;
const kInfo = Color(0xFF2962FF);
const kNavBg = Color(0xFF0F131C);

// Deprecated-compatible mappings for remaining usage:
const kActiveBg = kElevated;
const kSegmentActive = kElevated;
const kSecondaryLine = kMuted;

const double kRadius = 10.0;
const double kRadiusSm = 7.0;
const double kRadiusPill = 5.0;

/// Tabular figures everywhere numbers tick.
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: kAppBg,
    colorScheme: const ColorScheme.dark(
      primary: kPrimary,
      secondary: kAmber,
      surface: kSurface,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kElevated,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusSm),
        borderSide: const BorderSide(color: kBorder, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusSm),
        borderSide: const BorderSide(color: kBorder, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusSm),
        borderSide: const BorderSide(color: kPrimary, width: 1.2),
      ),
      hintStyle: const TextStyle(color: kMuted, fontSize: 12.5),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: kSurface,
      side: const BorderSide(color: kBorder, width: 1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadiusPill),
      ),
      labelStyle: const TextStyle(color: kTextSecondary, fontSize: 12, fontWeight: FontWeight.w600),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusSm),
        ),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kTextPrimary,
        side: const BorderSide(color: kBorder, width: 1),
        minimumSize: const Size(56, 42),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusSm),
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll<Color>(Colors.white),
      trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return kPrimary;
        return kElevated;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return kPrimary;
        return kBorder;
      }),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: const TextStyle(color: kTextPrimary, fontSize: 12.5),
      menuStyle: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll<Color>(kElevated),
        side: const WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: kBorder, width: 1),
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusSm),
          ),
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: kSurface,
      modalBackgroundColor: kSurface,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: kTextPrimary,
      unselectedLabelColor: kMuted,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
      labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      unselectedLabelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
    ),
    textTheme: const TextTheme(
      displayLarge: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15),
      displayMedium: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15),
      displaySmall: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15),
      headlineLarge: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15),
      headlineMedium: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 24, fontWeight: FontWeight.w700),
      headlineSmall: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 20, fontWeight: FontWeight.w700),
      titleLarge: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 18, fontWeight: FontWeight.w700),
      titleMedium: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 15, fontWeight: FontWeight.w600),
      titleSmall: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 13, fontWeight: FontWeight.w600),
      bodyLarge: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 15),
      bodyMedium: TextStyle(color: kTextSecondary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 13),
      bodySmall: TextStyle(color: kTextHint, fontFeatures: kTabularFigures, height: 1.15, fontSize: 12),
      labelLarge: TextStyle(color: kTextPrimary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 14, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(color: kTextSecondary, fontFeatures: kTabularFigures, height: 1.15, fontSize: 12, fontWeight: FontWeight.w600),
      labelSmall: TextStyle(color: kTextHint, fontFeatures: kTabularFigures, height: 1.15, fontSize: 11, fontWeight: FontWeight.w500),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: kAppBg,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(color: kTextPrimary, fontSize: 18, fontWeight: FontWeight.w700),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kNavBg,
      indicatorColor: kPrimary.withValues(alpha: 0.2),
      labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11)),
    ),
    cardTheme: const CardThemeData(
      color: kSurface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(kRadius)),
        // Flat surface: no border by default to prevent stacked outlines
        side: BorderSide.none,
      ),
    ),
    dividerTheme: const DividerThemeData(color: kBorder, thickness: 0.7, space: 0.7),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: kElevated,
      contentTextStyle: const TextStyle(color: kTextPrimary, fontSize: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadiusSm),
        side: const BorderSide(color: kBorder, width: 1),
      ),
    ),
    splashFactory: InkSparkle.splashFactory,
  );
}
