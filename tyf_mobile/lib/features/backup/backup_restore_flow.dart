import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/design/design.dart';
import '../onboarding/data/setup_prefs.dart';
import 'backup_controller.dart';
import 'backup_encryption.dart';
import 'backup_key_manager.dart';
import 'backup_snapshot.dart';

String formatBackupDate(DateTime dt) =>
    DateFormat.yMMMd().add_jm().format(dt.toLocal());

String formatBackupSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

Future<String?> promptBackupPassword(
  BuildContext context, {
  bool creating = false,
  String? title,
  String? subtitle,
}) => showDialog<String>(
  context: context,
  builder: (_) => _BackupPasswordDialog(
    creating: creating,
    title: title,
    subtitle: subtitle,
  ),
);

Future<bool> confirmBackupRestorePreview(
  BuildContext context,
  BackupSnapshot snapshot, {
  bool encryptedSafety = false,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Restore preview'),
      content: SingleChildScrollView(
        child: Text(
          [
            'Created ${formatBackupDate(snapshot.createdAt)}',
            'Schema v${snapshot.sourceSchemaVersion}',
            if (snapshot.wasMigrated)
              '\nThis backup was created using an older version of TYF. It will be upgraded automatically during restoration.',
            '',
            '${snapshot.transactionCount} transactions',
            '${snapshot.transferCount} transfers',
            '${snapshot.accountCount} accounts',
            '${snapshot.goalCount} savings goals',
            '${snapshot.overallMonthlyBudgetCount} monthly overall budgets',
            '${snapshot.categoryBudgetCount} category budget allocations',
            '${snapshot.recurringBudgetCount} recurring budget templates',
            '${snapshot.customCategoryCount} custom categories',
            '',
            'Restoring replaces all existing local financial data and portable settings (it does not merge). '
                '${encryptedSafety ? "TYF will first save and verify an encrypted safety copy on this device." : "TYF will first save and verify a safety copy on this device."}',
          ].join('\n'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Replace and restore'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Shared format-check -> (optional legacy unlock) -> migrate -> preview ->
/// confirm -> atomic restore flow. Returns `true` if restored, `false` if cancelled.
Future<bool> restoreFromEncryptedBytes(
  BuildContext context, {
  required BackupController controller,
  required BackupKeyManager keyManager,
  required Uint8List bytes,
}) async {
  final info = inspectBackupFormat(bytes);
  BackupSnapshot? snapshot;
  String? legacyPassword;

  if (!info.requiresPassword) {
    snapshot = await controller.repository.codec.decodeUnencrypted(bytes);
  } else {
    final masterKey = await keyManager.readMasterKeyOrNull();
    if (masterKey != null) {
      try {
        snapshot = await controller.repository.codec.decode(
          bytes,
          '',
          masterKey: masterKey,
        );
      } catch (_) {
        snapshot = null;
      }
    }

    if (snapshot == null) {
      if (!context.mounted) return false;
      final password = await promptBackupPassword(
        context,
        title: 'Unlock legacy backup',
        subtitle:
            'This backup was created with password protection. Enter its password or recovery passphrase.',
      );
      if (password == null || !context.mounted) return false;
      snapshot = await controller.repository.codec.decode(bytes, password);
      legacyPassword = password;
    }
  }

  if (!context.mounted) return false;
  if (!await confirmBackupRestorePreview(
    context,
    snapshot,
    encryptedSafety: legacyPassword != null,
  )) {
    return false;
  }

  await controller.restore(snapshot, legacyPassword);
  await controller.repository.preferences.setBool(SetupKeys.complete, true);
  return true;
}

Future<void> runGuardedBackupAction(
  BuildContext context,
  BackupController controller,
  Future<void> Function() operation,
) async {
  try {
    await controller.run(operation);
  } catch (error) {
    if (!context.mounted) return;
    final message = switch (error) {
      final FormatException e => e.message,
      final PlatformException e => e.message ?? 'The file operation failed.',
      final StateError e => e.message,
      _ =>
        'Backup operation failed. Check available storage and file access.',
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
    );
  }
}

class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({
    required this.creating,
    this.title,
    this.subtitle,
  });

  final bool creating;
  final String? title;
  final String? subtitle;

  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.title ??
          (widget.creating ? 'Protect your backup' : 'Enter backup password'),
    ),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.subtitle != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(widget.subtitle!),
              )
            else if (widget.creating)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Use a unique password and keep it somewhere safe. '
                  'TYF cannot recover it.',
                ),
              ),
            AppTextField(
              controller: _password,
              autofocus: true,
              obscureText: true,
              label: 'Password',
              validator: (value) {
                final length = value?.runes.length ?? 0;
                if (length == 0) return 'Enter your password';
                if (length > 256) return 'Use at most 256 characters';
                if (widget.creating && (value?.trim().runes.length ?? 0) < 12) {
                  return 'Use at least 12 characters';
                }
                return null;
              },
            ),
            if (widget.creating) ...[
              const SizedBox(height: 12),
              AppTextField(
                obscureText: true,
                label: 'Confirm password',
                validator: (value) =>
                    value == _password.text ? null : 'Passwords do not match',
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, _password.text);
          }
        },
        child: const Text('Continue'),
      ),
    ],
  );
}
