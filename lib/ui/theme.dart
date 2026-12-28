import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

/// The colours of one theme. Screens read them through `context.colors`.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.hero,
    required this.primary,
    required this.chart,
    this.onPrimary = Colors.white,
    this.ink = const Color(0xFF0B3540),
    this.muted = const Color(0xFF48636B),
    this.danger = const Color(0xFFA5210F),
    this.surface = const Color(0xFFEAF0F0),
    this.line = const Color(0xFFD9E2E3),
    this.axis = const Color(0xFF9FB2B6),
    this.overTint = const Color(0xFFFFE8E2),
    this.overBorder = const Color(0xFFD62718),
    this.background = Colors.white,
    this.income = const Color(0xFF0A7FA8),
    this.expense = const Color(0xFFC9701F),
    this.dark = false,
  });

  /// Behind the month's total. Text on it uses [ink].
  final Color hero;
  final Color primary;
  final Color onPrimary;

  /// Bars that show a single measure.
  final Color chart;

  /// Bars that compare income with expenses.
  final Color income;
  final Color expense;

  final Color ink;
  final Color muted;
  final Color danger;
  final Color surface;
  final Color line;
  final Color axis;
  final Color overTint;

  /// Around a category that went over its budget.
  final Color overBorder;
  final Color background;
  final bool dark;

  /// A category's full colour. Text on it uses [ink].
  Color strong(int i) {
    final c = palette[i % palette.length].$2;
    return dark ? Color.alphaBlend(c.withValues(alpha: .42), background) : c;
  }

  /// A category's background colour.
  Color tint(int i) => dark
      ? Color.alphaBlend(
          palette[i % palette.length].$2.withValues(alpha: .16), background)
      : palette[i % palette.length].$3;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) =>
      other == null || t < .5 ? this : other;
}

extension ThemeColors on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}

/// The themes a profile can have: key, name and colours. Profiles store the
/// key, so never rename or remove one.
const appThemes = <String, (String, AppColors)>{
  'sunshine': (
    'Sunshine',
    AppColors(
        hero: Color(0xFFFFC83D),
        primary: Color(0xFF0B3540),
        chart: Color(0xFF137A8C))
  ),
  'ocean': (
    'Ocean',
    AppColors(
        hero: Color(0xFF9BD3F5),
        primary: Color(0xFF0E3A66),
        chart: Color(0xFF1F6FB5))
  ),
  'forest': (
    'Forest',
    AppColors(
        hero: Color(0xFFB7DFA0),
        primary: Color(0xFF1D4A2C),
        chart: Color(0xFF2F7D4F))
  ),
  'berry': (
    'Berry',
    AppColors(
        hero: Color(0xFFF8B4CB),
        primary: Color(0xFF6B1740),
        chart: Color(0xFFB03A6B))
  ),
  'lavender': (
    'Lavender',
    AppColors(
        hero: Color(0xFFCFC2F8),
        primary: Color(0xFF3B2A78),
        chart: Color(0xFF6C52B8))
  ),
  'terracotta': (
    'Terracotta',
    AppColors(
        hero: Color(0xFFF6B48E),
        primary: Color(0xFF6A2C14),
        chart: Color(0xFFB5532A))
  ),
  'slate': (
    'Slate',
    AppColors(
        hero: Color(0xFFCBD6DD),
        primary: Color(0xFF26343D),
        chart: Color(0xFF4F6B7C))
  ),
  'night': (
    'Night',
    AppColors(
        hero: Color(0xFF1D3B46),
        primary: Color(0xFFFFC83D),
        onPrimary: Color(0xFF0B3540),
        chart: Color(0xFF5FB8CB),
        ink: Color(0xFFE8F0F1),
        muted: Color(0xFFA3B5BA),
        danger: Color(0xFFFF9A86),
        surface: Color(0xFF1C282C),
        line: Color(0xFF2F3E43),
        axis: Color(0xFF5A6E74),
        overTint: Color(0xFF4A231C),
        overBorder: Color(0xFFFF5A47),
        background: Color(0xFF10191C),
        income: Color(0xFF2B9CC4),
        expense: Color(0xFFD07A30),
        dark: true)
  ),
};

/// Category colours: name, strong shade and light tint. Categories store the
/// position in this list, so only ever add to the end.
const palette = <(String, Color, Color)>[
  ('Coral', Color(0xFFFF9F8A), Color(0xFFFFE8E2)),
  ('Sand', Color(0xFFDCC29A), Color(0xFFF6EFE3)),
  ('Lime', Color(0xFFBCDC62), Color(0xFFEFF6D8)),
  ('Teal', Color(0xFF6FD0C6), Color(0xFFDCF4F1)),
  ('Sky', Color(0xFF86C5F7), Color(0xFFE0F0FD)),
  ('Lilac', Color(0xFFC6B5F5), Color(0xFFEEE9FD)),
  ('Pink', Color(0xFFF7A6CD), Color(0xFFFDE6F1)),
  ('Stone', Color(0xFFB9C6C9), Color(0xFFEAEFF0)),
  ('Red', Color(0xFFF28077), Color(0xFFFCE3E0)),
  ('Orange', Color(0xFFFFAE63), Color(0xFFFFEDDB)),
  ('Amber', Color(0xFFFFCB4F), Color(0xFFFFF3D4)),
  ('Lemon', Color(0xFFF1E35B), Color(0xFFFBF8D3)),
  ('Olive', Color(0xFFBFBF73), Color(0xFFF1F1DE)),
  ('Green', Color(0xFF8BCF7A), Color(0xFFE2F4DD)),
  ('Mint', Color(0xFFA6EBC8), Color(0xFFE5F9EF)),
  ('Jade', Color(0xFF58C596), Color(0xFFD8F2E7)),
  ('Aqua', Color(0xFF7ADDEC), Color(0xFFDDF6FA)),
  ('Blue', Color(0xFF8AA9F8), Color(0xFFE2EAFE)),
  ('Slate', Color(0xFF93AEC4), Color(0xFFE4ECF2)),
  ('Violet', Color(0xFFA993F0), Color(0xFFE9E3FC)),
  ('Orchid', Color(0xFFDD9DE9), Color(0xFFF7E6FA)),
  ('Rose', Color(0xFFF587A5), Color(0xFFFDE1E9)),
  ('Mocha', Color(0xFFC59D86), Color(0xFFF2E7E0)),
  ('Silver', Color(0xFFD7DDDF), Color(0xFFF2F4F5)),
];

/// The palette from warm to cool, for choosing a colour.
const paletteOrder = [
  8, 0, 9, 10, 11, 2, 12, 13, //
  14, 15, 3, 16, 4, 17, 19, 5,
  20, 6, 21, 1, 22, 18, 7, 23,
];

const figures = [FontFeature.tabularFigures()];

ThemeData buildTheme(String key) {
  final c = (appThemes[key] ?? appThemes[defaultTheme]!).$2;
  final brightness = c.dark ? Brightness.dark : Brightness.light;
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(
            seedColor: c.dark ? c.chart : c.primary, brightness: brightness)
        .copyWith(
            primary: c.primary,
            onPrimary: c.onPrimary,
            secondaryContainer: c.hero,
            onSecondaryContainer: c.ink,
            onSurface: c.ink,
            error: c.danger,
            surface: c.background),
    scaffoldBackgroundColor: c.background,
  );
  return base.copyWith(
    extensions: [c],
    textTheme: base.textTheme.apply(bodyColor: c.ink, displayColor: c.ink),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: overlayStyle(c),
      titleTextStyle:
          TextStyle(color: c.ink, fontSize: 21, fontWeight: FontWeight.w800),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: c.ink)),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Color(0xFF0B3540),
      contentTextStyle: TextStyle(color: Colors.white),
      actionTextColor: Color(0xFFFFC83D),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// Dark status bar symbols on light themes, and light ones on dark themes.
SystemUiOverlayStyle overlayStyle(AppColors c) =>
    (c.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
        .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
            systemNavigationBarIconBrightness:
                c.dark ? Brightness.light : Brightness.dark);
