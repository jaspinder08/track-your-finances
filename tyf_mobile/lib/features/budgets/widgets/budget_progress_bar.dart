import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';

/// Amber for "almost there".
const budgetWarning = AppPalette.budgetWarning;

/// Semantic progress colour:
/// - `0%`: neutral grey
/// - `1–50%`: green
/// - `>50–<80%`: primary blue
/// - `80–100%`: amber
/// - `>100%`: red
Color budgetColor(BuildContext context, double ratio) {
  final scheme = Theme.of(context).colorScheme;
  if (ratio <= 0) return scheme.outlineVariant;
  if (ratio <= 0.50) return FinanceColors.incomeOf(context);
  if (ratio < 0.80) return scheme.primary;
  if (ratio <= 1.0) return budgetWarning;
  return FinanceColors.expenseOf(context);
}

/// Rounded progress bar that animates to [ratio] (capped at 100%).
class BudgetProgressBar extends StatelessWidget {
  const BudgetProgressBar({
    super.key,
    required this.ratio,
    required this.color,
    this.height = 10,
  });
  final double ratio;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = scheme.outlineVariant.withValues(
      alpha: isDark ? 0.30 : 0.45,
    );
    return TweenAnimationBuilder<double>(
      key: ValueKey(TabVisit.of(context)),
      tween: Tween(begin: 0, end: ratio.clamp(0, 1).toDouble()),
      duration: motionDuration(
        context,
        const Duration(milliseconds: 900),
      ),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: LinearProgressIndicator(
          value: v,
          minHeight: height,
          color: color,
          backgroundColor: trackColor,
        ),
      ),
    );
  }
}
