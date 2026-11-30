import 'package:flutter/material.dart';

import '../../../core/design/design.dart';
import 'setup_primitives.dart';

class SetupNameStep extends StatelessWidget {
  const SetupNameStep({
    super.key,
    required this.controller,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SetupFieldLabel('Your first name'),
        AppTextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          maxLength: 30,
          onFieldSubmitted: (_) => onSubmit(),
          helperText: 'Shown on your home screen and in monthly reports.',
        ),
      ],
    );
  }
}
