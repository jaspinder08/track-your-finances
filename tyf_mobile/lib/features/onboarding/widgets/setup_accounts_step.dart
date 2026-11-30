import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import 'setup_primitives.dart';

/// Account choices in step 2, mapped to the app's fixed account names.
const setupAccountChoices = [
  (
    account: 'Cash',
    label: 'Cash',
    icon: PhosphorIconsFill.money,
    color: Color(0xFF1E9E74),
  ),
  (
    account: 'Bank account',
    label: 'Bank account',
    icon: PhosphorIconsFill.bank,
    color: Color(0xFF2496C4),
  ),
  (
    account: 'Wallet',
    label: 'UPI wallet',
    icon: PhosphorIconsFill.wallet,
    color: Color(0xFF7C5CE6),
  ),
  (
    account: 'Credit card',
    label: 'Credit card',
    icon: PhosphorIconsFill.creditCard,
    color: Color(0xFFE0457B),
  ),
];

class SetupAccountsStep extends StatelessWidget {
  const SetupAccountsStep({
    super.key,
    required this.picked,
    required this.balances,
    required this.onToggle,
    required this.onBalanceChanged,
  });

  final Set<String> picked;
  final Map<String, TextEditingController> balances;
  final ValueChanged<String> onToggle;
  final VoidCallback onBalanceChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final c in setupAccountChoices) ...[
          SetupAccountCard(
            label: c.label,
            icon: c.icon,
            color: c.color,
            isCard: c.account == 'Credit card',
            selected: picked.contains(c.account),
            balance: balances[c.account]!,
            onTap: () => onToggle(c.account),
            onBalanceChanged: onBalanceChanged,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class SetupAccountCard extends StatelessWidget {
  const SetupAccountCard({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.isCard,
    required this.selected,
    required this.balance,
    required this.onTap,
    required this.onBalanceChanged,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool isCard;
  final bool selected;
  final TextEditingController balance;
  final VoidCallback onTap;
  final VoidCallback onBalanceChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    final amount = parseRupees(balance.text);
    final what = isCard ? 'Amount owed' : 'Starting balance';
    final subtitle = !selected
        ? 'Tap to add'
        : '$what ${Money.format(amount * 100)}';

    return SetupPanel(
      selected: selected,
      onTap: onTap,
      child: Column(
        children: [
          Semantics(
            button: true,
            checked: selected,
            label: '$label, $subtitle',
            excludeSemantics: true,
            onTap: onTap,
            child: Row(
              children: [
                SetupIconSquare(icon, color),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox.square(
                  dimension: 48,
                  child: Checkbox(
                    value: selected,
                    onChanged: (_) => onTap(),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    side: BorderSide(color: scheme.outline, width: 1.5),
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !selected
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AppTextField(
                      controller: balance,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [IndianDigitsFormatter()],
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => onBalanceChanged(),
                      label: '$what (optional)',
                      prefixText: '₹ ',
                      isDense: true,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
