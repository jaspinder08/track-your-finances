import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/error_dialog.dart';
import '../data/account.dart';
import '../data/account_repository.dart';

/// Adds an account, or edits [existing] (name and type). Renaming also
/// renames it on every entry. Returns the saved account, or null.
Future<Account?> showAccountEditor(
  BuildContext context,
  WidgetRef ref, {
  Account? existing,
  AccountType? initialType,
}) => showDialog<Account>(
  context: context,
  builder: (_) => _AccountEditor(
    existing: existing,
    initialType: initialType ?? existing?.type ?? AccountType.bank,
  ),
);

class _AccountEditor extends ConsumerStatefulWidget {
  const _AccountEditor({required this.existing, required this.initialType});
  final Account? existing;
  final AccountType initialType;

  @override
  ConsumerState<_AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends ConsumerState<_AccountEditor> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late AccountType _type = widget.initialType;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final notifier = ref.read(accountsNotifierProvider.notifier);
    final error = name.isEmpty
        ? 'Enter a name'
        : name.length > 40
        ? 'Use 40 characters or fewer'
        : notifier.nameTaken(name, exceptId: widget.existing?.id)
        ? 'You already have an account with this name'
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() => _saving = true);
    try {
      final existing = widget.existing;
      final Account saved;
      if (existing == null) {
        saved = await notifier.add(name: name, type: _type);
      } else {
        saved = existing.copyWith(name: name, type: _type);
        await notifier.save(saved);
      }
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showErrorDialog(
        context,
        title: 'Couldn’t save the account',
        error: e,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? 'Edit account' : 'Add account'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: !editing,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. HDFC Savings, Mutual funds',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<AccountType>(
              value: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final t in AccountType.values)
                  DropdownMenuItem(
                    value: t,
                    child: Row(
                      children: [
                        Icon(t.icon, size: 18, color: t.color),
                        const SizedBox(width: 10),
                        Text(t.label),
                      ],
                    ),
                  ),
              ],
              onChanged: (t) => setState(() => _type = t ?? _type),
            ),
            const SizedBox(height: 8),
            Text(
              _type.description,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}
