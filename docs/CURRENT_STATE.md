# Current State (`CURRENT_STATE.md`)

**Active Focus:** `tyf_mobile` UI polish, design-system consolidation, and onboarding/auth flow.

## Completed Recently
- [x] **Unified profile settings:** Moved name editing and data actions onto Profile & Settings; removed the separate Profile screen.
- [x] **Profile menu navigation:** Replaced the drawer with a top-left Profile icon and a dedicated Profile & Settings page retaining all menu actions.
- [x] **Light & Neutral Dark Themes:** Added `AppTheme.light`, neutral charcoal `AppTheme.dark` (`#0D0F14`), and `AnimatedContainer` in `AppBackground`.
- [x] **Calendar Tab & TopBar Redesign:** Centered `Month Year ⌄` dropdown in `TopBar`, month-aware flat `Balance` line, `"Spent in <Month>"` summary, `+earned`, streak pill, segmented category spend bar, and opening `DayEntriesSheet` on any date tap.
- [x] **Day Entries Sheet:** Redesigned with calendar/wallet badges, category/payment icons, and no row dividers.
- [x] **Budgets Screen Redesign:** Fixed light-mode ring track, added pace pill (`On track` / `Spending fast` / `Over budget`), sorted cards by `% used`, and grouped unbudgeted categories.
- [x] **Add Transaction Sequential Validation:** Validates Amount first, then Category (Expense/Income); `Paid to` / `Received from` is optional and never blocks saving.
- [x] **Onboarding & Launcher Icons:** Unified 3-page `OnboardingScreen` with top segmented progress bar, icon-only Next button, direct route to `SignInScreen`, and generated Android/iOS launcher icons via `flutter_launcher_icons`.
- [x] **Design System Library & Governance Docs:** Added `AppButton`, `AppTextField`, `AppDropdown`, `.agents/AGENTS.md`, and `docs/`.
- [x] **Separation of Concerns & Design Consolidation:** Extracted Calendar, Budget, AddTransaction, and SetupFlow logic into `features/*/data/`, adopted `AppButton`, `AppDropdown`, `AppTextField` (removed `_fieldDecoration` completely), and `AppCard` across key forms, and aligned `AppTheme.inputDecorationTheme` hairline borders.

- [x] **Design System Consolidation:** Migrated `analytics_screen.dart` `_Panel` to `AppCard` and adopted `AppButton` in `budget_sheet.dart` and `goal_sheet.dart`.

## Active / Next Tasks
- [x] **Feature `data/` Consistency:** Moved `accounts/account_balances.dart` and `analytics/analytics_data.dart` into their respective `data/` folders and updated all imports.
- [x] **Backup & Sync Test Isolation:** Isolated SQLite DBs in `phase2_to_6_test.dart` and injected `FinancialPrefsSync` into `SyncController` (**5/5 passed**).
- [x] **Onboarding Discovery Hang Resolved:** Injected `_FakeBackupDiscoveryService` in `discovery_and_external_backup_test.dart`; full `flutter test` suite now terminates cleanly (**125 passed, 13 failed, 0 skipped** in 2m0s).
- [x] **Manual Testing Checklist:** Created `docs/MANUAL_TESTING_CHECKLIST.md` covering all MVP modules.
- [ ] **Remaining Phase 0 Blockers:** Clean up 2 unused methods in `sync_controller.dart` (`_syncFinancialPreferences`, `_deleteRemoteCollections`), triage the 13 remaining test failures (e.g., `path_provider` mock in `local_backup_test.dart`, `"Restore a backup"` finder in `account_test.dart`), and complete manual device verification (`docs/MANUAL_TESTING_CHECKLIST.md`).
- [ ] **MVP 1 Mandatory Release Requirement — Family Sharing:** Implement Personal/Family onboarding, game-style invitation codes, dual-scope offline-first sync (`My Finances` / `Our Finances`), member-wise filtering, and combined analytics (starts after Phase 0 manual verification).

## Known Blockers / Environment Notes
- Local Flutter SDK cache at `/Users/jassi/Development/flutter/bin/cache/` is currently missing `analysis_server.dart.snapshot` and `flutter_tester` (`flutter analyze` and `flutter test` fail until `flutter precache` is run; `flutter build bundle` works cleanly).
- `tyf_mobile/.claude/` is ignored in `.gitignore` and must stay untracked.
