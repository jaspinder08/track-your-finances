import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/app/theme/app_theme.dart';

void main() {
  test('every accent is readable as text in both themes', () {
    for (final accent in AccentColor.values) {
      final light = AppTheme.light(accent).colorScheme;
      final dark = AppTheme.dark(accent).colorScheme;
      for (final bg in const [Color(0xFFFFFFFF), Color(0xFFF5F6FA)]) {
        expect(
          contrastRatio(light.primary, bg),
          greaterThanOrEqualTo(4.5),
          reason: '${accent.label} on light',
        );
      }
      for (final bg in const [Color(0xFF0D0F14), Color(0xFF13161E)]) {
        expect(
          contrastRatio(dark.primary, bg),
          greaterThanOrEqualTo(4.5),
          reason: '${accent.label} on dark',
        );
      }
      // Button text on the accent fill.
      expect(
        contrastRatio(light.primary, light.onPrimary),
        greaterThanOrEqualTo(4.5),
        reason: '${accent.label} light button',
      );
      expect(
        contrastRatio(dark.primary, dark.onPrimary),
        greaterThanOrEqualTo(4.5),
        reason: '${accent.label} dark button',
      );
    }
  });
}
