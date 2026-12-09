import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tyf_mobile/app/theme/theme_controller.dart';
import 'package:tyf_mobile/features/sms/sms_watch.dart';
import 'package:tyf_mobile/features/budgets/data/budget_repository.dart';
import 'package:tyf_mobile/features/notifications/notifications.dart';
import 'package:tyf_mobile/features/reports/pdf_report.dart';
import 'package:tyf_mobile/features/support/support.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('feedback email: address, subject and device details', () {
    final u = feedbackUri(FeedbackKind.bug, 'TYF 1.0.0 · Pixel 8');
    expect(u.scheme, 'mailto');
    expect(u.path, supportEmail);
    expect(u.queryParameters['subject'], 'TYF bug report');
    expect(u.queryParameters['body'], contains('Steps to reproduce'));
    expect(u.queryParameters['body'], contains('Pixel 8'));
    expect(u.query, isNot(contains('+'))); // spaces stay spaces in mail apps
  });

  test('budget alerts fire once per level per month', () {
    BudgetProgress p(int spent) => BudgetProgress(
      const CategoryBudget(category: 'Food', limitPaise: 10000),
      spent,
      null,
    );
    const m = '2026-11';
    expect(budgetAlertLevel(p(5000), {}, m), isNull);
    expect(budgetAlertLevel(p(8500), {}, m), 'near');
    expect(budgetAlertLevel(p(8500), {'$m|Food|near'}, m), isNull);
    expect(budgetAlertLevel(p(12000), {'$m|Food|near'}, m), 'over');
    expect(
      budgetAlertLevel(p(12000), {'$m|Food|near', '$m|Food|over'}, m),
      isNull,
    );
  });

  test('local reminders and SMS alerts work without Firebase', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' || 'requestNotificationsPermission' => true,
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final settings = container.read(notificationPrefsProvider.notifier);

    expect(await settings.setDailyReminder(true), isTrue);
    await settings.setReminderTime(const TimeOfDay(hour: 19, minute: 30));
    expect(await settings.setBudgetAlerts(true), isTrue);
    expect(prefs.getBool('notif_daily'), isTrue);
    expect(prefs.getBool('notif_budget'), isTrue);
    expect(calls.where((call) => call.method == 'zonedSchedule'), hasLength(2));

    const sms =
        'Rs.450.00 debited from A/c XX1234 on 20-11-26 to VPA '
        'swiggy@icici UPI Ref 123456789.';
    // A text from a phone number is never treated as a bank transaction.
    await handleIncomingSms(sms, null, sender: '+919876543210');
    expect(calls.where((call) => call.method == 'show'), isEmpty);
    await handleIncomingSms(sms, null, sender: 'AX-HDFCBK');
    final alert = calls.singleWhere((call) => call.method == 'show');
    expect(alert.arguments['payload'], smsNotificationPayload);
    // The same payment reported again (e.g. by the UPI app) isn't notified twice.
    await handleIncomingSms(sms, null, sender: 'VM-PAYTMB');
    expect(calls.where((call) => call.method == 'show'), hasLength(1));
    await prefs.setBool('sms_tracking', false);
    await handleIncomingSms(sms, null, sender: 'AX-HDFCBK');
    expect(calls.where((call) => call.method == 'show'), hasLength(1));

    expect(await settings.setDailyReminder(false), isTrue);
    expect(calls.last.method, 'cancel');
  });

  test('PDF report builds a real PDF', () async {
    final d = DateTime(2026, 11, 5);
    final bytes = await buildMonthPdf([
      Entry(
        id: '1',
        data: EntryDraft(
          type: EntryType.expense,
          amountPaise: 45000,
          date: d,
          name: 'Swiggy',
          category: 'Food',
          paymentMethod: 'UPI',
        ),
        createdAt: d,
        updatedAt: d,
      ),
    ], DateTime(2026, 11));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });
}
