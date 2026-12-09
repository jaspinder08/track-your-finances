import 'package:flutter/material.dart';

import '../utils/errors.dart';

/// Tells the user an action failed. TYF doesn't use snackbars, so failures
/// that aren't tied to a form field are shown here.
Future<void> showErrorDialog(
  BuildContext context, {
  required String title,
  Object? error,
  String? message,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message ?? (error == null ? '' : friendlyError(error))),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
