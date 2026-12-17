import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../account/data/account.dart';
import '../accounts/data/account_repository.dart';
import '../backup/backup_controller.dart';
import '../transactions/data/entry_repository.dart';
import 'data/couple_controller.dart';
import 'data/sync_service.dart';
import 'data/workspace.dart';

/// Share with partner: invite, join, see who's in, disconnect.
class CoupleScreen extends ConsumerWidget {
  const CoupleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(coupleProvider);
    return Scaffold(
      appBar: const InnerAppBar(title: Text('Share with partner')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: s.isCouple ? [const _Shared()] : [const _Personal()],
      ),
    );
  }
}

String _myName(WidgetRef ref) =>
    (ref.read(localProfileNameProvider) ?? '').trim().isEmpty
    ? 'Partner'
    : ref.read(localProfileNameProvider)!.trim();

class _Personal extends ConsumerWidget {
  const _Personal();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final busy = ref.watch(coupleProvider).busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Track money together with your partner. You both see and edit '
          'the same entries, accounts, budgets and goals, on your own '
          'phones. It needs a Google sign-in for each of you.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        AppButton(
          label: 'Invite my partner',
          icon: AppIcons.shareRounded,
          loading: busy,
          onPressed: busy ? null : () => _invite(context, ref),
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'I have a code',
          variant: AppButtonVariant.text,
          onPressed: busy ? null : () => _join(context, ref),
        ),
      ],
    );
  }
}

class _Shared extends ConsumerWidget {
  const _Shared();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(coupleProvider);
    final ws = ref.watch(workspaceProvider).value;
    final sync = ref.watch(syncProvider);
    final when = DateFormat('d MMM, h:mm a');
    final partner = ws?.partnerOf(s.uid!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Shared workspace', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final m in ws?.members ?? const <String>[])
                Text(
                  '${ws!.names[m] ?? 'Member'}${m == s.uid ? ' (you)' : ''}',
                ),
              if (partner == null)
                Text(
                  'Waiting for your partner to join.',
                  style: theme.textTheme.bodySmall,
                ),
              const SizedBox(height: 8),
              Text(
                sync.syncing
                    ? 'Syncing…'
                    : sync.error != null
                    ? 'Not synced: ${sync.error}'
                    : sync.lastSyncedAt == null
                    ? 'Not synced yet'
                    : 'Synced ${when.format(sync.lastSyncedAt!)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: sync.error != null
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppButton(
          label: 'Sync now',
          icon: AppIcons.syncRounded,
          loading: sync.syncing,
          onPressed: sync.syncing
              ? null
              : () => ref.read(syncProvider.notifier).syncNow(),
        ),
        if (partner == null) ...[
          const SizedBox(height: 12),
          AppButton(
            label: 'Show invite code again',
            variant: AppButtonVariant.text,
            onPressed: () => _invite(context, ref),
          ),
        ],
        const SizedBox(height: 12),
        AppButton(
          label: 'Stop sharing',
          variant: AppButtonVariant.text,
          foregroundColor: theme.colorScheme.error,
          onPressed: () => _leave(context, ref),
        ),
      ],
    );
  }
}

/// Says whose Google account is about to be asked for, before the picker.
Future<bool> _explainSignIn(
  BuildContext context, {
  required bool joining,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Sign in with your Google account'),
      content: Text(
        joining
            ? 'Use your own Google account. It connects this phone to your '
                  'partner’s shared space.'
            : 'Use your own Google account. It creates your shared space. '
                  'Your partner signs in with their own account on their '
                  'phone after entering the code you send them.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Before the first invite: share everything so far, or only from today.
/// Null if cancelled. Not asked when there's nothing recorded yet.
Future<bool?> _askShareHistory(BuildContext context, WidgetRef ref) async {
  final entries = ref.read(entriesProvider).value ?? const [];
  if (entries.isEmpty) return true;
  return showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('What should your partner see?'),
      content: const Text(
        'All history shares every entry you’ve recorded so far.\n\n'
        'From today keeps your older entries on this phone only. Your '
        'account balances carry over, so both of you see the same totals.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('From today'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('All history'),
        ),
      ],
    ),
  );
}

Future<void> _invite(BuildContext context, WidgetRef ref) async {
  final wasCouple = ref.read(coupleProvider).isCouple;
  var shareHistory = true;
  if (!wasCouple) {
    final choice = await _askShareHistory(context, ref);
    if (choice == null || !context.mounted) return;
    shareHistory = choice;
  }
  if (ref.read(coupleAuthProvider).uid == null &&
      !await _explainSignIn(context, joining: false)) {
    return;
  }
  if (!context.mounted) return;
  try {
    final invite = await ref
        .read(coupleProvider.notifier)
        .invite(name: _myName(ref), shareHistory: shareHistory);
    if (invite == null || !context.mounted) return;
    // A new workspace starts with everything on this phone.
    if (!wasCouple) {
      await ref.read(syncEngineProvider)?.push(all: true);
    }
    if (!context.mounted) return;
    final code = formatInviteCode(invite.code);
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Your invite code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              code,
              style: Theme.of(d).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Your partner opens TYF → Profile → Share with partner → '
              'I have a code. It works once, for 48 hours.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Done'),
          ),
          FilledButton.icon(
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text:
                    'Join me on TYF so we can track our money together. '
                    'In TYF: Profile → Share with partner → I have a code, '
                    'and enter $code (works for 48 hours).',
              ),
            ),
            icon: const Icon(AppIcons.shareRounded),
            label: const Text('Send'),
          ),
        ],
      ),
    );
  } catch (e) {
    if (context.mounted) {
      await showErrorDialog(context, title: 'Couldn’t invite', error: e);
    }
  }
}

Future<void> _join(BuildContext context, WidgetRef ref) async {
  final c = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Enter invite code'),
      content: TextField(
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(hintText: 'XXXX-XXXX'),
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Join'),
        ),
      ],
    ),
  );
  c.dispose();
  if (code == null || normalizeInviteCode(code).length != 8) return;
  if (!context.mounted) return;

  // Ask before anything leaves this phone.
  final choice = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Your entries on this phone'),
      content: const Text(
        'Merge adds everything on this phone to the shared workspace, so '
        'your partner will see it.\n\nStart fresh keeps it only in a '
        'backup on this phone and starts from your partner’s data.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(d, 'fresh'),
          child: const Text('Start fresh'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, 'merge'),
          child: const Text('Merge'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  if (ref.read(coupleAuthProvider).uid == null &&
      !await _explainSignIn(context, joining: true)) {
    return;
  }
  if (!context.mounted) return;

  try {
    if (choice == 'fresh') {
      // Kept on this phone in case they want it back.
      await ref.read(autoBackupServiceProvider).runIfDue(force: true);
    }
    final ws = await ref
        .read(coupleProvider.notifier)
        .join(code: code, name: _myName(ref));
    if (ws == null) return;
    final engine = ref.read(syncEngineProvider)!;
    if (choice == 'fresh') {
      await engine.startFresh();
      ref.invalidate(accountsNotifierProvider);
      await ref.read(coupleProvider.notifier).addOwnAccounts(_myName(ref));
    } else {
      await engine.merge(suffix: _myName(ref));
    }
    ref.read(syncProvider.notifier).refreshLocal();
  } catch (e) {
    if (context.mounted) {
      await showErrorDialog(
        context,
        title: 'Couldn’t join',
        message: e is JoinException ? e.message : friendlyError(e),
      );
    }
  }
}

Future<void> _leave(BuildContext context, WidgetRef ref) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Stop sharing?'),
      content: const Text(
        'Both of you keep a full copy of everything recorded so far. New '
        'entries won’t be shared any more.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Stop sharing'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await ref.read(syncProvider.notifier).syncNow();
    await ref.read(coupleProvider.notifier).leave();
  } catch (e) {
    if (context.mounted) {
      await showErrorDialog(context, title: 'Couldn’t stop sharing', error: e);
    }
  }
}
