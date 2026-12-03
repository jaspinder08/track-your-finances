import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/app_icons.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../core/widgets/option_row.dart';
import '../onboarding/data/setup_prefs.dart';
import 'backup_controller.dart';
import 'backup_snapshot.dart';

class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key, this.restoreOnly = false});

  final bool restoreOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(backupControllerProvider);
    final controller = ref.read(backupControllerProvider.notifier);
    final saved = controller.lastSavedAt?.toLocal();
    final pending = controller.recoveryPending;
    final color = Theme.of(context).colorScheme.primary;
    return PopScope(
      canPop: !busy && !pending,
      child: Scaffold(
        appBar: const InnerAppBar(title: Text('Backup & Restore')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (pending)
              OptionRow(
                icon: AppIcons.databaseOutlined,
                color: color,
                title: 'Finish restore recovery',
                subtitle: 'Retry applying the restored settings.',
                onTap: busy ? null : () => _recover(context, controller),
              )
            else ...[
              if (!restoreOnly) ...[
                Text(
                  saved == null
                      ? 'No verified backup saved yet'
                      : 'Last verified backup · ${DateFormat.yMMMd().add_jm().format(saved)}',
                ),
                OptionRow(
                  icon: AppIcons.downloadRounded,
                  color: color,
                  title: 'Save backup file',
                  subtitle: 'Choose where to save an encrypted backup',
                  onTap: busy ? null : () => _export(context, controller),
                ),
                OptionRow(
                  icon: AppIcons.cloudUploadOutlined,
                  color: color,
                  title: 'Share backup file',
                  subtitle: 'Send an encrypted copy using the share sheet',
                  onTap: busy
                      ? null
                      : () => _export(context, controller, share: true),
                ),
              ],
              OptionRow(
                icon: AppIcons.databaseOutlined,
                color: color,
                title: 'Restore from file',
                subtitle: 'Preview an encrypted TYF backup',
                onTap: busy ? null : () => _restore(context, controller),
              ),
            ],
            FutureBuilder(
              future: controller.repository.files.latestSafetyFile(),
              builder: (context, snapshot) => snapshot.data == null
                  ? const SizedBox.shrink()
                  : OptionRow(
                      icon: AppIcons.downloadRounded,
                      color: color,
                      title: 'Share pre-restore backup',
                      subtitle:
                          'Encrypted with the password used for that restore',
                      onTap: busy
                          ? null
                          : () => _run(
                              context,
                              controller,
                              () => controller.repository.files.shareSafety(
                                _shareOrigin(context),
                              ),
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export(
    BuildContext context,
    BackupController controller, {
    bool share = false,
  }) => _run(context, controller, () async {
    final password = await _password(context, creating: true);
    if (password == null || !context.mounted) return;
    if (await controller.export(
          password,
          share: share,
          origin: _shareOrigin(context),
        ) &&
        context.mounted) {
      _message(context, 'Backup saved and verified.');
    }
  });

  Future<void> _restore(
    BuildContext context,
    BackupController controller,
  ) async {
    var restored = false;
    await _run(context, controller, () async {
      final repository = controller.repository;
      final bytes = await repository.files.pick();
      if (bytes == null || !context.mounted) return;
      final password = await _password(context);
      if (password == null || !context.mounted) return;
      final snapshot = await repository.codec.decode(bytes, password);
      if (!context.mounted || !await _confirmRestore(context, snapshot)) return;
      await controller.restore(snapshot, password);
      restored = true;
    });
    if (restored && context.mounted) _finishRestore(context);
  }

  Future<void> _recover(
    BuildContext context,
    BackupController controller,
  ) async {
    var recovered = false;
    await _run(context, controller, () async {
      await controller.recover();
      recovered = true;
    });
    if (!recovered || !context.mounted) return;
    if (restoreOnly &&
        SetupKeys.isComplete(controller.repository.preferences)) {
      Navigator.pop(context, true);
    } else {
      _message(context, 'Restore recovery finished.');
    }
  }

  void _finishRestore(BuildContext context) {
    if (restoreOnly) {
      Navigator.pop(context, true);
    } else {
      _message(context, 'Backup restored.');
    }
  }

  Future<bool> _confirmRestore(
    BuildContext context,
    BackupSnapshot snapshot,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore preview'),
        content: SingleChildScrollView(
          child: Text(
            [
              'Created ${DateFormat.yMMMd().add_jm().format(snapshot.createdAt.toLocal())}',
              '${snapshot.transactionCount} transactions and transfers',
              '${snapshot.accountCount} accounts',
              '${snapshot.liveRows('category_budgets').length} budgets and templates',
              '${snapshot.liveRows('user_categories').length} categories',
              '${snapshot.goalCount} savings goals',
              '',
              'Restoring replaces the current ledger and portable settings. '
                  'TYF will first save and verify an encrypted safety copy on this device '
                  'using the password you just entered.',
            ].join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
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

  Future<String?> _password(BuildContext context, {bool creating = false}) =>
      showDialog<String>(
        context: context,
        builder: (_) => _BackupPasswordDialog(creating: creating),
      );

  Rect? _shareOrigin(BuildContext context) {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  Future<void> _run(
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
      _message(context, message);
    }
  }

  void _message(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({required this.creating});
  final bool creating;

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
      widget.creating ? 'Protect your backup' : 'Enter backup password',
    ),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.creating)
              const Text(
                'Use a unique password and keep it somewhere safe. '
                'TYF cannot recover it.',
              ),
            TextFormField(
              controller: _password,
              autofocus: true,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Password'),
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
            if (widget.creating)
              TextFormField(
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Confirm password',
                ),
                validator: (value) =>
                    value == _password.text ? null : 'Passwords do not match',
              ),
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
