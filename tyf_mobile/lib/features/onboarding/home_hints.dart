import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/theme_controller.dart';
import '../../core/design/design.dart';
import '../transactions/data/entry_repository.dart';
import '../transactions/data/transaction_options.dart';
import 'data/setup_prefs.dart';
import '../../core/design/palette.dart';

// ── "Tap + to add your first expense" ──────────────────────────────────

/// Shown once after setup, until tapped or the first entry is added.
final addHintProvider = NotifierProvider<AddHint, bool>(AddHint.new);

class AddHint extends Notifier<bool> {
  @override
  bool build() {
    final p = ref.watch(sharedPreferencesProvider);
    if (p == null) return false;
    if (p.getBool(SetupKeys.addHintSeen) ?? false) return false;
    if (!SetupKeys.isComplete(p)) return false;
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
    const fill = AppPalette.hintFill;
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
                        color: AppPalette.scrim,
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
