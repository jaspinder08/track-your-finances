import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/app_button.dart';
import '../design/app_card.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import 'app_sheet.dart';

/// Bottom sheet with a 3-column wheel picker (Hour, Minute, AM/PM)
/// styled to match TYF's design system.
Future<TimeOfDay?> showWheelTimePickerSheet(
  BuildContext context, {
  required TimeOfDay initialTime,
}) => showAppSheet<TimeOfDay>(
  context: context,
  builder: (_) => _WheelTimePickerSheet(initialTime: initialTime),
);

class _WheelTimePickerSheet extends StatefulWidget {
  const _WheelTimePickerSheet({required this.initialTime});

  final TimeOfDay initialTime;

  @override
  State<_WheelTimePickerSheet> createState() => _WheelTimePickerSheetState();
}

class _WheelTimePickerSheetState extends State<_WheelTimePickerSheet> {
  static const double _itemExtent = 44;
  static const double _wheelHeight = _itemExtent * 3;

  late int _hourIndex =
      (widget.initialTime.hourOfPeriod == 0
          ? 11
          : widget.initialTime.hourOfPeriod - 1);
  late int _minute = widget.initialTime.minute;
  late int _periodIndex = widget.initialTime.period == DayPeriod.am ? 0 : 1;

  late final _hourCtl = FixedExtentScrollController(initialItem: _hourIndex);
  late final _minuteCtl = FixedExtentScrollController(initialItem: _minute);
  late final _periodCtl = FixedExtentScrollController(
    initialItem: _periodIndex,
  );

  @override
  void dispose() {
    _hourCtl.dispose();
    _minuteCtl.dispose();
    _periodCtl.dispose();
    super.dispose();
  }

  TimeOfDay get _currentTime {
    final hour12 = _hourIndex + 1;
    final hour24 = switch ((_periodIndex, hour12)) {
      (0, 12) => 0,
      (0, _) => hour12,
      (1, 12) => 12,
      (_, _) => hour12 + 12,
    };
    return TimeOfDay(hour: hour24, minute: _minute);
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hourLabel = _two(_hourIndex + 1);
    final minuteLabel = _two(_minute);
    final periodLabel = _periodIndex == 0 ? 'AM' : 'PM';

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
                      'Select time',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Choose your preferred time',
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
          AppCard(
            showShadow: false,
            radius: AppRadius.hero,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: AppSpace.lg,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Hour',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.lg),
                    Expanded(
                      child: Text(
                        'Minute',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Text(
                        'Period',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                SizedBox(
                  height: _wheelHeight,
                  child: Row(
                    children: [
                      Expanded(
                        child: _WheelColumn(
                          controller: _hourCtl,
                          itemCount: 12,
                          selectedIndex: _hourIndex,
                          itemExtent: _itemExtent,
                          labelBuilder: (i) => _two(i + 1),
                          onChanged: (i) => setState(() => _hourIndex = i),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.xs,
                        ),
                        child: Text(
                          ':',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _WheelColumn(
                          controller: _minuteCtl,
                          itemCount: 60,
                          selectedIndex: _minute,
                          itemExtent: _itemExtent,
                          labelBuilder: _two,
                          onChanged: (i) => setState(() => _minute = i),
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: _WheelColumn(
                          controller: _periodCtl,
                          itemCount: 2,
                          selectedIndex: _periodIndex,
                          itemExtent: _itemExtent,
                          labelBuilder: (i) => i == 0 ? 'AM' : 'PM',
                          onChanged: (i) => setState(() => _periodIndex = i),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
         
          const SizedBox(height: AppSpace.lg),
          AppButton(
            label: 'Confirm',
            onPressed: () => Navigator.pop(context, _currentTime),
          ),
        ],
      ),
    );
  }
}

class _WheelColumn extends StatelessWidget {
  const _WheelColumn({
    required this.controller,
    required this.itemCount,
    required this.selectedIndex,
    required this.itemExtent,
    required this.labelBuilder,
    required this.onChanged,
  });

  final FixedExtentScrollController controller;
  final int itemCount;
  final int selectedIndex;
  final double itemExtent;
  final String Function(int index) labelBuilder;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Stack(
      alignment: Alignment.center,
      children: [
        IgnorePointer(
          child: Container(
            height: itemExtent,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
          ),
        ),
        ListWheelScrollView.useDelegate(
          controller: controller,
          itemExtent: itemExtent,
          diameterRatio: 1.6,
          squeeze: 1.0,
          physics: const FixedExtentScrollPhysics(),
          onSelectedItemChanged: (i) {
            HapticFeedback.selectionClick();
            onChanged(i);
          },
          childDelegate: ListWheelChildBuilderDelegate(
            childCount: itemCount,
            builder: (context, index) {
              final selected = index == selectedIndex;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => controller.animateToItem(
                  index,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                ),
                child: Center(
                  child: Text(
                    labelBuilder(index),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
