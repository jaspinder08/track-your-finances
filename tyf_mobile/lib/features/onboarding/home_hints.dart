import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../app/theme/theme_controller.dart';
import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../account/data/account.dart';
import '../account/screens/sign_in_screen.dart';
import '../transactions/data/entry_repository.dart';
import '../transactions/data/transaction_options.dart';
import 'data/setup_prefs.dart';

// ── "Tap + to add your first expense" ──────────────────────────────────

/// Shown once after setup, until tapped or the first entry is added.
final addHintProvider = NotifierProvider<AddHint, bool>(AddHint.new);

class AddHint extends Notifier<bool> {
  @override
  bool build() {
    final p = ref.watch(sharedPreferencesProvider);
    if (p == null) return false;
    if (p.getBool(SetupKeys.addHintSeen) ?? false) return false;
    if (!(p.getBool(SetupKeys.done) ?? false)) return false;
    final entries = ref.watch(entriesProvider).value;
    if (entries == null) return false;
    // Starting balances are transfers; only a real entry counts.
    final hasEntry = entries.any(
      (e) => !e.isDeleted && e.type != EntryType.transfer,
    );
    if (hasEntry) {
      Future.microtask(dismiss);
      return false;
    }
    return true;
  }

  Future<void> dismiss() async {
    state = false;
    await ref
        .read(sharedPreferencesProvider)
        ?.setBool(SetupKeys.addHintSeen, true);
  }
}

/// Dark tooltip with a pointer, placed above the + button by the shell.
class AddHintTooltip extends StatelessWidget {
  const AddHintTooltip({super.key, required this.onDismiss});
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    const fill = Color(0xFF15181E);
    final tip = Material(
      type: MaterialType.transparency,
      child: Semantics(
        button: true,
        liveRegion: true,
        label: 'Tap plus to add your first expense. Dismiss',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onDismiss,
          behavior: HitTestBehavior.opaque,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(AppRadius.hero),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 16,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Text(
                    'Tap + to add your first expense',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                CustomPaint(size: const Size(16, 8), painter: _Pointer(fill)),
              ],
            ),
          ),
        ),
      ),
    );
    if (reduce) return tip;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      child: tip,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}

class _Pointer extends CustomPainter {
  const _Pointer(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Pointer old) => old.color != color;
}

// ── "Back up your N entries" ───────────────────────────────────────────

/// For guests with 20+ entries or 3+ days of use; hidden for 7 days
/// after it's dismissed.
final backupPromptProvider = NotifierProvider<BackupPrompt, int?>(
  BackupPrompt.new,
);

/// State: the entry count to show, or null when hidden.
class BackupPrompt extends Notifier<int?> {
  @override
  int? build() {
    final p = ref.watch(sharedPreferencesProvider);
    final account = ref.watch(accountProvider);
    final entries = ref.watch(entriesProvider).value;
    if (p == null || !account.isGuest || entries == null) return null;
    final now = DateTime.now();
    final dismissed = DateTime.tryParse(
      p.getString(SetupKeys.backupDismissedAt) ?? '',
    );
    if (dismissed != null && now.difference(dismissed).inDays < 7) {
      return null;
    }
    final count = entries
        .where((e) => !e.isDeleted && e.type != EntryType.transfer)
        .length;
    if (count == 0) return null;
    if (count >= 20 || account.daysUsed(now) >= 3) return count;
    return null;
  }

  Future<void> dismiss() async {
    state = null;
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(
          SetupKeys.backupDismissedAt,
          DateTime.now().toIso8601String(),
        );
  }
}

class BackupPromptCard extends ConsumerWidget {
  const BackupPromptCard({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title = 'Back up your $count ${count == 1 ? 'entry' : 'entries'}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        color: scheme.cardFill(),
        borderRadius: BorderRadius.circular(AppRadius.hero),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.hero),
          onTap: () => Navigator.of(context).push(
            appPageRoute<void>(const SignInScreen(mode: SignInMode.voluntary)),
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.hero),
              border: Border.all(color: scheme.cardBorder),
              boxShadow: scheme.cardShadow,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    PhosphorIconsRegular.cloud,
                    color: scheme.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    button: true,
                    label:
                        '$title. Sign in so nothing is lost if you change '
                        'phones',
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Sign in so nothing is lost if you change phones',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  onPressed: () =>
                      ref.read(backupPromptProvider.notifier).dismiss(),
                  icon: Icon(
                    PhosphorIconsRegular.x,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
