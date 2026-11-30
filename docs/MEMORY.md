# Long-Term Architecture & Memory (`MEMORY.md`)

Permanent architectural decisions and system contracts for **TYF (Track Your Finances)**.

## 1. Primary Application (`tyf_mobile/`)
- **Paradigm:** Offline-First. **Local SQLite (`sqflite`) is the Single Source of Truth (SSOT)**.
- **UI & State:** Flutter + Dart + Riverpod (`ConsumerWidget`, `NotifierProvider`, `Provider`).
- **Monetary Precision:** All amounts are stored and calculated in **integer paise (`int`)** (e.g. `₹250.50` = `25050`), never `double`. Format for display using `Money.format` / `Money.compact` (`lib/core/utils/money.dart`).
- **Cloud Sync & Auth:**
  - **Firebase Authentication** (Google Sign-In + Email/Password) + 14-day guest trial (`lib/features/account/data/account.dart`).
  - **Cloud Firestore** subcollection sync driven by a local transactional outbox (`sync_queue` table, `lib/features/sync/`). UI screens never query Firestore directly.
- **Launch & Onboarding Flow:**
  - `AccountGate` (`lib/features/account/screens/account_gate.dart`) controls launch routing:
    1. First launch (`onboarding_seen == false` & `Gate.welcome`): `OnboardingScreen` (3 pages, unified layout, top progress bar).
    2. **Get started** / **Skip** / **I already have an account** sets `onboarding_seen = true` and routes directly to `SignInScreen(mode: SignInMode.daily)` (no intermediate `WelcomeScreen`).
    3. Returning / signed-in users go straight to `AppShell` (`Gate.app`) or daily/locked prompt.

## 2. Design & Theme Contracts (`tyf_mobile/`)
- **Single Primary Accent:** Blue `#2E6BE6` (`AccentColor.blue`, default in `ThemeController`), with user-selectable accents in Settings.
- **Themes:**
  - **Light:** `#F5F6FA` canvas (`AppBackground`), `#FFFFFF` cards with subtle `#E5E8EE` hairline border and soft shadow (`CardSurface`).
  - **Dark:** Pure neutral charcoal `#0D0F14` canvas (`AppBackground`) and `#13161E`–`#282E3D` surfaces (`AppTheme.dark`), **zero accent tint wash** on backgrounds/surfaces.
- **Reusable Design System (`lib/core/design/design.dart`):**
  - `AppBackground`, `AppCard`, `HeroCard`, `AppButton`, `AppTextField`, `AppDropdown<T>`, `AppIcons`, `CategoryIcons`, `CategoryTile`, `AppSpace`, `AppRadius`.

## 3. Legacy / Standalone Backend (`tyf_backend/`)
- FastAPI + SQLAlchemy + Pydantic (`v1` router under `/v1`), PostgreSQL (`DB_CONNECTION`), tested with `pytest` + `httpx`.
- Kept separate from `tyf_mobile`'s Firebase/SQLite architecture.
