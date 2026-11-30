import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/app_button.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import 'app_sheet.dart';

/// Bottom sheet with a 7-column day grid (`1st`–`28th`) to pick which day
/// of the month the user's budget cycle starts on.
Future<int?> showMonthStartDaySheet(
  BuildContext context, {
  required int initialDay,
  required String Function(int day) formatDay,
}) => showAppSheet<int>(
  context: context,
  builder: (_) => _MonthStartDaySheet(
    initialDay: initialDay.clamp(1, 28),
    formatDay: formatDay,
  ),
);

class _MonthStartDaySheet extends StatefulWidget {
  const _MonthStartDaySheet({
    required this.initialDay,
    required this.formatDay,
  });

  final int initialDay;
  final String Function(int day) formatDay;

  @override
  State<_MonthStartDaySheet> createState() => _MonthStartDaySheetState();
}

class _MonthStartDaySheetState extends State<_MonthStartDaySheet> {
  late int _selected = widget.initialDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = scheme.brightness == Brightness.light;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.xl + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select starting day',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Choose when your budget month begins',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(AppIcons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 28,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: AppSpace.sm,
              crossAxisSpacing: AppSpace.sm,
              childAspectRatio: 1.45,
            ),
            itemBuilder: (context, index) {
              final day = index + 1;
              final selected = day == _selected;
              return Material(
                color: selected
                    ? scheme.primary
                    : (isLight
                          ? scheme.surfaceContainerHighest.withValues(alpha: 0.7)
                          : scheme.surfaceContainerHigh),
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selected = day);
                  },
                  child: Center(
                    child: Text(
                      widget.formatDay(day),
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? scheme.onPrimary : scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpace.xl),
          AppButton(
            label: 'Confirm',
            onPressed: () => Navigator.pop(context, _selected),
          ),
        ],
      ),
    );
  }
}
