// Material theme built from the brand tokens. The type scale is the
// console's, scaled up for phones (the console's 13.5 px body reads
// small on a handset): 15 px body, 13 px captions, 22 px titles.

import 'package:flutter/material.dart';

import 'tokens.dart';

ThemeData sbTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? SbColors.dark : SbColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    // Thin uses (cursor, focus, controls) take primary, so it is the ink accent.
    primary: c.accentInk,
    onPrimary: brightness == Brightness.dark ? c.onAccent : c.surface,
    primaryContainer: c.accentSoft,
    onPrimaryContainer: c.ink,
    secondary: c.info,
    onSecondary: c.surface,
    error: c.bad,
    onError: c.surface,
    errorContainer: c.badBg,
    onErrorContainer: c.bad,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    surfaceContainerLowest: c.bg,
    surfaceContainerLow: c.bg,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.sunken,
    surfaceContainerHighest: c.sunken,
    outline: c.border,
    outlineVariant: c.rule,
  );

  TextStyle t(double size, double height, [FontWeight w = FontWeight.w400, Color? color]) =>
      TextStyle(fontFamily: Sb.sans, fontSize: size, height: height / size, fontWeight: w, color: color ?? c.ink);

  final text = TextTheme(
    headlineSmall: t(22, 28, FontWeight.w600).copyWith(letterSpacing: -0.2),
    titleLarge: t(19, 24, FontWeight.w600),
    titleMedium: t(16, 22, FontWeight.w600),
    titleSmall: t(15, 20, FontWeight.w600),
    bodyLarge: t(16, 24),
    bodyMedium: t(15, 22),
    bodySmall: t(13, 18, FontWeight.w400, c.muted),
    labelLarge: t(15, 20, FontWeight.w500),
    labelMedium: t(13, 18, FontWeight.w500),
    labelSmall: t(12, 16, FontWeight.w500, c.muted),
  );

  final square = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sb.radius));
  final edge = OutlineInputBorder(
    borderRadius: BorderRadius.circular(Sb.radius),
    borderSide: BorderSide(color: c.edge),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    fontFamily: Sb.sans,
    textTheme: text,
    extensions: [c],
    dividerTheme: DividerThemeData(color: c.rule, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: c.side,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleMedium,
      shape: Border(bottom: BorderSide(color: c.border)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.side,
      indicatorColor: c.accentSoft,
      surfaceTintColor: Colors.transparent,
      indicatorShape: square,
      labelTextStyle: WidgetStatePropertyAll(text.labelSmall!.copyWith(color: c.ink)),
      // The current tab: ink accent on the soft tint; the rest muted.
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.accentInk : c.muted),
      ),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Sb.radius),
        side: BorderSide(color: c.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        minimumSize: const Size(64, 44),
        // Lime on light needs an edge to stand off the page.
        shape: square.copyWith(side: BorderSide(color: c.accentEdge)),
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.ink,
        side: BorderSide(color: c.edge),
        minimumSize: const Size(64, 44),
        shape: square,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: c.accentInk, shape: square, textStyle: text.labelLarge),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      border: edge,
      enabledBorder: edge,
      focusedBorder: edge.copyWith(borderSide: BorderSide(color: c.accentInk, width: 2)),
      errorBorder: edge.copyWith(borderSide: BorderSide(color: c.bad)),
      focusedErrorBorder: edge.copyWith(borderSide: BorderSide(color: c.bad, width: 2)),
      labelStyle: text.bodyMedium!.copyWith(color: c.muted),
      helperStyle: text.bodySmall,
      errorStyle: text.bodySmall!.copyWith(color: c.bad),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.ink,
      contentTextStyle: text.bodyMedium!.copyWith(color: c.bg),
      shape: square,
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Sb.radius))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.surface, surfaceTintColor: Colors.transparent, shape: square),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accentInk,
      linearTrackColor: c.border,
      circularTrackColor: Colors.transparent,
    ),
    // Choices (environment, keys): square, selected in the accent tint.
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sb.radiusSm)),
      side: WidgetStateBorderSide.resolveWith(
        (s) => BorderSide(color: s.contains(WidgetState.selected) ? c.accentInk : c.border),
      ),
      color: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accentSoft : c.surface),
      labelStyle: text.labelLarge!.copyWith(color: c.ink),
      secondaryLabelStyle: text.labelLarge!.copyWith(color: c.accentInk),
      checkmarkColor: c.accentInk,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.accent,
      foregroundColor: c.onAccent,
      shape: square.copyWith(side: BorderSide(color: c.accentEdge)),
      elevation: 1,
      focusElevation: 1,
      hoverElevation: 2,
      highlightElevation: 2,
      extendedTextStyle: text.labelLarge!.copyWith(fontSize: 15),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(square),
        side: WidgetStatePropertyAll(BorderSide(color: c.border)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accentSoft : c.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accentInk : c.ink),
        textStyle: WidgetStatePropertyAll(text.labelLarge),
        visualDensity: VisualDensity.compact,
      ),
    ),
  );
}
