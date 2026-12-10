import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/motion.dart';

import '../../features/budgets/screens/budgets_screen.dart';
import '../../features/budgets/widgets/budget_sheet.dart';
import '../../features/calendar/screens/calendar_screen.dart';
import '../../core/navigation/page_route.dart';
import '../../features/accounts/accounts_screen.dart';
import '../../features/accounts/review_old_entries_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/insights/insights_sheet.dart';
import '../../features/notifications/notifications.dart';
import '../../features/sms/sms_scan_screen.dart';
import '../../features/onboarding/home_hints.dart';
import '../../features/analytics/analytics_screen.dart';
import '../../features/analytics/forecast_screen.dart';
import '../../features/account/data/google_account_service.dart';
import '../../features/backup/backup_controller.dart';
import '../../features/couple/data/sync_service.dart';
import '../../features/transactions/screens/add_transaction_screen.dart';
import 'profile_menu_screen.dart';
import '../../features/sms/data/pending_sms.dart';
import 'floating_nav_bar.dart';
import 'top_bar.dart';
import '../../core/design/app_icons.dart';

/// The main frame of the app: top bar, the current tab, floating nav bar.
/// Tabs live in an IndexedStack so each keeps its scroll position.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _index = 0;
  final _visits = [1, 0, 0, 0];

  /// Per tab: scrolled down enough to slim the header.
  final _scrolled = [false, false, false, false];

  /// Fades and lifts the tab in when you switch to it.
  late final _switch = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: 1,
  );

  void _go(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    setState(() {
      _index = i;
      _visits[i]++;
    });
    _switch.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _runBackgroundMaintenance();
      // Starts syncing in Couple Mode; does nothing in Personal Mode.
      if (mounted) ref.read(syncProvider.notifier).requestSync();
    });
    // After the v8 update: once entries load, offer the review of old SIPs
    // and card bills (once per launch, until it's done or skipped).
    ref.listenManual(pendingReclassificationsProvider, (_, next) {
      if (_reviewOffered || next.isEmpty || !mounted) return;
      _reviewOffered = true;
      Navigator.of(
        context,
      ).push(appPageRoute<void>(const ReviewOldEntriesScreen()));
    }, fireImmediately: true);
  }

  bool _reviewOffered = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(pendingSmsCountProvider);
      // Couple Mode: catch up with the partner's changes.
      ref.read(syncProvider.notifier).requestSync();
      _runBackgroundMaintenance();
    }
  }

  Future<void> _runBackgroundMaintenance() async {
    try {
      final autoBackup = ref.read(autoBackupServiceProvider);
      await autoBackup.syncPlatformSchedule();
      await autoBackup.runIfDue();
      // Automatic Google Drive backup, without any sign-in prompt.
      final google = ref.read(googleAccountProvider);
      if (google.isConnected && google.driveAuthorized) {
        await ref
            .read(driveBackupServiceProvider)
            .runIfDue(
              () => ref
                  .read(googleAccountProvider.notifier)
                  .authorizeDrive(promptIfNeeded: false),
            );
      }
      await autoBackup.checkOverdueExternalBackupReminder();
    } catch (_) {
      // Best-effort maintenance; failures are recorded in auto-backup status.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _switch.dispose();
    super.dispose();
  }

  static const _items = [
    NavItem(
      AppIcons.calendarMonthOutlined,
      AppIcons.calendarMonthOutlined,
      'Calendar',
    ),
    NavItem(AppIcons.insightsOutlined, AppIcons.insightsOutlined, 'Analytics'),
    NavItem(
      AppIcons.pieChartOutlineRounded,
      AppIcons.pieChartOutlineRounded,
      'Budgets',
    ),
    NavItem(
      AppIcons.receiptLongOutlined,
      AppIcons.receiptLongOutlined,
      'Transactions',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    ref.watch(budgetAlertsProvider); // notifies on budget thresholds
    final showAddHint = ref.watch(addHintProvider);
    final topBar = TopBar(
      compact: (_index != 1 && _index != 2) && _scrolled[_index],
      onScanSms: () async {
        await Navigator.of(
          context,
        ).push(appPageRoute<void>(const SmsScanScreen()));
        if (mounted) ref.invalidate(pendingSmsCountProvider);
      },
      onProfile: () => Navigator.of(
        context,
      ).push(appPageRoute<void>(const ProfileMenuScreen())),
      onBalance: () => Navigator.of(
        context,
      ).push(appPageRoute<void>(const AccountsScreen())),
      onReports: () => showInsightsSheet(
        context,
        onOpenReports: () => _go(1),
        onOpenForecast: () => Navigator.of(context).push(
          appPageRoute<void>(ForecastScreen(onConfigureBudget: () => _go(2))),
        ),
        onOpenBudgets: () => _go(2),
      ),
    );
    final pages = [
      const CalendarScreen(),
      AnalyticsScreen(header: topBar, onOpenBudgets: () => _go(2)),
      BudgetsScreen(header: topBar),
      const HistoryScreen(asTab: true),
    ];
    final scaffold = Scaffold(
      extendBody: true, // content scrolls behind the floating nav bar
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (_index != 1 && _index != 2) topBar,
            Expanded(
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: _switch,
                  curve: Curves.easeOut,
                ),
                child: SlideTransition(
                  position:
                      Tween(
                        begin: const Offset(0, 0.03),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: _switch,
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                  child: IndexedStack(
                    index: _index,
                    children: [
                      for (var i = 0; i < pages.length; i++)
                        TabVisit(
                          visits: _visits[i],
                          child: NotificationListener<ScrollUpdateNotification>(
                            onNotification: (n) {
                              if (n.metrics.axis != Axis.vertical) {
                                return false;
                              }
                              final down = n.metrics.pixels > 24;
                              if (down != _scrolled[i]) {
                                setState(() => _scrolled[i] = down);
                              }
                              return false;
                            },
                            child: pages[i],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: FloatingNavBar(
        items: _items,
        currentIndex: _index,
        onTap: _go,
        // + matches the tab: Budgets sets a budget, others add an entry.
        onAdd: () {
          if (showAddHint) ref.read(addHintProvider.notifier).dismiss();
          if (_index == 2) {
            showBudgetSheet(context);
          } else {
            showAddTransactionScreen(context);
          }
        },
      ),
    );

    if (!showAddHint) return scaffold;
    // One-time hint above the + button (nav bar: 72 tall, 12 from the
    // bottom inset).
    return Stack(
      children: [
        scaffold,
        Positioned(
          left: 0,
          right: 0,
          bottom: MediaQuery.paddingOf(context).bottom + 12 + 72 + 6,
          child: Center(
            child: AddHintTooltip(
              onDismiss: () => ref.read(addHintProvider.notifier).dismiss(),
            ),
          ),
        ),
      ],
    );
  }
}
