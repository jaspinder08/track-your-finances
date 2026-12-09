import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/design/design.dart';
import '../onboarding/data/setup_prefs.dart';
import 'backup_controller.dart';
import 'backup_encryption.dart';
import 'backup_key_manager.dart';
import 'backup_snapshot.dart';

/// Makes sure this phone has a backup key, asking the user once for a
/// recovery passphrase if it doesn't. Returns false if they cancel.
Future<bool> ensureBackupKey(
  BuildContext context,
  BackupKeyManager keyManager,
) async {
  if (await keyManager.isConfigured()) return true;
  if (!context.mounted) return false;
  final passphrase = await promptBackupPassword(
    context,
    creating: true,
    title: 'Set a recovery passphrase',
    subtitle:
        'TYF encrypts your backups with a key kept on this phone. To restore '
        'them on a new phone you will need this passphrase. Keep it somewhere '
        'safe: TYF cannot recover it.',
  );
  if (passphrase == null) return false;
  await keyManager.setupRecoveryPassphrase(passphrase);
  return true;
}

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

Map<String, Object?> _recoveryWrapOf(Uint8List bytes) {
  final envelope = jsonDecode(utf8.decode(bytes));
  final wrap = envelope is Map ? envelope['recoveryWrap'] : null;
  if (wrap is! Map) throw const FormatException('Invalid backup envelope.');
  return Map<String, Object?>.from(wrap);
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
        title: 'Unlock backup',
        subtitle:
            'This backup is encrypted. Enter its recovery passphrase or password.',
      );
      if (password == null || !context.mounted) return false;
      snapshot = await controller.repository.codec.decode(bytes, password);
      if (info.formatVersion == 2) {
        // A new phone: keep using this backup's key so future backups open
        // with the same recovery passphrase. Its safety copy then uses that
        // key instead of the passphrase.
        await keyManager.adoptFromBackup(_recoveryWrapOf(bytes), password);
      } else {
        legacyPassword = password;
      }
    }
  }

  final encryptedSafety =
      legacyPassword != null || await keyManager.isConfigured();
  if (!context.mounted) return false;
  if (!await confirmBackupRestorePreview(
    context,
    snapshot,
    encryptedSafety: encryptedSafety,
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
    debugPrint('Backup operation failed: $error');
    if (!context.mounted) return;
    await showErrorDialog(context, title: 'That didn\'t work', error: error);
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
