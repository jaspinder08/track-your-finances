import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tyf_mobile/app/theme/app_theme.dart';
import 'package:tyf_mobile/app/theme/theme_controller.dart';
import 'package:tyf_mobile/features/backup/backup_controller.dart';
import 'package:tyf_mobile/features/backup/backup_files.dart';
import 'package:tyf_mobile/features/backup/backup_repository.dart';
import 'package:tyf_mobile/features/backup/backup_screen.dart';
import 'package:tyf_mobile/features/backup/backup_snapshot.dart';
import 'package:tyf_mobile/database/database_helper.dart';

class _FakeBackupFiles extends BackupFiles {
  @override
  Future<bool> save(String name, bytes) async => true;

  @override
  Future<bool> share(String name, bytes, Rect? origin) async => true;
}

void main() {
  Future<Widget> buildScreen({bool restoreOnly = false}) async {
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
        home: BackupScreen(restoreOnly: restoreOnly),
      ),
    );
  }

  testWidgets('BackupScreen displays status, create, restore, and privacy', (
    tester,
  ) async {
    await tester.pumpWidget(await buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Backup & Restore'), findsOneWidget);
    expect(find.text('No backup saved yet'), findsOneWidget);
    expect(find.text('Save backup file'), findsOneWidget);
    expect(find.text('Share backup file'), findsOneWidget);
    expect(find.text('Restore from file'), findsOneWidget);
    expect(
      find.textContaining('TYF does not upload backups automatically.'),
      findsOneWidget,
    );
  });

  testWidgets('BackupScreen restoreOnly hides Backup Status and Create Backup', (
    tester,
  ) async {
    await tester.pumpWidget(await buildScreen(restoreOnly: true));
    await tester.pumpAndSettle();

    expect(find.text('Restore from file'), findsOneWidget);
    expect(find.text('Backup Status'), findsNothing);
    expect(find.text('Save backup file'), findsNothing);
  });

  testWidgets('Password dialog enforces 12-char min and confirmation match', (
    tester,
  ) async {
    await tester.pumpWidget(await buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save backup file'));
    await tester.pumpAndSettle();

    expect(find.text('Protect your backup'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'short');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Use at least 12 characters'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField).first,
      'valid-long-passphrase',
    );
    await tester.enterText(find.byType(TextFormField).last, 'mismatch');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Passwords do not match'), findsOneWidget);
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
