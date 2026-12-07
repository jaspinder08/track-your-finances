import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/design.dart';
import '../../core/widgets/inner_app_bar.dart';

/// A short guide to the app, one card per idea.
class HowToScreen extends StatelessWidget {
  const HowToScreen({super.key});

  static const _steps = [
    (
      '➕',
      'Add what you spend or earn',
      'Tap the big + at the bottom. Pick Expense, Income or Transfer, type '
          'the amount, choose a category and save. Use "Save & add another" '
          'for several in a row.',
    ),
    (
      '📅',
      'See your days on the calendar',
      'The Calendar tab shows what went in and out each day. Tap a day to '
          'see, edit or delete its entries.',
    ),
    (
      '🧾',
      'Find any transaction',
      'The Transactions tab lists everything, newest first. Search by name, '
          'category or amount, and filter by type. Swipe left to delete, '
          'right to copy it to today.',
    ),
    (
      '💳',
      'Check your accounts',
      'Tap the balance pill in the top header (or Accounts in the menu) to '
          'view or adjust your Cash, Bank, Digital wallet and Credit card balances.',
    ),
    (
      '🎯',
      'Set monthly & category budgets',
      'On the Budgets tab, set an overall monthly limit (with optional '
          'monthly repeat) and add category limits where you want tighter control.',
    ),
    (
      '🗂️',
      'Make categories yours',
      'Open Categories from the menu (or Manage on Budgets) to add, rename or '
          're-emoji categories and their sub-categories. Past entries follow a rename.',
    ),
    (
      '🔁',
      'Repeat regular payments',
      'Turn on Repeat when adding rent, a subscription or your salary. TYF '
          'adds it again on each due date.',
    ),
    (
      '💬',
      'Review bank SMS (Android)',
      'Turn on Read bank SMS in Settings → SMS Tracking or tap Scan SMS on '
          'Calendar to review detected payments before importing them.',
    ),
    (
      '📊',
      'Read your analytics & insights',
      'The Analytics tab shows your savings, category breakdown, income vs '
          'expense and trends across Monthly, 6 Months, Yearly and Custom ranges.',
    ),
    (
      '🏁',
      'Save for goals',
      'Open Savings goals from the menu to save towards a trip, a phone or an '
          'emergency fund, and track how close you are.',
    ),
    (
      '💾',
      'Keep your data safe',
      'Tap your name at the top of the menu to open Profile. From there you '
          'can create an encrypted Backup & Restore file, export CSV, or share PDF reports.',
    ),
    (
      '🎨',
      'Personalise appearance',
      'Open Settings → Appearance to switch between System, Light and Dark '
          'modes and pick your accent colour.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: const InnerAppBar(title: Text('How to use TYF')),
      body: ListView.separated(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: _steps.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final (emoji, title, body) = _steps[i];
          return FadeSlideIn(
            index: i,
            child: AppCard(
              radius: AppTheme.radius,
              showShadow: false,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg,
                vertical: AppSpace.md,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconBadge.emoji(emoji, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i + 1}. $title',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          body,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
