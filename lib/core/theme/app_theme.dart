import 'package:flutter/cupertino.dart';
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
  static const line = Color(0xFFE4E7EB); // hairlines and card edges
  static const edge = Color(0xFF8A94A3); // input and control borders (3:1, WCAG 1.4.11)
  static const surface = Color(0xFFF7F8FA);
  static const group = Color(0xFFF2F3F6); // iOS-style grouped cells on the white page
  static const pressed = Color(0xFFE6E8EC); // a row while it is being pressed
  static const red = Color(0xFFB91C1C); // errors, destructive actions and falling prices only
  static const redBg = Color(0xFFFEE2E2);
  static const alert = Color(0xFFD32F2F); // something new waits: every badge and count, unread notifications (5:1)
  static const alertBg = Color(0xFFFFF5F5);
}

/// One radius family, like iOS: small controls 10, rows and fields 12, buttons 14, cards and groups 16.
class R {
  static const field = 12.0, button = 14.0, card = 16.0, sheet = 20.0;
}

TextStyle _cairo(double size, FontWeight w, [Color color = C.ink, double height = 1.4]) =>
    GoogleFonts.cairo(fontSize: size, fontWeight: w, color: color, height: height);

ThemeData buildTheme() {
  // Cairo: a modern Arabic sans drawn for screens, with open shapes and clear digits.
  final text = TextTheme(
    displaySmall: _cairo(34, FontWeight.w800),
    headlineMedium: _cairo(28, FontWeight.w800),
    headlineSmall: _cairo(24, FontWeight.w800), // screen titles: 24pt+
    titleLarge: _cairo(22, FontWeight.w700),
    titleMedium: _cairo(20, FontWeight.w700),
    titleSmall: _cairo(18, FontWeight.w700),
    bodyLarge: _cairo(20, FontWeight.w400),
    bodyMedium: _cairo(18, FontWeight.w400), // body text never below 18pt
    bodySmall: _cairo(16, FontWeight.w500, C.muted),
    labelLarge: _cairo(19, FontWeight.w700),
    labelMedium: _cairo(17, FontWeight.w700),
    labelSmall: _cairo(15, FontWeight.w700),
  );
  RoundedRectangleBorder round(double r) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  const tall = Size.fromHeight(56); // every main button at least 56pt tall
  const pad = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
  // iOS buttons darken a little while pressed; there is no Material ripple anywhere.
  WidgetStateProperty<Color?> press(Color c) =>
      WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.pressed) ? c : null);
  OutlineInputBorder border(Color c, double w) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(R.field), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    // iOS behaviour on every platform: swipe-back page transitions, bouncing scroll, iOS text selection.
    platform: TargetPlatform.iOS,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.green,
      primary: C.green,
      onPrimary: Colors.white,
      secondary: C.gold,
      onSecondary: C.ink,
      secondaryContainer: C.greenBg,
      onSecondaryContainer: C.green,
      error: C.red,
      surface: Colors.white,
      onSurface: C.ink,
      onSurfaceVariant: C.muted,
      outline: C.edge,
      outlineVariant: C.line,
      surfaceTint: Colors.transparent, // pages stay white
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: Colors.white,
      surfaceContainerHigh: Colors.white,
      surfaceContainerHighest: C.group,
    ),
    scaffoldBackgroundColor: Colors.white,
    textTheme: text,
    iconTheme: const IconThemeData(size: 26, color: C.ink, weight: 500),
    cupertinoOverrideTheme: CupertinoThemeData(
      primaryColor: C.green,
      scaffoldBackgroundColor: Colors.white,
      barBackgroundColor: const Color(0xF2FFFFFF),
      textTheme: CupertinoTextThemeData(
        primaryColor: C.green,
        textStyle: _cairo(18, FontWeight.w400),
        actionTextStyle: _cairo(18, FontWeight.w600, C.green),
        navTitleTextStyle: _cairo(19, FontWeight.w700, C.ink, 1.2),
        navLargeTitleTextStyle: _cairo(30, FontWeight.w800, C.ink, 1.25),
        navActionTextStyle: _cairo(18, FontWeight.w600, C.green, 1.2),
        tabLabelTextStyle: _cairo(13, FontWeight.w700, C.muted, 1.2),
        pickerTextStyle: _cairo(21, FontWeight.w600),
        dateTimePickerTextStyle: _cairo(21, FontWeight.w600),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
      TargetPlatform.fuchsia: CupertinoPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: const Color(0xF2FFFFFF),
      foregroundColor: C.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      shape: const Border(bottom: BorderSide(color: C.line, width: 0.6)),
      toolbarHeight: 56,
      titleTextStyle: _cairo(19, FontWeight.w700, C.ink, 1.2),
      iconTheme: const IconThemeData(size: 26, color: C.green),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: tall,
        textStyle: text.labelLarge,
        shape: round(R.button),
        padding: pad,
        elevation: 0,
        disabledBackgroundColor: C.pressed,
        disabledForegroundColor: C.muted,
      ).copyWith(overlayColor: press(const Color(0x22000000))),
    ),
    // "Tinted" iOS buttons: green text on a light green fill, no border.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: tall,
        textStyle: text.labelLarge,
        shape: round(R.button),
        padding: pad,
        foregroundColor: C.green,
        backgroundColor: C.greenBg,
        side: BorderSide.none,
      ).copyWith(overlayColor: press(const Color(0x14000000))),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 48),
        textStyle: text.labelMedium,
        foregroundColor: C.green,
        shape: round(R.button),
      ).copyWith(overlayColor: press(const Color(0x0F000000))),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: C.green)
          .copyWith(overlayColor: press(const Color(0x0F000000))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.group,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: text.bodyMedium?.copyWith(color: C.muted),
      hintStyle: text.bodyMedium?.copyWith(color: C.muted),
      border: border(Colors.transparent, 0),
      enabledBorder: border(Colors.transparent, 0),
      focusedBorder: border(C.green, 2),
      errorBorder: border(C.red, 1.5),
      focusedErrorBorder: border(C.red, 2),
      errorStyle: _cairo(16, FontWeight.w700, C.red),
      counterStyle: _cairo(14, FontWeight.w500, C.muted),
    ),
    chipTheme: ChipThemeData(
      labelStyle: text.labelMedium,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      side: BorderSide.none,
      selectedColor: C.green,
      secondarySelectedColor: C.green,
      secondaryLabelStyle: text.labelMedium?.copyWith(color: Colors.white),
      checkmarkColor: Colors.white,
      backgroundColor: C.group,
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    cardTheme: CardTheme(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(R.card), side: const BorderSide(color: C.line, width: 1)),
    ),
    badgeTheme:
        BadgeThemeData(backgroundColor: C.alert, textColor: Colors.white, textStyle: _cairo(12, FontWeight.w800)),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      dragHandleColor: Color(0xFFC7CBD1),
      dragHandleSize: Size(40, 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(R.sheet))),
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      contentTextStyle: _cairo(17, FontWeight.w700, Colors.white),
      shape: round(R.button),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      elevation: 0,
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text.titleSmall,
      subtitleTextStyle: text.bodySmall,
      minVerticalPadding: 12,
      iconColor: C.green,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.green, linearTrackColor: C.line),
    dividerTheme: const DividerThemeData(color: C.line, thickness: 0.8, space: 0.8),
  );
}
