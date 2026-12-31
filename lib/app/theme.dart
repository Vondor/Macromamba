// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Every colour of the app, once for each look. No other file names a colour;
/// test/app/theme_test.dart checks that and measures the contrast.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors._({
    required this.brightness,
    required this.background,
    required this.soft,
    required this.ink,
    required this.muted,
    required this.line,
    required this.button,
    required this.onButton,
    required this.accent,
    required this.switchOff,
    required this.onSwitchOff,
    required this.warning,
    required this.carbs,
    required this.fat,
    required this.protein,
    required this.highlight,
    required this.onHighlight,
    required this.hero,
    required this.onHero,
    required this.heroCarbs,
    required this.heroFat,
    required this.heroProtein,
    required this.heroRest,
    required this.onHeroPart,
    required this.heroPlate,
    required this.bar,
  });

  static const light = AppColors._(
    brightness: Brightness.light,
    background: Color(0xFFFFFFFF),
    soft: Color(0xFFEEF4F4),
    ink: Color(0xFF14262A),
    muted: Color(0xFF52656A),
    line: Color(0xFFD6E0E1),
    button: Color(0xFF0F5C63),
    onButton: Color(0xFFFFFFFF),
    accent: Color(0xFF0F5C63),
    switchOff: Color(0xFF52656A),
    onSwitchOff: Color(0xFFFFFFFF),
    warning: Color(0xFF9A4300),
    carbs: Color(0xFFF2C14E),
    fat: Color(0xFF96508F),
    protein: Color(0xFF0F5C63),
    highlight: Color(0xFFF2C14E),
    onHighlight: Color(0xFF1C242D),
    hero: Color(0xFF0F5C63),
    onHero: Color(0xFFFFFFFF),
    heroCarbs: Color(0xFFF2C14E),
    heroFat: Color(0xFFD9A6D4),
    heroProtein: Color(0xFF8FE0E5),
    heroRest: Color(0xFFBFC8CA),
    onHeroPart: Color(0xFF14262A),
    heroPlate: Color(0xFF236970),
    bar: Color(0xFF0F5C63),
  );

  static const dark = AppColors._(
    brightness: Brightness.dark,
    background: Color(0xFF11191B),
    soft: Color(0xFF1C282B),
    ink: Color(0xFFF1F6F6),
    muted: Color(0xFFAFC0C3),
    line: Color(0xFF33454A),
    button: Color(0xFFF2C14E),
    onButton: Color(0xFF14262A),
    accent: Color(0xFFF2C14E),
    switchOff: Color(0xFF5F757B),
    onSwitchOff: Color(0xFFFFFFFF),
    warning: Color(0xFFFFB27A),
    carbs: Color(0xFFF2C14E),
    fat: Color(0xFFC48ABF),
    protein: Color(0xFF58BFC6),
    highlight: Color(0xFFF2C14E),
    onHighlight: Color(0xFF1C242D),
    hero: Color(0xFF1C282B),
    onHero: Color(0xFFF1F6F6),
    heroCarbs: Color(0xFFF2C14E),
    heroFat: Color(0xFFD9A6D4),
    heroProtein: Color(0xFF8FE0E5),
    heroRest: Color(0xFFAEB9BB),
    onHeroPart: Color(0xFF14262A),
    heroPlate: Color(0xFF34434A),
    bar: Color(0xFF58BFC6),
  );

  final Brightness brightness;

  /// The page.
  final Color background;

  /// A box on the page.
  final Color soft;

  /// Text.
  final Color ink;

  /// Text that matters less.
  final Color muted;
  final Color line;
  final Color button;
  final Color onButton;
  final Color accent;
  final Color switchOff;
  final Color onSwitchOff;
  final Color warning;
  final Color carbs;
  final Color fat;
  final Color protein;

  /// A tag that should be seen.
  final Color highlight;
  final Color onHighlight;

  /// The box with the most important number of a page.
  final Color hero;
  final Color onHero;
  final Color heroCarbs;
  final Color heroFat;
  final Color heroProtein;

  /// What is neither of the three. Not [onHero], which the drawings around the
  /// parts have.
  final Color heroRest;

  /// Text on [heroCarbs], [heroFat], [heroProtein] and [heroRest].
  final Color onHeroPart;

  /// Dishes in a hero box, where nothing is on them.
  final Color heroPlate;

  /// What was eaten on a day or in a week. Always the same: no number is good or
  /// bad.
  final Color bar;

  @override
  AppColors copyWith() => this;

  /// There is no state between the looks: the change happens at once.
  @override
  AppColors lerp(AppColors? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

/// Every size that more than one part uses, in dp as in the pictures.
abstract final class AppSizes {
  static const page = 20.0;

  /// The same where a page needs the width.
  static const narrowPage = 12.0;
  static const gap = 14.0;
  static const smallGap = 8.0;

  /// The smallest height and width of anything that can be tapped.
  static const touch = 48.0;
  static const button = 58.0;
  static const field = 54.0;
  static const row = 60.0;
  static const line = 1.0;
  static const border = 2.0;
  static const icon = 24.0;
  static const rowIcon = 26.0;
  static const chevron = 20.0;
  static const tick = 28.0;
  static const bigIcon = 64.0;
  static const boxRadius = Radius.circular(18);
  static const buttonRadius = Radius.circular(16);
  static const fieldRadius = Radius.circular(14);
  static const chipRadius = Radius.circular(24);
  static const tagRadius = Radius.circular(8);
}

/// Every text style of the app: size and weight. The colour comes from where
/// the text stands.
enum AppTextStyle {
  /// The number a page is about.
  heroNumber(68, FontWeight.w700),
  stepperNumber(58, FontWeight.w700),

  /// The calories in a box that is not the page's most important one.
  boxNumber(52, FontWeight.w700),

  /// The same in a suggested target.
  targetCalories(44, FontWeight.w700),

  /// The calories below the protein that a page is about.
  gymCalories(34, FontWeight.w700),

  /// The title of a tab's page, and a statement in the middle of a page.
  title(30, FontWeight.w700),

  /// A question or a statement on a page.
  question(28, FontWeight.w700),

  /// The title of a page with a way back.
  pageTitle(24, FontWeight.w700),
  macroNumber(22, FontWeight.w700),
  smallStepperNumber(26, FontWeight.w700),
  choice(20, FontWeight.w600),
  unit(20, FontWeight.w500),
  switchTitle(19, FontWeight.w700),
  lead(19, FontWeight.w400),
  boxTitle(18, FontWeight.w700),
  button(18, FontWeight.w600),
  body(18, FontWeight.w400),
  sectionTitle(17, FontWeight.w700),
  rowTitle(17, FontWeight.w600),
  label(16, FontWeight.w600),
  note(16, FontWeight.w400),
  rowText(15, FontWeight.w400),
  macroName(15, FontWeight.w500),
  tag(14, FontWeight.w600),
  selectedTab(14, FontWeight.w700),
  tab(14, FontWeight.w500);

  const AppTextStyle(this.size, this.weight);

  final double size;
  final FontWeight weight;

  TextStyle get style => TextStyle(
    fontFamily: 'Figtree',
    fontSize: size,
    fontWeight: weight,
    height: size < 24 ? 1.3 : 1.14,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: size < 24 ? 0 : -0.3,
    decoration: TextDecoration.none,
  );
}

extension AppThemeOf on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;

  /// The user has set much larger text, so what stands side by side goes one
  /// below the other, and nothing is pinned to the edge of the screen.
  bool get hasLargeText => MediaQuery.textScalerOf(this).scale(16) > 16 * 1.3;
}

ThemeData appTheme(AppColors colors) {
  final body = AppTextStyle.body.style.copyWith(color: colors.ink);
  final tapped = WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.focused)
        ? colors.ink.withValues(alpha: 0.2)
        : colors.ink.withValues(alpha: 0.08),
  );
  return ThemeData(
    fontFamily: 'Figtree',
    brightness: colors.brightness,
    colorScheme: ColorScheme(
      brightness: colors.brightness,
      primary: colors.accent,
      onPrimary: colors.onButton,
      secondary: colors.accent,
      onSecondary: colors.onButton,
      error: colors.warning,
      onError: colors.background,
      surface: colors.background,
      onSurface: colors.ink,
    ),
    scaffoldBackgroundColor: colors.background,
    textTheme: TextTheme(bodyLarge: body, bodyMedium: body),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(overlayColor: tapped),
    ),
    snackBarTheme: SnackBarThemeData(backgroundColor: colors.ink),
    extensions: [colors],
  );
}

/// The colours of Android's own bars above and below the app.
SystemUiOverlayStyle systemBars(AppColors colors) {
  final onBar = colors.brightness == Brightness.light
      ? Brightness.dark
      : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: colors.background.withValues(alpha: 0),
    statusBarIconBrightness: onBar,
    systemNavigationBarColor: colors.background,
    // Flutter leaves the lower bar alone before Android 8, where its buttons
    // are always light.
    systemNavigationBarIconBrightness: onBar,
  );
}
