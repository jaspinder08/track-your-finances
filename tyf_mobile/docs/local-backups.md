# Local backups

## Inventory and format

The active financial SQLite tables are `entries`, `category_budgets` and `user_categories`. Entries contain income, expenses, transfers, balance adjustments, goal progress, recurring templates and generated occurrences. Account balances derive from entries. Account choices live in preferences. The snapshot keeps IDs, timestamps, recurrence links and tombstones. The inactive legacy DAO tables and cloud outbox stay on the device and are outside the portable format.

Backups use a bounded JSON envelope and an encrypted logical SQLite snapshot taken in one transaction. The authenticated payload contains its ID, UTC timestamp, app and database schema versions, record counts, rows and allowlisted preferences. Portable preferences cover profile, account choices, setup budget, month start, reminder settings, SMS tracking and deduplication, appearance and balance visibility. SMS deduplication uses hashes of existing completion keys. Credentials, trial state, sync metadata preferences, raw messages, permissions and caches are excluded.

## Encryption and recovery

New backups (device, exported and Google Drive) use `TYFBackup/2`. Each file is encrypted with AES-256-GCM using a fresh random key, which is itself wrapped with this phone's backup master key (kept in Android Keystore via `flutter_secure_storage`). The file also carries a copy of the master key wrapped with the user's **recovery passphrase** (Argon2id, 32 MiB, three iterations, one lane), so another phone can open it with the passphrase alone. After such a restore, the new phone adopts that master key, so its later backups open with the same passphrase.

The user sets the recovery passphrase once (at least 12 characters), the first time they back up or from the card on Backup & Restore. Until then, automatic and manual backups don't run, and the reason is shown. TYF does not store the passphrase and cannot recover it.

`TYFBackup/1` (password per file) and `TYFBackup/3` (not encrypted, made by earlier builds) can still be restored. The pre-restore safety file is encrypted with the device key when one exists.

## Restore recovery

Preview validates authentication, version, shape, counts and relationships before enabling replacement. The database write transaction captures the current state and verifies an encrypted safety file before replacing any records. SQLite schema v7 adds a private restore journal and leaves the financial tables intact. The replacement and portable preference journal commit together. Before the next normal startup, TYF checks the SQLite journal and replays any pending preference writes idempotently. A separate local marker retries applying the restored notification schedule. A private safety file is retained and can be shared from Backup & Restore.

## Phase 1 baseline

The prior full Flutter run had eight failures, each reproduced against the original revision.

| Test | Failure observed |
| --- | --- |
| Add transaction page layout and validation | Test expects the old “Give it a name” label. |
| Subcategory dropdown follows the category and resets | The subcategory tap misses its interactive control and the subsequent Milk lookup is empty. |
| Save and add another | The form lookup still targets a TextFormField named “Name or place”. |
| Shell shows balance and switches tabs | The current budget empty state does not display “No budgets yet”. |
| Adding an expense shows it on the calendar | The test targets the obsolete “Name or place” form-field finder. |
| Budgets add and progress | The test stops on the same obsolete “No budgets yet” expectation. |
| Analytics savings and drill-down | The current analytics screen does not show the “Your Savings” label expected by the test. |
| Goal savings | The goal form still has an “Expense” widget, contrary to the test assertion. |
