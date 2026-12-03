# Local backups

## Inventory and format

The active financial SQLite tables are `entries`, `category_budgets` and `user_categories`. Entries contain income, expenses, transfers, balance adjustments, goal progress, recurring templates and generated occurrences. Account balances derive from entries. Account choices live in preferences. The snapshot keeps IDs, timestamps, recurrence links and tombstones. The inactive legacy DAO tables and cloud outbox stay on the device and are outside the portable format.

Version 1 uses a bounded JSON envelope and an encrypted logical SQLite snapshot taken in one transaction. The authenticated payload contains its ID, UTC timestamp, app and database schema versions, record counts, rows and allowlisted preferences. Portable preferences cover profile, account choices, setup budget, month start, reminder settings, SMS tracking and deduplication, appearance and balance visibility. SMS deduplication uses hashes of existing completion keys. Credentials, trial state, sync metadata preferences, raw messages, permissions and caches are excluded.

## Password and recovery

Use AES-256-GCM from [Dart's cryptography package](https://pub.dev/packages/cryptography). Argon2id derives a key from the exact UTF-8 password and a random 16-byte salt with a fixed v1 work factor of 32 MiB, three iterations and one lane. Each file gets a fresh random nonce. The authentication tag covers the encrypted payload and a fixed format identifier. Passwords are entered for export and import, with confirmation on export. TYF does not store them. The user should keep a unique password in a password manager. A lost password cannot be recovered by TYF. The pre-restore safety file is encrypted with the password entered for that restore. A later cloud transport can store the same envelope bytes.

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
