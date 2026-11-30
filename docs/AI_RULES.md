# AI Rules & Global Governance

1. **Investigate Before Planning**
   - Always inspect the relevant files, existing widgets, tests, and folder guides before proposing changes or writing code.
   - Never assume file paths, symbol names, or APIs from memory—verify them in the current files.

2. **Plan-First Workflow**
   - For non-trivial changes, present a clear, concise plan first and wait for user approval (`"proceed"`, `"implement"`, `"go ahead"`, etc.) before editing.

3. **Zero-Git Automation**
   - Never run `git add`, `git commit`, `git push`, `git checkout --`, or `git reset` unless explicitly requested by the user.
   - At the end of a code-changing task, provide a ready-to-use Conventional Commit message.

4. **Strict Stack & Scope Discipline**
   - `tyf_mobile` uses **Flutter, Dart, Riverpod, SQLite (`sqflite`), Firebase Auth, and Cloud Firestore**.
   - Keep refactors local to the task; preserve unrelated comments and docstrings.
   - Never leave `.claude/` or local build artifacts unignored in Git.

5. **Verification & Honest Reporting**
   - After final edits, run the relevant verification (`flutter build bundle`, `flutter analyze`, `flutter test`, or `pytest` for `tyf_backend`).
   - Only report checks as passing if they were actually run after the last edit and exited cleanly; report exact errors or environment blockers (such as missing SDK cache files) honestly.

6. **Design System Compliance & Reusability**
   - Always inspect existing theme tokens and `tyf_mobile/lib/core/design/design.dart` before creating or modifying any UI.
   - Reuse existing components (`AppButton`, `AppCard`, `HeroCard`, `AppTextField`, `AppDropdown`, `AppBackground`) instead of duplicating widgets or hardcoding colors/typography/radii.
   - Run a before/after audit when performing UI refactors.

7. **Strict Separation of UI, Business Logic & State Management**
   - UI screens and shared widgets handle **presentation only** (layout, styling, and displaying state).
   - Keep calculations, business rules, validation logic, and DB/API calls inside `lib/features/<feature>/data/` (Riverpod providers/notifiers, repositories, and domain helpers, like `account/data/`)—never inside `build()` or shared design widgets.
   - Shared widgets in `core/design/` and `core/widgets/` must stay feature-agnostic and accept data/callbacks via parameters.

8. **Post-Task Documentation**
   - Update `docs/CHANGELOG.md` with a dated entry (`## [YYYY-MM-DD]`).
   - Update `docs/CURRENT_STATE.md` when sprint tasks or blockers change.
