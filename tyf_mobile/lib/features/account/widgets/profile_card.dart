import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../data/account.dart';

/// Editable local profile card used on Profile & Settings.
class ProfileCard extends ConsumerWidget {
  const ProfileCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localName = ref.watch(localProfileNameProvider);
    final displayName = localName ?? 'You';
    final initials = (localName == null || localName.trim().isEmpty)
        ? 'Y'
        : localName
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .take(2)
              .map((w) => w.characters.first.toUpperCase())
              .join();

    return FadeSlideIn(
      child: AppCard(
        radius: AppTheme.radius,
        showShadow: false,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: 14,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: scheme.primary.withValues(alpha: 0.14),
              child: initials.isEmpty
                  ? Icon(
                      AppIcons.personOutlineRounded,
                      color: scheme.primary,
                      size: 24,
                    )
                  : Text(
                      initials,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Personal profile',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Edit name',
              color: scheme.primary,
              onPressed: () => _editName(context, ref, localName),
              icon: const Icon(AppIcons.editOutlined, size: 20),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String? current,
  ) async {
    final name = await showAppSheet<String>(
      context: context,
      builder: (ctx) => _EditNameSheet(initialName: current),
    );
    if (name != null && name.trim().isNotEmpty) {
      await ref.read(localProfileNameProvider.notifier).rename(name);
    }
  }
}

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({this.initialName});

  final String? initialName;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSave = _controller.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom +
            AppSpace.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Edit name',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(AppIcons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.cardGap),
          AppTextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            maxLength: 30,
            hint: 'Your name',
            onChanged: (_) => setState(() {}),
            onFieldSubmitted: (v) {
              if (v.trim().isNotEmpty) Navigator.pop(context, v);
            },
          ),
          const SizedBox(height: AppSpace.lg),
          AppButton(
            label: 'Save',
            onPressed: canSave
                ? () => Navigator.pop(context, _controller.text)
                : null,
          ),
        ],
      ),
    );
  }
}
