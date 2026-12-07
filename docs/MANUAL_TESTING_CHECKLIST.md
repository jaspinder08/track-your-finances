# TYF — Manual Device Testing Checklist (Phase 0)

Complete all items on a physical Android/iOS device (and two devices for multi-device sync) before beginning **Phase 1 (Family Sharing)**.

| ID | Module | Prerequisites | Steps | Expected Result | Actual Result | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **M-01** | Onboarding & Setup | Fresh install | Complete Name → Accounts → Budget → Tracking → All Set | Stepper persists progress on app kill; lands on Home/Calendar | | [ ] |
| **M-02** | Transactions & Undo | On History tab | Swipe left on an entry to delete, then tap **Undo** in SnackBar | Entry is soft-deleted, SnackBar appears, tapping **Undo** restores entry & recalculates balance/analytics | | [ ] |
| **M-03** | Offline & Sync | Signed in, Airplane Mode ON | Create, edit, and delete an entry offline; turn network ON | Pending count increments offline; syncs to Firestore automatically on reconnect with no duplicates | | [ ] |
| **M-04** | Multi-Device Sync | Same Google account on 2 devices | Create/edit/delete on Device A; open Device B | Device B pulls changes; simultaneous edits resolve via `updated_at` without duplicates | | [ ] |
| **M-05** | Account Switching & Isolation | Device with User A signed in | Sign out of User A, sign in as User B | User A's local SQLite data is cleared; User B never sees User A's entries | | [ ] |
| **M-06** | Google Drive Backup & Restore | Signed in + Drive authorized | Run manual Drive backup, clear app data / fresh install, restore | All entries, budgets, and categories restore accurately; sync pauses until reconciled | | [ ] |
| **M-07** | Budgets & Recurring | Active monthly & recurring budgets | View past/current/future months | Budgets do not appear before `effectiveFrom`; recurring entries generate once | | [ ] |
| **M-08** | SMS Scanning | Android device with bank SMS | Open SMS Scan, import transactions, re-scan | Transactions parsed accurately; re-scanning does not create duplicates | | [ ] |
| **M-09** | UI/UX & Themes | Light & Dark mode | Check Home, History, Budgets, Analytics, Settings on small & large screens | Consistent `AppCard` styling, no overflow, clean keyboard & back-button handling | | [ ] |
