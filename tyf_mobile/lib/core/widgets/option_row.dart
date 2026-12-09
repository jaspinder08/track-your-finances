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

/// A titled group of [OptionRow]s (with `grouped: true`) in one card,
/// separated by inset dividers. Used by Settings and Profile & Settings.
class OptionGroup extends StatelessWidget {
  const OptionGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpace.md,
              bottom: AppSpace.sm,
            ),
            child: Semantics(
              header: true,
              child: Text(
                title!,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        AppCard(
          radius: AppRadius.listCard,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    // Icon badge (40) + its gaps line the divider up with
                    // the row titles.
                    indent: AppSpace.lg + 40 + AppSpace.md,
                    endIndent: AppSpace.lg,
                    color: scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ],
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
    this.grouped = false,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showChevron;

  /// Renders inside a shared AppCard without its own border or outer gap.
  final bool grouped;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = ConstrainedBox(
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
            // Full 48dp tap target (fits inside the row's 64dp height).
            trailing!
          else if (showChevron && onTap != null)
            Icon(AppIcons.chevronRightRounded, color: scheme.onSurfaceVariant),
        ],
      ),
    );
    const padding = EdgeInsets.symmetric(
      horizontal: AppSpace.lg,
      vertical: AppSpace.md,
    );
    if (grouped) {
      return InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: content),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
      child: AppCard(
        radius: AppRadius.listCard,
        showShadow: false,
        onTap: onTap,
        padding: padding,
        child: content,
      ),
    );
  }
}
