import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../couple/data/workspace.dart';
import 'setup_primitives.dart';

/// Joining: type the code your partner sent.
class SetupJoinStep extends StatelessWidget {
  const SetupJoinStep({
    super.key,
    required this.controller,
    required this.error,
    required this.onChanged,
    required this.onSubmit,
    required this.onUseAlone,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onSubmit;

  /// Shown with an error: carry on without a partner for now.
  final VoidCallback onUseAlone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SetupFieldLabel('Invite code'),
        AppTextField(
          controller: controller,
          autofocus: true,
          hint: 'XXXX-XXXX',
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
            LengthLimitingTextInputFormatter(10),
          ],
          onChanged: (_) => onChanged(),
          onFieldSubmitted: (_) => onSubmit(),
          helperText:
              'You’ll sign in with your own Google account. Nothing on '
              'this phone is shared before you join.',
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(
            error!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onUseAlone,
              child: const Text('Use TYF on my own for now'),
            ),
          ),
        ],
      ],
    );
  }
}

/// Setting up: make the code and send it to your partner.
class SetupInviteStep extends StatelessWidget {
  const SetupInviteStep({
    super.key,
    required this.code,
    required this.error,
    required this.busy,
    required this.onCreate,
  });

  /// Null until made.
  final String? code;
  final String? error;
  final bool busy;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shown = code == null ? null : formatInviteCode(code!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shown == null) ...[
          Text(
            'Sign in with your own Google account to create your shared '
            'space. Your partner signs in with theirs on their phone.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: 'Create invite code',
            icon: AppIcons.usersRounded,
            loading: busy,
            onPressed: busy ? null : onCreate,
          ),
        ] else
          SetupPanel(
            selected: true,
            child: Column(
              children: [
                SelectableText(
                  shown,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Works once, for 48 hours. Your partner enters it in TYF.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                AppButton(
                  label: 'Send to my partner',
                  icon: AppIcons.shareRounded,
                  onPressed: () => SharePlus.instance.share(
                    ShareParams(
                      text:
                          'Join me on TYF so we can track our money together. '
                          'Install TYF, choose "With my partner" → "My '
                          'partner invited me", and enter $shown (works for '
                          '48 hours).',
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(
            error!,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
          ),
        ],
      ],
    );
  }
}
