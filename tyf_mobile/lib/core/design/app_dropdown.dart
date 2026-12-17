import 'package:flutter/material.dart';

import 'app_icons.dart';
import 'surface.dart';
import 'tokens.dart';

/// Reusable dropdown field matching [AppTextField]'s hairline borders and fill.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.label,
    this.hint,
    this.prefixIcon,
    this.validator,
    this.isExpanded = true,
  });

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final String? label;
  final String? hint;
  final Widget? prefixIcon;
  final FormFieldValidator<T>? validator;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.hero),
      borderSide: BorderSide(color: c, width: w),
    );

    return DropdownButtonFormField<T>(
      value: value,
      items: items,
      onChanged: onChanged,
      validator: validator,
      isExpanded: isExpanded,
      borderRadius: BorderRadius.circular(AppRadius.hero),
      dropdownColor: scheme.isLight
          ? scheme.surface
          : scheme.surfaceContainerHigh,
      icon: Icon(
        AppIcons.expandMoreRounded,
        size: 18,
        color: scheme.onSurfaceVariant,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: prefixIcon,
        filled: true,
        fillColor: scheme.cardFill(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        border: border(scheme.cardBorder, 0.75),
        enabledBorder: border(scheme.cardBorder, 0.75),
        focusedBorder: border(scheme.primary, 1.2),
        errorBorder: border(scheme.error, 0.75),
        focusedErrorBorder: border(scheme.error, 1.2),
      ),
    );
  }
}
