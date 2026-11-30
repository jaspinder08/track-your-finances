# AGENTS.md

Single Central AI Agent Entrypoint for **TYF (Track Your Finances)**.

## 1. Absolute Rules
- **Zero-Git Automation**: Never run `git add`, `git commit`, `git push`, or `git reset` unless explicitly asked. Always output a ready-to-use Conventional Commit message at the end of a code-changing task.
- **Component & Style Reuse**: Always inspect existing UI components (`tyf_mobile/lib/core/design/design.dart`) and utilities before creating new ones.
- **Do Not Bypass Folder Rules**: Always load the guide for the folder you are editing.
- **Active Mobile Stack**: `tyf_mobile` uses **Flutter + Dart + Riverpod + SQLite (`sqflite`) + Firebase Auth + Cloud Firestore** exclusively.

## 2. Mandatory Lifecycle
`TASK RECEIVED ➔ UNDERSTAND & INVESTIGATE ➔ PRESENT PLAN ➔ WAIT FOR APPROVAL ("proceed" / "implement" / "go ahead") ➔ IMPLEMENT ➔ VERIFY (Build/Tests) ➔ DOCUMENT`

## 3. Folder-to-Rules Mapping
- **Global (All tasks)**:
  - `docs/AI_RULES.md`
  - `docs/MEMORY.md`
  - `docs/CURRENT_STATE.md`
- **Mobile (`tyf_mobile/`)**:
  - `tyf_mobile/docs/MOBILE_GUIDE.md`
  - `tyf_mobile/docs/MOBILE_UI_GUIDE.md`
  - Existing specs: `tyf_mobile/docs/auth-and-onboarding.md`, `tyf_mobile/docs/sync.md`
- **Backend (`tyf_backend/`)**:
  - `tyf_backend/docs/BACKEND_GUIDE.md`
  - `tyf_backend/docs/API_MAP.md`
  - `tyf_backend/docs/DATABASE_MAP.md`

## 4. Post-Task Documentation Mandate
After every approved implementation:
1. Add a dated entry in `docs/CHANGELOG.md` (`## [YYYY-MM-DD]`).
2. Update `docs/CURRENT_STATE.md` if tasks, priorities, or blockers changed.
3. Update `API_MAP.md` / `DATABASE_MAP.md` / `MOBILE_UI_GUIDE.md` if routes, schemas, or shared UI components changed.
