import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/design/design.dart';
import 'setup_primitives.dart';

/// Account choices in step 2, mapped to the app's fixed account names.
const setupAccountChoices = [
  (
    account: 'Cash',
    label: 'Cash',
    description: 'Physical cash on hand',
    icon: PhosphorIconsFill.money,
    color: Color(0xFF1E9E74),
  ),
  (
    account: 'Bank account',
    label: 'Bank account',
    description: 'Savings or checking account',
    icon: PhosphorIconsFill.bank,
    color: Color(0xFF2496C4),
  ),
  (
    account: 'Wallet',
    label: 'Digital wallet',
    description: 'Paytm, PhonePe, or e-wallet',
    icon: PhosphorIconsFill.wallet,
    color: Color(0xFF7C5CE6),
  ),
  (
    account: 'Credit card',
    label: 'Credit card',
    description: 'Track card dues & spends',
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
    required this.onSubmit,
  });

  final Set<String> picked;
  final Map<String, TextEditingController> balances;
  final ValueChanged<String> onToggle;
  final VoidCallback onBalanceChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < setupAccountChoices.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Builder(
            builder: (_) {
              final c = setupAccountChoices[i];
              return SetupAccountCard(
                label: c.label,
                description: c.description,
                icon: c.icon,
                color: c.color,
                isCard: c.account == 'Credit card',
                selected: picked.contains(c.account),
                balance: balances[c.account]!,
                onTap: () => onToggle(c.account),
                onBalanceChanged: onBalanceChanged,
                onSubmit: onSubmit,
              );
            },
          ),
        ],
      ],
    );
  }
}

class SetupAccountCard extends StatelessWidget {
  const SetupAccountCard({
    super.key,
    required this.label,
    required this.description,
    required this.icon,
    required this.color,
    required this.isCard,
    required this.selected,
    required this.balance,
    required this.onTap,
    required this.onBalanceChanged,
    required this.onSubmit,
  });

  final String label;
  final String description;
  final IconData icon;
  final Color color;
  final bool isCard;
  final bool selected;
  final TextEditingController balance;
  final VoidCallback onTap;
  final VoidCallback onBalanceChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    final fieldLabel = isCard
        ? 'Outstanding balance (optional)'
        : 'Starting balance (optional)';

    return SetupPanel(
      selected: selected,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            checked: selected,
            label: selected ? '$label, selected' : '$label, $description',
            excludeSemantics: true,
            onTap: onTap,
            child: Row(
              children: [
                SetupIconSquare(icon, color, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (!selected) ...[
                        const SizedBox(height: 2),
                        Text(
                          description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox.square(
                  dimension: 36,
                  child: Checkbox(
                    value: selected,
                    onChanged: (_) => onTap(),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fieldLabel,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        AppTextField(
                          controller: balance,
                          autofocus: false,
                          keyboardType: TextInputType.number,
                          inputFormatters: const [IndianDigitsFormatter()],
                          textInputAction: TextInputAction.done,
                          onChanged: (_) => onBalanceChanged(),
                          onFieldSubmitted: (_) => onSubmit(),
                          hint: '0.00',
                          prefixText: '₹ ',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
