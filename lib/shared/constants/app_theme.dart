import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// White pages, green for actions, gold for highlights (see DESIGN.md).
/// Every text colour is at least 4.5:1 on white and on its tint (WCAG AA).
class C {
  static const green = Color(0xFF1B7A43); // main buttons, active states, rising prices (5.4:1 on white)
  static const greenBg = Color(0xFFE8F5EC);
  static const gold = Color(0xFFC9A227); // fills and badges only: 2.4:1 on white, so never text on white
  static const goldBg = Color(0xFFFBF4DC);
  static const goldInk = Color(0xFF7A5C00); // gold-family text and icons (6:1 on white)
  static const ink = Color(0xFF1F2933);
  static const muted = Color(0xFF5F6B7A); // secondary text (5.4:1)
  static const line = Color(0xFFE4E7EB); // card edges and dividers
  static const edge = Color(0xFF8A94A3); // input and option borders (3:1, WCAG 1.4.11)
  static const surface = Color(0xFFF7F8FA);
  static const red = Color(0xFFB91C1C); // errors and falling prices only
  static const redBg = Color(0xFFFEE2E2);
}

ThemeData buildTheme() {
  // Cairo: a modern Arabic sans drawn for screens, with open shapes and clear digits.
  TextStyle f(double size, FontWeight w, [Color color = C.ink]) =>
      GoogleFonts.cairo(fontSize: size, fontWeight: w, color: color, height: 1.4);
  final text = TextTheme(
    displaySmall: f(34, FontWeight.w800),
    headlineMedium: f(28, FontWeight.w800),
    headlineSmall: f(24, FontWeight.w800), // screen titles: 24px+
    titleLarge: f(22, FontWeight.w700),
    titleMedium: f(20, FontWeight.w700),
    titleSmall: f(18, FontWeight.w700),
    bodyLarge: f(20, FontWeight.w400),
    bodyMedium: f(18, FontWeight.w400), // body text never below 18px
    bodySmall: f(16, FontWeight.w500, C.muted),
    labelLarge: f(20, FontWeight.w700),
    labelMedium: f(18, FontWeight.w700),
    labelSmall: f(15, FontWeight.w700),
  );
  RoundedRectangleBorder round(double r, [BorderSide side = BorderSide.none]) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r), side: side);
  const big = Size.fromHeight(60); // every button at least 60px tall
  const pad = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
  OutlineInputBorder border(Color c, double w) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.green,
      primary: C.green,
      onPrimary: Colors.white,
      secondary: C.gold,
      onSecondary: C.ink,
      secondaryContainer: C.greenBg, // tonal buttons (the − / + steppers)
      onSecondaryContainer: C.green,
      error: C.red,
      surface: Colors.white,
      onSurface: C.ink,
      onSurfaceVariant: C.muted,
      outline: C.edge,
      outlineVariant: C.line,
      surfaceTint: Colors.transparent, // no tinted surfaces: pages stay white
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: Colors.white,
      surfaceContainerHigh: Colors.white,
      surfaceContainerHighest: C.surface,
    ),
    scaffoldBackgroundColor: Colors.white,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: C.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: C.line)),
      toolbarHeight: 64,
      titleTextStyle: text.headlineSmall,
      iconTheme: const IconThemeData(size: 30, color: C.ink),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 76,
      backgroundColor: Colors.white,
      elevation: 0,
      indicatorColor: C.greenBg,
      indicatorShape: round(14),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow, // icons are never shown alone
      labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => f(15, FontWeight.w800, s.contains(WidgetState.selected) ? C.green : C.muted)),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(size: 30, color: s.contains(WidgetState.selected) ? C.green : C.muted)),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: big, textStyle: text.labelLarge, shape: round(16), padding: pad)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: big,
        textStyle: text.labelLarge,
        shape: round(16),
        padding: pad,
        foregroundColor: C.green,
        side: const BorderSide(color: C.green, width: 2),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
          minimumSize: const Size(64, 56), textStyle: text.labelMedium, foregroundColor: C.green, shape: round(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.all(18),
      labelStyle: text.bodyMedium?.copyWith(color: C.muted),
      hintStyle: text.bodyMedium?.copyWith(color: C.muted),
      border: border(C.edge, 1.5),
      enabledBorder: border(C.edge, 1.5),
      focusedBorder: border(C.green, 2.5),
      errorBorder: border(C.red, 2),
      focusedErrorBorder: border(C.red, 2.5),
      errorStyle: f(16, FontWeight.w700, C.red),
    ),
    chipTheme: ChipThemeData(
      labelStyle: text.labelMedium,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      side: const BorderSide(color: C.edge, width: 1.2),
      selectedColor: C.greenBg,
      checkmarkColor: C.green,
      backgroundColor: Colors.white,
      shape: round(14),
    ),
    cardTheme: CardTheme(
      color: Colors.white,
      elevation: 1.5, // a light, soft shadow
      shadowColor: const Color(0x331F2933),
      margin: EdgeInsets.zero,
      shape: round(18, const BorderSide(color: C.line, width: 1.2)),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: C.gold,
      textColor: C.ink,
      textStyle: f(13, FontWeight.w800),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      dragHandleColor: C.edge,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      contentTextStyle: f(18, FontWeight.w700, Colors.white),
      shape: round(14),
    ),
    dialogTheme: DialogTheme(
        backgroundColor: Colors.white,
        shape: round(20),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyLarge),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text.titleSmall,
      subtitleTextStyle: text.bodySmall,
      minVerticalPadding: 12,
      iconColor: C.ink,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.green, linearTrackColor: C.line),
    dividerTheme: const DividerThemeData(color: C.line, thickness: 1),
  );
}
