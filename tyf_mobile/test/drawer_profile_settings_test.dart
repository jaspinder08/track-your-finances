import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tyf_mobile/app/shell/app_drawer.dart';
import 'package:tyf_mobile/app/shell/top_bar.dart' show hideBalanceProvider;
import 'package:tyf_mobile/app/theme/app_theme.dart';
import 'package:tyf_mobile/app/theme/theme_controller.dart';
import 'package:tyf_mobile/features/account/screens/profile_screen.dart';
import 'package:tyf_mobile/features/settings/screens/settings_screen.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';

class _EmptyEntriesNotifier extends EntriesNotifier {
  @override
  Future<List<Entry>> build() async => const [];
}

void main() {
  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Widget wrap(Widget child, SharedPreferences prefs) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        entriesProvider.overrideWith(_EmptyEntriesNotifier.new),
      ],
      child: MaterialApp(theme: AppTheme.light(AccentColor.blue), home: child),
    );
  }

  group('Drawer, Profile & Settings redesign', () {
    testWidgets('Drawer shows interactive profile header and grouped items', (
      tester,
    ) async {
      final prefs = await prefsWith({'user_name': 'Jassi'});
      await tester.pumpWidget(wrap(const Scaffold(body: AppDrawer()), prefs));
      await tester.pumpAndSettle();

      expect(find.text('Hello, Jassi'), findsOneWidget);
      expect(find.text('View your profile'), findsOneWidget);
      expect(find.text('YOUR FINANCES'), findsOneWidget);
      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('Categories'), findsOneWidget);
      expect(find.text('Savings goals'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('How to use TYF'), findsOneWidget);
      expect(find.text('Rate TYF'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Recommend TYF'),
        150,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Recommend TYF'), findsOneWidget);
      // Removed Tools items, Help & Support subpage link, duplicate Profile list item, placeholder bug report, and future items stay hidden.
      expect(find.text('Help & Support'), findsNothing);
      expect(find.text('Tools'), findsNothing);
      expect(find.text('Scan SMS'), findsNothing);
      expect(find.text('Backup & Restore'), findsNothing);
      expect(find.text('Financial Reports'), findsNothing);
      expect(find.text('Profile'), findsNothing);
      expect(find.text('Report a Bug'), findsNothing);
      expect(find.text('Recurring Transactions'), findsNothing);
      expect(find.text('Import Transactions'), findsNothing);
    });

    testWidgets(
      'Profile hides removed summary cards and edits name via sheet',
      (tester) async {
        final prefs = await prefsWith({'user_name': 'Jassi'});
        await tester.pumpWidget(wrap(const ProfileScreen(), prefs));
        await tester.pumpAndSettle();

        expect(find.text('Jassi'), findsOneWidget);
        expect(find.text('Personal profile'), findsOneWidget);
        expect(find.text('Backup & Restore'), findsOneWidget);
        expect(find.text('Export to CSV'), findsOneWidget);
        expect(find.text('Download financial report'), findsOneWidget);
        expect(find.text('Accounts'), findsNothing);
        expect(find.text('Hide balance'), findsNothing);
        expect(find.text('Transactions'), findsNothing);
        expect(find.text('Budgets'), findsNothing);

        await tester.tap(find.byTooltip('Edit name'));
        await tester.pumpAndSettle();
        expect(find.text('Edit name'), findsOneWidget);

        await tester.enterText(find.byType(TextFormField), 'Alex');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(prefs.getString('user_name'), 'Alex');
        expect(find.text('Alex'), findsOneWidget);
      },
    );

    testWidgets('Settings shows current options and toggles Hide balance', (
      tester,
    ) async {
      final prefs = await prefsWith({});
      await tester.pumpWidget(wrap(const SettingsScreen(), prefs));
      await tester.pumpAndSettle();

      expect(find.text('Theme & accent colour'), findsOneWidget);
      expect(find.text('Currency'), findsOneWidget);
      expect(find.text('Daily reminder'), findsOneWidget);
      expect(find.text('Budget alerts'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('About TYF'), 150);
      expect(find.text('Help & Support'), findsWidgets);
      expect(find.text('About TYF'), findsWidgets);
      // Moved or hidden items.
      expect(find.text('Backup & Restore'), findsNothing);
      expect(find.text('My month starts on'), findsNothing);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      expect(container.read(hideBalanceProvider), isFalse);
      await tester.ensureVisible(find.text('Hide balance'));
      await tester.tap(find.text('Hide balance'));
      await tester.pumpAndSettle();
      expect(container.read(hideBalanceProvider), isTrue);
      expect(prefs.getBool('hide_balance'), isTrue);
    });
  });
}
