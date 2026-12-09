import 'package:flutter/material.dart';

/// Named colours used outside the theme: decorative hues for icons and
/// tiles, warnings, the calendar's spending heat, and shadows. Use these
/// instead of writing hex values in screens, so a change is made once.
///
/// Text and controls should use the theme (`Theme.of(context).colorScheme`)
/// and [FinanceColors]; these hues are for tints, fills and icon accents.
abstract final class AppPalette {
  // Decorative hues (category, account and settings icons, chart series).
  static const violet = Color(0xFF8B7CF6);
  static const deepViolet = Color(0xFF8B5CF6);
  static const indigo = Color(0xFF7C5CE6);
  static const purple = Color(0xFFA06BF0);
  static const blue = Color(0xFF5B8DEF);
  static const brightBlue = Color(0xFF3B82F6);
  static const sky = Color(0xFF2496C4);
  static const teal = Color(0xFF2EC4C4);
  static const jade = Color(0xFF1E9E74);
  static const green = Color(0xFF34C77B);
  static const emerald = Color(0xFF3FB56E);
  static const amber = Color(0xFFE8A93A);
  static const orange = Color(0xFFEF8A3C);
  static const red = Color(0xFFF0616D);
  static const pink = Color(0xFFF2557E);
  static const rose = Color(0xFFE0457B);

  // Warnings: the bright tone for fills and dark mode, the deep tone for
  // text and icons on light surfaces.
  static const warning = Color(0xFFF59E0B);
  static const warningOnLight = Color(0xFFB45309);
  static const budgetWarning = Color(0xFFF5A524);

  /// Readable warning colour for this theme.
  static Color warningOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
      ? warningOnLight
      : warning;

  // Calendar spending heat.
  static const heat = Color(0xFFF5A97F);
  static const heatStrong = Color(0xFFE07A48);

  // Surfaces, borders and shadows.
  static const lightCardBorder = Color(0xFFE5E8EE);
  static const hintFill = Color(0xFF15181E);
  static const shadow = Color(0x1A1B2333);
  static const shadowSoft = Color(0x0D1B2333);
  static const shadowFaint = Color(0x0A1B2333);
  static const scrim = Color(0x33000000);
}
