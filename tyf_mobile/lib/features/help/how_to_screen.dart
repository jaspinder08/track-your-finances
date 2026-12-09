import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/widgets/inner_app_bar.dart';

/// A short guide to the app, one card per idea.
class HowToScreen extends StatelessWidget {
  const HowToScreen({super.key});

  static const _steps = [
    (
      AppIcons.addRounded,
      'Add what you spend or earn',
      'Tap the + at the bottom. Pick Expense, Income or Transfer, type the '
          'amount, choose a category and save. Use "Save & add another" for '
          'several in a row.',
    ),
    (
      AppIcons.calendarMonthOutlined,
      'See your days on the calendar',
      'The Calendar tab shows what went in and out each day. Tap a day to '
          'see, edit or delete its entries.',
    ),
    (
      AppIcons.receiptLongOutlined,
      'Find any transaction',
      'The Transactions tab lists everything, newest first. Search by name, '
          'category or amount, and filter by type. Swipe left to delete (TYF '
          'asks first), or right to copy it to today.',
    ),
    (
      AppIcons.accountBalanceWalletOutlined,
      'Check your accounts',
      'Tap the balance in the header to see Cash, Bank account, Savings, '
          'Credit card and Wallet balances, and correct any of them.',
    ),
    (
      AppIcons.trackChangesRounded,
      'Set monthly and category budgets',
      'On the Budgets tab, set an overall limit for the month (it can repeat '
          'every month) and add category limits where you want tighter '
          'control.',
    ),
    (
      AppIcons.gridViewRounded,
      'Make categories yours',
      'Open Categories in Profile & Settings (or Manage on Budgets) to add, '
          'rename or change the icon of categories and subcategories. Past '
          'entries follow a rename.',
    ),
    (
      AppIcons.repeatRounded,
      'Repeat regular payments',
      'Turn on Repeat when adding rent, a subscription or your salary. TYF '
          'adds it again on each due date.',
    ),
    (
      AppIcons.chatText,
      'Review bank SMS (Android)',
      'Turn on Read bank SMS in Settings, then tap the SMS button in the '
          'header to review detected payments before adding them.',
    ),
    (
      AppIcons.insightsOutlined,
      'Read your analytics',
      'The Analytics tab shows your savings, spending by category, income '
          'vs expense and trends for a month, 6 months, a year or any range.',
    ),
    (
      AppIcons.flagOutlined,
      'Save for goals',
      'Open Savings goals in Profile & Settings to save towards a trip, a '
          'phone or an emergency fund, and see how close you are.',
    ),
    (
      AppIcons.databaseOutlined,
      'Keep your data safe',
      'Backup & Restore (in Profile & Settings) keeps encrypted backups on '
          'the phone and, if you connect Google, in your Google Drive. Keep '
          'your recovery passphrase somewhere safe.',
    ),
    (
      AppIcons.paletteOutlined,
      'Make it look your way',
      'Settings → Theme & accent colour switches between System, Light and '
          'Dark and lets you pick an accent colour.',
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
          final (icon, title, body) = _steps[i];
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
                  IconBadge.icon(
                    icon,
                    color: theme.colorScheme.primary,
                    size: 40,
                  ),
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
