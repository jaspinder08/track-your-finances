import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/error_dialog.dart';
import '../../couple/data/couple_controller.dart';
import '../../couple/data/sync_service.dart';

/// Settings › Privacy › "Delete account & cloud data". Google Play requires
/// an in-app way to delete the cloud account Couple Mode creates.
Future<void> confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
  final sharing = ref.read(coupleProvider).isCouple;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Delete account & cloud data?'),
      content: Text(
        'This permanently deletes your TYF cloud account (used only for '
        'Couple Mode) and your invite codes. '
        '${sharing ? 'You’ll stop sharing. If your partner is still in the '
                  'workspace, the shared entries stay with them; if you’re '
                  'the last one, the shared workspace and all its entries '
                  'are deleted from the cloud.' : 'Any shared workspace you '
                  'were the last member of is deleted from the cloud.'}'
        '\n\nEverything on this phone stays, so you can keep using TYF in '
        'Personal Mode. To remove it too, uninstall the app. Drive backups '
        'live in your own Google Drive: delete them in Drive › Settings › '
        'Manage apps › TYF › Delete hidden app data.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(d).colorScheme.error,
            foregroundColor: Theme.of(d).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    if (sharing) {
      // Make sure this phone has the latest shared entries before leaving.
      try {
        await ref.read(syncProvider.notifier).syncNow();
      } catch (_) {}
    }
    final done = await ref.read(coupleProvider.notifier).deleteAccount();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          done
              ? 'Your cloud account and data were deleted.'
              : 'Cloud data deleted. Sign in again to finish deleting the '
                    'account.',
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      await showErrorDialog(
        context,
        title: 'Couldn’t delete your account',
        error: e,
      );
    }
  }
}
