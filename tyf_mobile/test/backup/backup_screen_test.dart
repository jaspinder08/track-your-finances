import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tyf_mobile/app/theme/app_theme.dart';
import 'package:tyf_mobile/app/theme/theme_controller.dart';
import 'package:tyf_mobile/features/account/screens/profile_screen.dart';
import 'package:tyf_mobile/features/backup/backup_controller.dart';
import 'package:tyf_mobile/features/backup/backup_files.dart';
import 'package:tyf_mobile/features/backup/backup_repository.dart';
import 'package:tyf_mobile/features/backup/backup_settings_screen.dart';
import 'package:tyf_mobile/features/backup/backup_snapshot.dart';
import 'package:tyf_mobile/database/database_helper.dart';

class _FakeBackupFiles extends BackupFiles {
  @override
  Future<bool> save(String name, bytes) async => true;

  @override
  Future<bool> share(String name, bytes, Rect? origin) async => true;
}

void main() {
  Future<Widget> buildProfileScreen() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = BackupRepository(
      DatabaseHelper.instance,
      prefs,
      files: _FakeBackupFiles(),
    );
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        backupRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light(AccentColor.blue),
        home: const ProfileScreen(),
      ),
    );
  }

  testWidgets('ProfileScreen displays Google connect button, Backup settings, Export CSV, and report', (
    tester,
  ) async {
    await tester.pumpWidget(await buildProfileScreen());
    await tester.pumpAndSettle();

    expect(find.text('Connect Google Account'), findsOneWidget);
    expect(find.text('Backup settings'), findsOneWidget);
    expect(find.text('Export to CSV'), findsOneWidget);
    expect(find.text('Download financial report'), findsOneWidget);
  });

  testWidgets('BackupSettingsScreen displays status, schedules, export, restore, and history', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = BackupRepository(
      DatabaseHelper.instance,
      prefs,
      files: _FakeBackupFiles(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          backupRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(AccentColor.blue),
          home: const BackupSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Google Account'), findsOneWidget);
    expect(find.text('Automatic local backups'), findsOneWidget);
    expect(find.text('Backup location'), findsOneWidget);
    expect(find.text('Backup retention'), findsOneWidget);
    expect(find.text('Export backup file'), findsOneWidget);
    expect(find.text('Restore backup'), findsOneWidget);
    expect(find.text('Manage backup history'), findsOneWidget);
  });

  test('BackupSnapshot computes accurate preview counts', () {
    final snapshot = BackupSnapshot(
      id: '00000000-0000-0000-0000-000000000001',
      createdAt: DateTime.utc(2026, 12, 5),
      appVersion: '1.0.0+1',
      sourceSchemaVersion: 6,
      tables: {
        'entries': [
          {'id': '1', 'type': 'expense', 'is_deleted': 0},
          {'id': '2', 'type': 'income', 'is_deleted': 0},
          {'id': '3', 'type': 'expense', 'is_deleted': 1},
          {
            'id': '4',
            'type': 'transfer',
            'from_account': 'Cash',
            'to_account': 'Bank account',
            'is_deleted': 0,
          },
          {
            'id': '5',
            'type': 'transfer',
            'from_account': 'Balance adjustment',
            'to_account': 'Cash',
            'is_deleted': 0,
          },
          {'id': '6', 'type': 'goal', 'is_deleted': 0},
        ],
        'category_budgets': [
          {'id': 'b1', 'month_key': '2026-12', 'category': '__overall__', 'is_deleted': 0},
          {'id': 'b2', 'month_key': '2026-12', 'category': 'Food', 'is_deleted': 0},
          {'id': 'b3', 'month_key': 'recurring', 'category': '__overall__', 'is_deleted': 0},
        ],
        'user_categories': [
          {'id': 'c1', 'is_deleted': 0},
        ],
      },
      preferences: const {},
    );

    expect(snapshot.wasMigrated, isTrue);
    expect(snapshot.transactionCount, 2);
    expect(snapshot.transferCount, 1);
    expect(snapshot.goalCount, 1);
    expect(snapshot.overallMonthlyBudgetCount, 1);
    expect(snapshot.categoryBudgetCount, 1);
    expect(snapshot.recurringBudgetCount, 1);
    expect(snapshot.customCategoryCount, 1);
  });
}
