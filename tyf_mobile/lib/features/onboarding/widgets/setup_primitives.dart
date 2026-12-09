import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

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
    this.skipLabel = 'Skip',
    this.continueLabel = 'Continue',
    this.busy = false,
  });

  final int step;
  final int total;
  final String heading;
  final String hint;
  final VoidCallback onBack;
  final VoidCallback? onSkip;
  final String skipLabel;
  final VoidCallback? onContinue;
  final String continueLabel;
  final bool busy;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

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
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: onBack,
                        tooltip: 'Back',
                        icon: const Icon(PhosphorIconsRegular.caretLeft),
                      ),
                    ),
                    Semantics(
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
                    if (onSkip != null || step != 1)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: onSkip,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            foregroundColor: scheme.onSurfaceVariant,
                          ),
                          child: Text(skipLabel),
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
                            borderRadius: BorderRadius.circular(AppRadius.xs),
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
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(heading, style: setupHeadingStyle(context)),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      hint,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    child,
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: keyboardOpen
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: SetupButton(
                        label: continueLabel,
                        onPressed: onContinue,
                        busy: busy,
                      ),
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

/// A selectable panel backed by [AppCard]: hairline border, subtle primary border when selected.
class SetupPanel extends StatelessWidget {
  const SetupPanel({
    super.key,
    required this.child,
    this.selected = false,
    this.onTap,
    this.padding,
  });
  final Widget child;
  final bool selected;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      onTap: onTap,
      radius: AppRadius.cardLarge,
      showShadow: false,
      borderColor: selected ? scheme.primary : scheme.cardBorder,
      borderWidth: selected ? 1.2 : 0.75,
      padding: padding ?? const EdgeInsets.all(AppSpace.lg),
      child: child,
    );
  }
}

class SetupIconSquare extends StatelessWidget {
  const SetupIconSquare(this.icon, this.color, {super.key, this.size = 40});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    child: Icon(icon, color: color, size: size * 0.52),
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
