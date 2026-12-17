# First run and Google account

TYF works fully offline. There is no sign-up and no trial: all data lives in
SQLite on the phone.

## First run (`lib/features/account/screens/account_gate.dart`)

1. **Splash**, then the **welcome** screen (`onboarding_screen.dart`).
2. **Backup discovery**: TYF looks for an existing backup (device backups,
   files) and offers to restore it (`backup_discovery_screen.dart`,
   `backup_found_screen.dart`, `restore_data_screen.dart`).
3. **Setup** (`setup_flow.dart`): name, accounts, monthly budget, bank SMS
   tracking (Android), then "All set". Progress is saved, so leaving midway
   resumes at the same step.
4. The app opens on the Calendar tab.

## Google account (optional)

Connecting Google in **Backup & Restore** only enables Google Drive backups
(the `drive.appdata` scope, a hidden app folder). Disconnecting keeps all
local data. There is no cloud sync in v1.

Google Sign-In on Android reads its OAuth client from
`android/app/google-services.json` (Firebase project
`tyf---track-your-finances`), so keep that file and the google-services Gradle
plugin.
