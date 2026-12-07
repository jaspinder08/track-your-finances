import 'package:flutter/material.dart';

import '../design/app_card.dart';
import '../design/app_icons.dart';
import '../design/icon_badge.dart';
import '../design/tokens.dart';

// Rows and panels shared by Settings and Profile.

class OptionPanel extends StatelessWidget {
  const OptionPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      radius: AppRadius.listCard,
      showShadow: false,
      padding: const EdgeInsets.all(AppSpace.lg),
      child: child,
    );
  }
}

/// One setting: coloured icon tile, title, subtitle and a chevron.
class OptionRow extends StatelessWidget {
  const OptionRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
    this.showChevron = true,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
      child: AppCard(
        radius: AppRadius.listCard,
        showShadow: false,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        // Keep short labels and switches aligned, while allowing text to grow.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Row(
            children: [
              IconBadge.icon(icon, color: color, size: 40),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (trailing != null)
                SwitchTheme(
                  data: SwitchTheme.of(context).copyWith(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: trailing!,
                )
              else if (showChevron && onTap != null)
                Icon(
                  AppIcons.chevronRightRounded,
                  color: scheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
