import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/design.dart';

final _inr = NumberFormat.decimalPattern('en_IN');

int parseRupees(String s) =>
    int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Heading for setup screens: Manrope 800, 28px.
TextStyle setupHeadingStyle(BuildContext context) => TextStyle(
  fontFamily: 'Manrope',
  fontWeight: FontWeight.w800,
  fontSize: 28,
  height: 1.18,
  letterSpacing: -0.6,
  color: Theme.of(context).colorScheme.onSurface,
);

/// Back arrow, "Step X of 4", optional Skip, a 4-part progress bar, the
/// heading and hint, the step's content, and a Continue button pinned
/// above the keyboard.
class SetupStepShell extends StatelessWidget {
  const SetupStepShell({
    super.key,
    required this.step,
    required this.total,
    required this.heading,
    required this.hint,
    required this.onBack,
    required this.onContinue,
    required this.child,
    this.onSkip,
    this.continueLabel = 'Continue',
    this.busy = false,
  });

  final int step;
  final int total;
  final String heading;
  final String hint;
  final VoidCallback onBack;
  final VoidCallback? onSkip;
  final VoidCallback? onContinue;
  final String continueLabel;
  final bool busy;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduce = MediaQuery.of(context).disableAnimations;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    IconButton(
                      onPressed: onBack,
                      tooltip: 'Back',
                      icon: const Icon(PhosphorIconsRegular.caretLeft),
                    ),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          'Step $step of $total',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: onSkip == null && step == 1
                          ? null
                          : TextButton(
                              onPressed: onSkip,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                foregroundColor: scheme.onSurfaceVariant,
                              ),
                              child: const Text('Skip'),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < total; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: AnimatedContainer(
                          duration: reduce
                              ? Duration.zero
                              : const Duration(milliseconds: 260),
                          height: 5,
                          decoration: BoxDecoration(
                            color: i < step
                                ? scheme.primary
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(heading, style: setupHeadingStyle(context)),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      hint,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),
                    child,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SetupButton(
                label: continueLabel,
                onPressed: onContinue,
                busy: busy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-width 54px primary button.
class SetupButton extends StatelessWidget {
  const SetupButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return AppButton(
      label: label,
      height: 54,
      loading: busy,
      onPressed: onPressed,
    );
  }
}

/// A selectable panel backed by [AppCard]: hairline border, 1.5px accent when on.
class SetupPanel extends StatelessWidget {
  const SetupPanel({
    super.key,
    required this.child,
    this.selected = false,
    this.onTap,
  });
  final Widget child;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      onTap: onTap,
      radius: 14,
      showShadow: false,
      borderColor: selected ? scheme.primary : scheme.cardBorder,
      borderWidth: selected ? 1.5 : 0.75,
      // Keeps content still when the border thickens.
      padding: EdgeInsets.all(selected ? 15.25 : 16),
      child: child,
    );
  }
}

class SetupIconSquare extends StatelessWidget {
  const SetupIconSquare(this.icon, this.color, {super.key, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    child: Icon(icon, color: Colors.white, size: size * 0.5),
  );
}

class SetupFieldLabel extends StatelessWidget {
  const SetupFieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Formats digits with Indian grouping as you type: 125000 -> 1,25,000.
class IndianDigitsFormatter extends TextInputFormatter {
  const IndianDigitsFormatter({this.max = 99999999});
  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final n = int.parse(digits.length > 9 ? digits.substring(0, 9) : digits);
    if (n > max) return oldValue;
    final text = _inr.format(n);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
