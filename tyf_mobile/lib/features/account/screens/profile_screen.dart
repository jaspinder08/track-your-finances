import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/widgets/inner_app_bar.dart';
import '../../backup/backup_settings_screen.dart';
import '../../reports/report_month_picker.dart';
import '../../transactions/data/entry_repository.dart';
import '../data/account.dart';
import '../data/csv_export.dart';

/// Local profile, data ownership, backup, and exports.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.asTab = false});

  /// True when embedded inside a tab shell.
  final bool asTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localName = ref.watch(localProfileNameProvider);
    final displayName = localName ?? 'You';
    final initials = (localName == null || localName.trim().isEmpty)
        ? ''
        : localName
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .take(2)
              .map((w) => w.characters.first.toUpperCase())
              .join();

    final list = ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        AppSpace.sm,
        AppSpace.lg,
        asTab ? 120 : AppSpace.xl + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        FadeSlideIn(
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
        ),
        const SizedBox(height: AppSpace.cardGap),
        FadeSlideIn(
          index: 1,
          child: AppCard(
            radius: AppTheme.radius,
            showShadow: false,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _DataActionRow(
                  icon: AppIcons.databaseOutlined,
                  color: scheme.primary,
                  title: 'Backup & Restore',
                  subtitle: 'Google Drive, backup files & restore.',
                  onTap: () => Navigator.of(
                    context,
                  ).push(appPageRoute<void>(const BackupSettingsScreen())),
                ),
                Divider(
                  height: 1,
                  indent: 68,
                  color: scheme.outlineVariant.withValues(alpha: 0.3),
                ),
                _DataActionRow(
                  icon: AppIcons.downloadRounded,
                  color: FinanceColors.incomeOf(context),
                  title: 'Export to CSV',
                  subtitle: 'Open your transactions in Excel or Google Sheets.',
                  onTap: () async {
                    final all = ref.read(entriesProvider).value ?? const [];
                    if (all.isEmpty) {
                      return;
                    }
                    await shareEntriesCsv(all);
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.cardGap),
        FadeSlideIn(
          index: 3,
          child: AppButton(
            label: 'Download financial report',
            icon: AppIcons.filePdf,
            variant: AppButtonVariant.outlined,
            onPressed: () => pickAndShareReport(context, ref),
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
          child: Text(
            'Your financial data stays on this device unless you choose to share or synchronize it.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
      ],
    );

    if (asTab) return list;
    return Scaffold(
      appBar: const InnerAppBar(title: Text('Profile')),
      body: list,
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

class _DataActionRow extends StatelessWidget {
  const _DataActionRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        child: Row(
          children: [
            IconBadge.icon(icon, color: color, size: 40),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Icon(
              AppIcons.chevronRightRounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
