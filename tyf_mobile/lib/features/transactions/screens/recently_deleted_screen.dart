import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/inner_app_bar.dart';
import '../../couple/data/members.dart';
import '../data/entry.dart';
import '../data/entry_repository.dart';

/// How long deleted entries can be brought back.
const recentlyDeletedDays = 30;

/// Entries deleted in the last [recentlyDeletedDays] days, newest first.
/// Pure so it can be tested without a database.
List<Entry> recentlyDeleted(List<Entry> rows, DateTime now) {
  final since = now.toUtc().subtract(const Duration(days: recentlyDeletedDays));
  return [
    for (final e in rows)
      if (e.isDeleted && e.updatedAt.isAfter(since)) e,
  ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
}

/// Re-reads whenever the live list changes (a delete or a restore).
final recentlyDeletedProvider = FutureProvider<List<Entry>>((ref) async {
  ref.watch(entriesProvider);
  final rows = await ref.watch(entryRepositoryProvider).allRows();
  return recentlyDeleted(rows, DateTime.now());
});

/// Deleted entries from the last 30 days, each with a Restore button.
class RecentlyDeletedScreen extends ConsumerWidget {
  const RecentlyDeletedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final deleted = ref.watch(recentlyDeletedProvider);
    final members = ref.watch(membersProvider);
    final when = DateFormat('d MMM, h:mm a');
    return Scaffold(
      appBar: const InnerAppBar(title: Text('Recently deleted')),
      body: deleted.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => LoadErrorState(
          title: 'Couldn’t load deleted entries',
          onRetry: () => ref.invalidate(recentlyDeletedProvider),
        ),
        data: (list) => list.isEmpty
            ? const EmptyState(
                icon: AppIcons.deleteOutlineRounded,
                title: 'Nothing deleted recently',
                message:
                    'Entries you delete stay here for $recentlyDeletedDays '
                    'days, so you can bring them back.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Text(
                    'Deleted entries stay here for $recentlyDeletedDays days.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final e in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${e.title} · ${Money.format(e.amountPaise)}',
                      ),
                      subtitle: Text(
                        '${e.type.label} · deleted '
                        '${when.format(e.updatedAt.toLocal())}'
                        '${members.shared ? ' by ${members.label(e.updatedBy)}' : ''}',
                      ),
                      trailing: TextButton(
                        onPressed: () =>
                            ref.read(entriesProvider.notifier).restore(e.id),
                        child: const Text('Restore'),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
