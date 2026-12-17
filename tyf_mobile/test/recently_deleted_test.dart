import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';
import 'package:tyf_mobile/features/transactions/screens/recently_deleted_screen.dart';

Entry _e(String id, DateTime updated, {bool deleted = true}) => Entry(
  id: id,
  data: EntryDraft(
    type: EntryType.expense,
    amountPaise: 100,
    date: DateTime(2026),
  ),
  createdAt: DateTime.utc(2026),
  updatedAt: updated,
  isDeleted: deleted,
);

void main() {
  test('lists entries deleted in the last 30 days, newest first', () {
    final now = DateTime.utc(2026, 12, 10, 12);
    final list = recentlyDeleted([
      _e('old', now.subtract(const Duration(days: 31))),
      _e('week', now.subtract(const Duration(days: 7))),
      _e('today', now.subtract(const Duration(hours: 1))),
      _e('live', now, deleted: false),
    ], now);
    expect(list.map((e) => e.id), ['today', 'week']);
  });
}
