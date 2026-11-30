# Mobile Architecture Guide (`MOBILE_GUIDE.md`)

Guide for `tyf_mobile/` (Flutter + Dart + Riverpod + SQLite + Firebase).

## 1. Core Architecture
- **Offline-First SSOT:** Local SQLite (`lib/database/`) is the single source of truth. All repositories (`EntryRepository`, `BudgetRepository`, `CategoryRepository`) read/write SQLite first and enqueue mutations into `sync_queue`.
- **State Management:** Riverpod (`NotifierProvider`, `Provider`, `ConsumerWidget`).
- **Strict Separation of UI & Logic:** Screens and `core/design/` widgets are presentation-only. All business logic, calculations, validation rules, repositories, and Riverpod providers **must live inside `lib/features/<feature>/data/`** (just like `account/data/`, `budgets/data/`, `transactions/data/`, `calendar/data/`, and `onboarding/data/`). Shared widgets must never couple to feature-specific business models or repositories.
- **Monetary Math:** All amounts are stored as **integer paise (`int`)**. Use `Money.format` / `Money.compact` (`lib/core/utils/money.dart`) for display and `parsePaise` for input parsing.

## 2. Folder Structure
- `lib/app/` — App root (`app.dart`), theme (`app_theme.dart`, `theme_controller.dart`), and navigation shell (`app_shell.dart`, `top_bar.dart`, `floating_nav_bar.dart`, `app_drawer.dart`).
- `lib/core/` — Design system (`design/`), shared widgets (`widgets/`), navigation (`page_route.dart`), and utilities (`money.dart`).
- `lib/database/` — `DatabaseHelper`, table DDLs (`tables/`), models (`models/`), and DAOs (`daos/`).
- `lib/features/` — Feature-first modules: `account`, `accounts`, `analytics`, `budgets`, `calendar`, `categories`, `goals`, `history`, `insights`, `notifications`, `onboarding`, `reports`, `settings`, `sms`, `support`, `sync`, `transactions`.

## 3. Verification
- Build check: `flutter build bundle`
- Analyzer & tests (once SDK cache is intact): `flutter analyze && flutter test`
