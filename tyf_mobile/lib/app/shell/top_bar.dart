import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../features/account/data/account.dart';
import '../../features/couple/data/members.dart';
import '../../features/sms/data/pending_sms.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import '../../core/widgets/round_icon_button.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/tokens.dart';
import '../../features/accounts/data/account_balances.dart';

/// Top bar shared by the main tabs: profile, centered month dropdown (on
/// Calendar) or balance pill (on other tabs), and right action(s).
final hideBalanceProvider = NotifierProvider<HideBalance, bool>(
  HideBalance.new,
);

class HideBalance extends Notifier<bool> {
  static const _k = 'hide_balance';

  @override
  bool build() => ref.read(sharedPreferencesProvider)?.getBool(_k) ?? false;

  void toggle() {
    state = !state;
    ref.read(sharedPreferencesProvider)?.setBool(_k, state);
  }
}

class TopBar extends ConsumerWidget implements PreferredSizeWidget {
  const TopBar({
    super.key,
    this.balancePaise,
    required VoidCallback this.onProfile,
    required VoidCallback this.onReports,
    this.onBalance,
    this.compact = false,
    this.onScanSms,
    this.selectedMonth,
    this.onMonthTap,
  }) : title = null,
       actions = null,
       leading = null,
       _isPage = false;

  /// Inner-page header sharing the same [RoundIconButton] style, spacing,
  /// and centered title alignment as the main shell's top bar.
  const TopBar.page({super.key, this.title, this.actions, this.leading})
    : balancePaise = null,
      onProfile = null,
      onReports = null,
      onBalance = null,
      compact = false,
      onScanSms = null,
      selectedMonth = null,
      onMonthTap = null,
      _isPage = true;

  /// Total shown in the balance pill. When null, the bar watches the
  /// accounts total itself, so balance changes rebuild only this bar.
  final int? balancePaise;
  final VoidCallback? onProfile;
  final VoidCallback? onReports;

  /// Tapping the balance pill (opens Accounts).
  final VoidCallback? onBalance;

  /// Slimmer bar once the page is scrolled, to give lists more room.
  final bool compact;

  /// Shown on the Calendar tab: opens Scan SMS.
  final VoidCallback? onScanSms;

  /// When non-null (Calendar tab), shows the month dropdown dead-center
  /// instead of the balance pill.
  final DateTime? selectedMonth;
  final VoidCallback? onMonthTap;

  /// Inner-page fields when constructed via [TopBar.page].
  final Widget? title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool _isPage;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    if (_isPage) {
      final canPop = ModalRoute.of(context)?.canPop ?? false;
      return SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SizedBox(
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Row(
                  children: [
                    if (leading != null)
                      leading!
                    else if (canPop)
                      RoundIconButton(
                        icon: AppIcons.arrowBackRounded,
                        onPressed: () => Navigator.maybePop(context),
                        tooltip: 'Back',
                      ),
                    const Spacer(),
                    if (actions != null)
                      for (var i = 0; i < actions!.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        actions![i],
                      ],
                  ],
                ),
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 52),
                    child: DefaultTextStyle.merge(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                      child: title!,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final name = ref.watch(localProfileNameProvider)?.trim();
    final initial = name == null || name.isEmpty
        ? 'Y'
        : name.characters.first.toUpperCase();
    final members = ref.watch(membersProvider);
    final partnerName = members.partner == null
        ? null
        : members.names[members.partner]?.trim();
    final partnerInitial = partnerName == null || partnerName.isEmpty
        ? 'P'
        : partnerName.characters.first.toUpperCase();
    final hidden = ref.watch(hideBalanceProvider);
    final isCalendar = selectedMonth != null;
    final int balance = balancePaise ?? ref.watch(totalBalanceProvider);

    return AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(16, compact ? 2 : 8, 16, compact ? 2 : 8),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              Tooltip(
                message: 'Profile',
                child: Semantics(
                  button: true,
                  label: 'Open profile',
                  child: members.shared
                      ? InkWell(
                          borderRadius: BorderRadius.circular(21),
                          onTap: onProfile,
                          child: SizedBox(
                            width: 58,
                            height: 42,
                            child: Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                ClipPath(
                                  clipper: const _CrescentClipper(offsetX: 22),
                                  child: _AvatarDot(
                                    initial: initial,
                                    color: theme.colorScheme.primary,
                                    bg: theme.colorScheme.primary.withValues(
                                      alpha: 0.14,
                                    ),
                                    theme: theme,
                                  ),
                                ),
                                Positioned(
                                  left: 22,
                                  child: _AvatarDot(
                                    initial: partnerInitial,
                                    color: theme.colorScheme.secondary,
                                    bg: theme.colorScheme.secondary
                                        .withValues(alpha: 0.18),
                                    theme: theme,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Material(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.14,
                          ),
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: onProfile,
                            child: SizedBox.square(
                              dimension: 42,
                              child: Center(
                                child: Text(
                                  initial,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              const Spacer(),
              if (onScanSms != null) ...[
                RoundIconButton(
                  icon: AppIcons.chatText,
                  onPressed: onScanSms!,
                  tooltip: 'Scan SMS',
                  showDot: (ref.watch(pendingSmsCountProvider).value ?? 0) > 0,
                ),
                const SizedBox(width: 4),
              ],
              RoundIconButton(
                icon: AppIcons.lightbulbOutlined,
                onPressed: onReports!,
                tooltip: 'Insights',
              ),
            ],
          ),
          if (isCalendar)
            Semantics(
              container: true,
              button: true,
              label:
                  'Select month, ${DateFormat('MMMM y').format(selectedMonth!)}',
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.listCard),
                onTap: onMonthTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        DateFormat('MMMM').format(selectedMonth!),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        DateFormat('y').format(selectedMonth!),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w400,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        AppIcons.expandMoreRounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Semantics(
              container: true,
              button: onBalance != null,
              label: hidden
                  ? 'Balance hidden'
                  : 'Balance ${balance < 0 ? 'minus ' : ''}${Money.format(balance.abs())}',
              hint: onBalance != null ? 'Open accounts' : null,
              onTap: onBalance,
              child: GestureDetector(
                onTap: onBalance,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: compact ? 2 : 4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: compact
                            ? const SizedBox(width: 0, height: 0)
                            : ExcludeSemantics(
                                child: Text(
                                  'BALANCE',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    letterSpacing: 1.2,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                      ),
                      SizedBox(height: compact ? 0 : 2),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        transitionBuilder: (c, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 0.3),
                              end: Offset.zero,
                            ).animate(a),
                            child: c,
                          ),
                        ),
                        child: ExcludeSemantics(
                          key: ValueKey('$hidden$balance'),
                          child: Text(
                            hidden
                                ? '₹ • • • • •'
                                : '${balance < 0 ? '−' : ''}${Money.format(balance.abs())}',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: balance < 0
                                  ? FinanceColors.expenseOf(context)
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CrescentClipper extends CustomClipper<Path> {
  const _CrescentClipper({required this.offsetX});
  final double offsetX;

  @override
  Path getClip(Size size) {
    final base = Path()..addOval(Offset.zero & size);
    final gap = 3.0;
    final cut = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(offsetX + size.width / 2, size.height / 2),
          radius: size.width / 2 + gap,
        ),
      );
    return Path.combine(PathOperation.difference, base, cut);
  }

  @override
  bool shouldReclip(_CrescentClipper old) => old.offsetX != offsetX;
}

class _AvatarDot extends StatelessWidget {
  const _AvatarDot({
    required this.initial,
    required this.color,
    required this.bg,
    required this.theme,
  });

  final String initial;
  final Color color;
  final Color bg;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: theme.textTheme.titleMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
