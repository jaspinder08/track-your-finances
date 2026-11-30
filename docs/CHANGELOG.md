# Changelog

All notable changes to **TYF (Track Your Finances)** are documented in this file.

## [2026-11-30]
### Mobile (`tyf_mobile`)
- **Governance & Design System:** Added [`.agents/AGENTS.md`](../.agents/AGENTS.md), [`docs/`](./), and reusable [`AppButton`](../tyf_mobile/lib/core/design/app_button.dart), [`AppTextField`](../tyf_mobile/lib/core/design/app_text_field.dart), and [`AppDropdown`](../tyf_mobile/lib/core/design/app_dropdown.dart) exported via [`design.dart`](../tyf_mobile/lib/core/design/design.dart).
- **Onboarding Flow:** Unified 3-page layout in [`onboarding_screen.dart`](../tyf_mobile/lib/features/onboarding/onboarding_screen.dart) with top segmented progress bar, icon-only Next button, TYF brand icon, and direct routing to [`SignInScreen`](../tyf_mobile/lib/features/account/screens/sign_in_screen.dart) via [`account_gate.dart`](../tyf_mobile/lib/features/account/screens/account_gate.dart) (removed `welcome_screen.dart`).
- **Launcher Icons:** Generated Android adaptive & legacy icons (`#2E6BE6` background) and iOS icons via `flutter_launcher_icons` in [`pubspec.yaml`](../tyf_mobile/pubspec.yaml).
- **Setup Flow Polish:** Removed `_Panel` card shadows and thinned text field borders (`0.75px` / `1.2px`) in [`setup_flow.dart`](../tyf_mobile/lib/features/onboarding/setup_flow.dart).

## [2026-11-28]
### Mobile (`tyf_mobile`)
- **Calendar & TopBar:** Added centered `Month Year ⌄` dropdown in [`top_bar.dart`](../tyf_mobile/lib/app/shell/top_bar.dart), month-aware `Balance` line, `"Spent in <Month>"` summary, category spend bar, and bottom sheet on any date tap in [`calendar_screen.dart`](../tyf_mobile/lib/features/calendar/screens/calendar_screen.dart).
- **Day Entries Sheet:** Redesigned [`day_entries_sheet.dart`](../tyf_mobile/lib/features/calendar/widgets/day_entries_sheet.dart) with payment/category icons, footer summary card, and removed row dividers.
- **Budgets Screen:** Polished [`budgets_screen.dart`](../tyf_mobile/lib/features/budgets/screens/budgets_screen.dart) and [`budget_progress_bar.dart`](../tyf_mobile/lib/features/budgets/widgets/budget_progress_bar.dart) with pace pill, light-mode ring track fix, urgency sorting, and pill bars.
- **Add Transaction Validation:** Implemented sequential validation (Amount → Category; optional `Paid to`) in [`add_transaction_screen.dart`](../tyf_mobile/lib/features/transactions/screens/add_transaction_screen.dart).
- **Theme & Gitignore:** Removed accent tint wash from dark backgrounds/surfaces in [`app_background.dart`](../tyf_mobile/lib/core/design/app_background.dart) and [`app_theme.dart`](../tyf_mobile/lib/app/theme/app_theme.dart); ignored `tyf_mobile/.claude/` in [`.gitignore`](../tyf_mobile/.gitignore).
