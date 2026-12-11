import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../services/cash_flow_forecast.dart';
import 'analytics_panel.dart';

final _mon = DateFormat('MMM');
final _monYear = DateFormat('MMM yyyy');
final _day = DateFormat('d MMM');

String _signed(int paise) =>
    '${paise < 0 ? '−' : '+'}${Money.format(paise.abs())}';

/// Small "Estimate" pill: every forecast number is a guess.
class _EstimatePill extends StatelessWidget {
  const _EstimatePill();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppPalette.warningOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        'Estimate',
        style: theme.textTheme.labelSmall?.copyWith(
          color: c,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Money left at the end of each of the next 12 months, as bars, with the
/// tightest month marked.
class YearForecastCard extends StatelessWidget {
  const YearForecastCard({super.key, required this.forecast});
  final CashFlowForecast forecast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final months = forecast.months;
    final last = months.last;
    final tight = forecast.tightest;
    final top = months.fold(1, (m, x) => math.max(m, x.endPaise.abs()));
    final low = FinanceColors.expenseOf(context);
    final short = tight.endPaise < 0;
    return AnalyticsPanel(
      icon: AppIcons.showChartRounded,
      title: 'Next 12 months',
      trailing: const _EstimatePill(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Money left by ${_monYear.format(last.month)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          Text(
            '≈ ${last.endPaise < 0 ? '−' : ''}${Money.format(last.endPaise.abs())}',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: AppSpace.md),
          Semantics(
            label:
                'Money left each month, lowest in '
                '${_mon.format(tight.month)}: ${Money.format(tight.endPaise)}',
            excludeSemantics: true,
            child: SizedBox(
              height: 120,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final m in months)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height: math.max(
                                4,
                                96 * m.endPaise.abs() / top,
                              ),
                              decoration: BoxDecoration(
                                color: m == tight || m.endPaise < 0
                                    ? low
                                    : scheme.primary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _mon.format(m.month)[0],
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: m == tight
                                    ? low
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(
              color: low.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text(
              short
                  ? '${_mon.format(tight.month)} could run short by '
                        '${Money.format(-tight.endPaise)}.'
                  : '${_mon.format(tight.month)} is the tightest month: '
                        'about ${Money.format(tight.endPaise)} left.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          if (forecast.historyMonths < 3) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              forecast.historyMonths == 0
                  ? 'Everyday spending isn’t included yet: TYF needs a full '
                        'month of entries first.'
                  : 'Everyday spending is based on ${forecast.historyMonths} '
                        'month${forecast.historyMonths == 1 ? '' : 's'} so far.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What a usual month looks like from here on.
class TypicalMonthCard extends StatelessWidget {
  const TypicalMonthCard({super.key, required this.forecast});
  final CashFlowForecast forecast;

  @override
  Widget build(BuildContext context) {
    final t = forecast.typical;
    final theme = Theme.of(context);
    Widget row(String label, int paise, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: bold
                  ? theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    )
                  : theme.textTheme.bodyMedium,
            ),
          ),
          Text(
            _signed(paise),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: paise > 0 ? FinanceColors.incomeOf(context) : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    return AnalyticsPanel(
      icon: AppIcons.receiptLongOutlined,
      title: 'A typical month',
      child: Column(
        children: [
          row('Income', t.income),
          row('Bills and EMIs', -t.fixed),
          row(
            'Everyday spending (recent average)',
            -t.everyday,
          ),
          if (t.invested > 0) row('Saved and invested', -t.invested),
          if (t.goals > 0) row('Put aside for goals', -t.goals),
          const Divider(),
          row('Left each month', t.net, bold: true),
        ],
      ),
    );
  }
}

/// EMIs ending, yearly payments, goals reached.
class ChangesAheadCard extends StatelessWidget {
  const ChangesAheadCard({super.key, required this.forecast});
  final CashFlowForecast forecast;

  @override
  Widget build(BuildContext context) {
    if (forecast.events.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return AnalyticsPanel(
      icon: AppIcons.flagOutlined,
      title: 'Changes ahead',
      child: Column(
        children: [
          for (final e in forecast.events)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(e.label, style: theme.textTheme.bodyMedium),
                  ),
                  Text(
                    e.paise == null
                        ? _monYear.format(e.month)
                        : '${_mon.format(e.month)} · ${_signed(e.paise!)}'
                              '${e.monthly ? '/mo' : ''}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: e.paise == null
                          ? null
                          : e.paise! > 0
                          ? FinanceColors.incomeOf(context)
                          : FinanceColors.expenseOf(context),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Repeating payments due in the next 30 days.
class Next30DaysCard extends StatelessWidget {
  const Next30DaysCard({super.key, required this.forecast});
  final CashFlowForecast forecast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AnalyticsPanel(
      icon: AppIcons.eventRounded,
      title: 'Next 30 days',
      child: forecast.upcoming.isEmpty
          ? Text(
              'No repeating payments due. Set Repeat on rent, EMIs or SIPs '
              'to see them here.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          : Column(
              children: [
                for (final p in forecast.upcoming)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 56,
                          child: Text(
                            _day.format(p.date),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            p.left == null
                                ? p.name
                                : '${p.name} · ${p.left} left after this',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          _signed(p.paise),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: p.paise > 0
                                ? FinanceColors.incomeOf(context)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// "Can we afford it?": an amount and a month, answered from [forecast].
Future<void> showAffordSheet(
  BuildContext context,
  CashFlowForecast forecast,
) => showAppSheet<void>(
  context: context,
  builder: (_) => _AffordSheet(forecast: forecast),
);

class _AffordSheet extends StatefulWidget {
  const _AffordSheet({required this.forecast});
  final CashFlowForecast forecast;

  @override
  State<_AffordSheet> createState() => _AffordSheetState();
}

class _AffordSheetState extends State<_AffordSheet> {
  final _amount = TextEditingController();
  late DateTime _month = widget.forecast.months.first.month;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final paise = parsePaise(_amount.text);
    final answer = paise == null || paise <= 0
        ? null
        : widget.forecast.canAfford(paise, _month);
    final good = FinanceColors.incomeOf(context);
    final bad = FinanceColors.expenseOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Can we afford it?',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpace.md),
          AppTextField(
            controller: _amount,
            autofocus: true,
            label: 'Amount',
            prefixText: '₹ ',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d,.]')),
            ],
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpace.md),
          Text(
            'When',
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in widget.forecast.months)
                ChoiceChip(
                  label: Text(_mon.format(m.month)),
                  selected: m.month == _month,
                  onSelected: (_) => setState(() => _month = m.month),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          if (answer != null)
            Container(
              padding: const EdgeInsets.all(AppSpace.lg),
              decoration: BoxDecoration(
                color: (answer.ok ? good : bad).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    answer.ok
                        ? 'Yes, in ${_mon.format(_month)}'
                        : 'Not in ${_mon.format(_month)}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    answer.ok
                        ? 'You’d still have about '
                              '${Money.format(answer.leftPaise)} left that month.'
                        : answer.leftPaise < 0
                        ? 'Short by about ${Money.format(-answer.leftPaise)}. '
                              '${answer.earliest == null ? 'Not within the next 12 months.' : '${_monYear.format(answer.earliest!)} is the earliest month that works.'}'
                        : 'It would leave a later month short. '
                              '${answer.earliest == null ? 'Not within the next 12 months.' : '${_monYear.format(answer.earliest!)} is the earliest month that works.'}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpace.sm),
          Text(
            'An estimate from your forecast. Nothing is saved.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
