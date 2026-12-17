import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/design.dart';

/// Shared flat hairline panel used by Analytics sections.
class AnalyticsPanel extends StatelessWidget {
  const AnalyticsPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: scheme.primary, size: 18),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: AppSpace.md),
          child,
        ],
      ),
    );
  }
}

/// Compact colored dot + label for chart legends.
class AnalyticsLegend extends StatelessWidget {
  const AnalyticsLegend(this.color, this.label, {super.key});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}

/// Draws crisp axis/tick text on a CustomPainter canvas.
void paintAnalyticsCanvasText(
  Canvas c,
  String s,
  Offset at,
  Color color, {
  double size = 10,
  bool center = false,
  bool right = false,
  FontWeight weight = FontWeight.w500,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontFamily: 'Inter',
        fontWeight: weight,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = center
      ? at.dx - tp.width / 2
      : right
      ? at.dx - tp.width
      : at.dx;
  tp.paint(c, Offset(dx, at.dy - tp.height / 2));
}
