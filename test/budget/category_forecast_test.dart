import 'package:flutter_test/flutter_test.dart';
import 'package:pecule/budget/budget_math.dart';
import 'package:pecule/budget/schedule.dart';
import 'package:pecule/budget/split.dart';
import 'package:pecule/core/month.dart';
import 'package:pecule/data/database.dart';

const _december = Month(2026, 12);
const _january = Month(2027, 1);

AccountRow _account(String id, String kind) => AccountRow(
  id: id,
  name: id,
  type: '',
  kind: kind,
  pinned: false,
  deleted: false,
);

ScheduledRow _scheduled(
  String date,
  int amount, {
  Repeat? every,
  String? category = 'c',
  List<SplitShare> split = const [],
  String account = 'bank',
  bool deleted = false,
}) => ScheduledRow(
  id: '$date$amount',
  accountId: account,
  date: date,
  payee: '',
  memo: '',
  amount: amount,
  categoryId: split.isEmpty ? category : null,
  split: encodeSplit(split),
  inflow: false,
  every: every?.name,
  day: int.parse(date.substring(8)),
  deleted: deleted,
);

CategoryForecast _forecast(
  List<ScheduledRow> scheduled, {
  Month month = _december,
  int assigned = 10000,
}) {
  final data = BudgetData(
    groups: const [GroupRow(id: 'g', name: 'g', position: 0, deleted: false)],
    categories: const [
      CategoryRow(
        id: 'c',
        groupId: 'g',
        name: 'c',
        position: 0,
        hidden: false,
        deleted: false,
        goalRefill: false,
        goalRepeat: false,
      ),
    ],
    assignments: [
      AssignmentRow(
        id: 'c|2026-12',
        categoryId: 'c',
        month: '2026-12',
        amount: assigned,
      ),
    ],
    accounts: [_account('bank', 'cash'), _account('house', 'tracking')],
    transactions: const [],
    scheduled: scheduled,
  );
  final budget = computeBudget(data, month);
  return categoryForecast(data, budget, lineOf(budget, 'c')!);
}

List<String> _days(CategoryForecast f) => [
  for (final o in f.coming) dayKey(o.date),
];

void main() {
  test('a month counts each occurrence that falls in it, no other', () {
    final weekly = [_scheduled('2026-12-22', -1000, every: Repeat.week)];
    final december = _forecast(weekly);
    expect(_days(december), ['2026-12-22', '2026-12-29']);
    expect((december.total, december.available), (-2000, 8000));

    final january = _forecast(weekly, month: _january);
    expect(_days(january), [
      '2027-01-05',
      '2027-01-12',
      '2027-01-19',
      '2027-01-26',
    ]);
    // What December still expects is taken from what it carries over.
    expect(
      (january.earlier, january.total, january.available),
      (-2000, -4000, 4000),
    );
  });

  test('a month that ends below zero carries nothing over', () {
    final monthly = [_scheduled('2026-12-28', -15000, every: Repeat.month)];
    expect(_forecast(monthly).available, -5000);
    final january = _forecast(monthly, month: _january);
    expect((january.earlier, january.available), (-10000, -15000));
  });

  test('only what is filed in the category from the budget counts', () {
    final f = _forecast([
      _scheduled(
        '2026-12-23',
        -3000,
        split: [
          (categoryId: 'c', amount: -1000),
          (categoryId: 'other', amount: -2000),
        ],
      ),
      _scheduled('2026-12-24', -500, category: 'other'),
      _scheduled('2026-12-25', -500, account: 'house'),
      _scheduled('2026-12-26', -500, deleted: true),
    ]);
    expect(_days(f), ['2026-12-23']);
    expect((f.total, f.available), (-1000, 9000));
  });

  test('a category that expects nothing says nothing', () {
    final f = _forecast([_scheduled('2027-01-05', -1000)]);
    expect(f.isEmpty, isTrue);
    expect(f.available, 10000);
  });
}
