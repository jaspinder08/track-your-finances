import 'package:flutter/material.dart';

import '../../../core/design/app_icons.dart';
import 'setup_primitives.dart';

/// One option on a choice step.
class SetupChoice {
  const SetupChoice({
    required this.value,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
  });
  final String value;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
}

/// Big tappable cards; one can be picked. Used for "How will you use TYF?"
/// and "Are you starting or joining?".
class SetupChoiceStep extends StatelessWidget {
  const SetupChoiceStep({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.footnote,
  });

  final List<SetupChoice> choices;
  final String? selected;
  final ValueChanged<String> onSelected;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in choices) ...[
          Semantics(
            button: true,
            selected: c.value == selected,
            label: '${c.title}. ${c.description}',
            excludeSemantics: true,
            onTap: () => onSelected(c.value),
            child: SetupPanel(
              selected: c.value == selected,
              onTap: () => onSelected(c.value),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SetupIconSquare(c.icon, c.color),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.description,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (c.value == selected)
                    Icon(
                      AppIcons.checkCircleOutlineRounded,
                      color: scheme.primary,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (footnote != null)
          Text(
            footnote!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
