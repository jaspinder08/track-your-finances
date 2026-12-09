import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../data/entry.dart';
import '../data/entry_repository.dart';
import '../../../core/design/app_icons.dart';

/// Wraps an entry row with swipe actions:
/// swipe left → delete, swipe right → duplicate to today.
class SwipeEntry extends ConsumerWidget {
  const SwipeEntry({super.key, required this.entry, required this.child});
  final Entry entry;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    Widget bg(Alignment at, Color color, IconData icon, String label) =>
        Container(
          color: color.withValues(alpha: 0.18),
          alignment: at,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        );

    return Dismissible(
      key: ValueKey('swipe-${entry.id}'),
      background: bg(
        Alignment.centerLeft,
        scheme.primary,
        AppIcons.copyRounded,
        'Duplicate',
      ),
      secondaryBackground: bg(
        Alignment.centerRight,
        FinanceColors.expenseOf(context),
        AppIcons.deleteOutlineRounded,
        'Delete',
      ),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          // Duplicate keeps the row in place.
          HapticFeedback.lightImpact();
          await duplicateEntry(context, ref, entry);
          return false;
        }
        // No Undo bar in TYF, so deleting asks first.
        return confirmDeleteEntry(context, entry);
      },
      onDismissed: (_) => deleteEntry(context, ref, entry),
      child: child,
    );
  }
}

/// Asks before deleting [entry]. Returns true if the user confirmed.
Future<bool> confirmDeleteEntry(BuildContext context, Entry entry) async {
  final name = entry.data.name ?? entry.data.category ?? 'this entry';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete transaction?'),
      content: Text('"$name" will be removed from TYF.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(
            foregroundColor: FinanceColors.expenseOf(ctx),
          ),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Deletes [entry] (callers confirm first, see [confirmDeleteEntry]).
Future<void> deleteEntry(
  BuildContext context,
  WidgetRef ref,
  Entry entry,
) async {
  HapticFeedback.mediumImpact();
  await ref.read(entriesProvider.notifier).delete(entry.id);
}

/// Adds a copy of [entry] dated today.
Future<void> duplicateEntry(
  BuildContext context,
  WidgetRef ref,
  Entry entry,
) async {
  await ref.read(entriesProvider.notifier).duplicate(entry);
}
