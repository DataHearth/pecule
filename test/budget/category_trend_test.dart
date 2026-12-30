import 'package:flutter_test/flutter_test.dart';
import 'package:pecule/budget/budget_math.dart';
import 'package:pecule/budget/category_trend.dart';
import 'package:pecule/budget/schedule.dart';
import 'package:pecule/core/month.dart';
import 'package:pecule/data/database.dart';

const _december = Month(2026, 12);

TransactionRow _line(String date, int amount, {String payee = 'Shop'}) =>
    TransactionRow(
      id: '$date $amount $payee',
      accountId: 'bank',
      date: date,
      payee: payee,
      memo: '',
      amount: amount,
      categoryId: 'food',
      inflow: false,
      cleared: true,
      pending: false,
      bankLabel: '',
      deleted: false,
      reconciled: false,
    );

CategoryTrend _trend(
  List<TransactionRow> lines, {
  Map<String, int> assigned = const {},
  List<ScheduledRow> scheduled = const [],
  Month month = _december,
  int today = 20,
  String? goalKind,
}) {
  final data = BudgetData(
    groups: const [GroupRow(id: 'g', name: 'G', position: 0, deleted: false)],
    categories: [
      CategoryRow(
        id: 'food',
        groupId: 'g',
        name: 'Food',
        position: 0,
        hidden: false,
        goalKind: goalKind,
        goalAmount: goalKind == null ? null : 100000,
        goalRefill: false,
        goalRepeat: false,
        deleted: false,
      ),
    ],
    assignments: [
      for (final MapEntry(key: month, value: amount) in assigned.entries)
        AssignmentRow(
          id: month,
          categoryId: 'food',
          month: month,
          amount: amount,
        ),
    ],
    accounts: const [
      AccountRow(
        id: 'bank',
        name: 'Bank',
        kind: 'cash',
        deleted: false,
        pinned: false,
      ),
    ],
    transactions: lines,
    scheduled: scheduled,
  );
  final budget = computeBudget(data, month);
  final line = lineOf(budget, 'food')!;
  return CategoryTrend.of(
    data,
    budget,
    line,
    categoryForecast(data, budget, line),
    DateTime(2026, 12, today, 18),
  );
}

/// Three purchases of 40,00 by the 15th.
final _often = [
  for (final day in ['03', '09', '15']) _line('2026-12-$day', -4000),
];

void main() {
  test('what is left is shared among the days after today', () {
    final p = _trend(_often, assigned: {'2026-12': 34000}).pace!;
    expect((p.left, p.daysLeft, p.allowed), (22000, 11, 2000));
    expect((p.elapsed, p.used, p.perDay), (65, 35, 600));
    expect(p.runsOut, isNull);
  });

  test('a pace too fast tells the day nothing is left', () {
    final p = _trend(_often, assigned: {'2026-12': 15000}).pace!;
    // 30,00 left at 6,00 a day: five days, and nothing on the sixth.
    expect(p.runsOut, DateTime(2026, 12, 26));
    final early = _trend(
      [
        for (final day in ['01', '02', '03']) _line('2026-12-$day', -4000),
      ],
      assigned: {'2026-12': 15000},
      today: 4,
    ).pace!;
    expect(early.runsOut, isNull, reason: 'a few days tell little');
  });

  test('what is scheduled is taken out first', () {
    final p = _trend(
      _often,
      assigned: {'2026-12': 34000},
      scheduled: const [
        ScheduledRow(
          id: 's',
          accountId: 'bank',
          date: '2026-12-28',
          payee: 'Market',
          memo: '',
          amount: -11000,
          categoryId: 'food',
          inflow: false,
          deleted: false,
        ),
      ],
    ).pace!;
    expect((p.left, p.allowed, p.planned), (11000, 1000, true));
  });

  test('a bill, savings and another month have no pace', () {
    final bill = [_line('2026-12-05', -4000)];
    expect(_trend(bill, assigned: {'2026-12': 9000}).pace, isNull);
    expect(
      _trend(_often, assigned: {'2026-12': 9000}, goalKind: 'balance').pace,
      isNull,
    );
    expect(_trend(_often, month: _december.next).pace, isNull);
  });

  test('the months start when the category was first used', () {
    final t = _trend(
      [
        _line('2026-09-10', -10000),
        _line('2026-10-10', -11000),
        _line('2026-11-10', -12000),
        _line('2026-12-10', -500),
      ],
      assigned: {'2026-09': 10000, '2026-10': 11000, '2026-11': 9000},
    );
    expect(t.months.map((m) => m.month.month), [9, 10, 11, 12]);
    expect(
      (t.closed.length, t.low, t.high, t.average),
      (3, 10000, 12000, 11000),
    );
    expect((t.steady, t.overs), (true, 1));
    expect(t.kind, CategoryKind.spending);

    final next = _trend(_often, month: _december.next);
    expect(next.closed, isEmpty, reason: 'December is not over');
    expect(next.months, hasLength(2));
  });

  test('money that only piles up is savings', () {
    final t = _trend([], assigned: {'2026-10': 5000, '2026-12': 7000});
    expect((t.kind, t.gained), (CategoryKind.saving, 7000));
    expect(t.months, hasLength(3));
  });

  test('payees come by what they were paid in the month', () {
    final t = _trend([
      _line('2026-11-30', -99999, payee: 'Old'),
      _line('2026-12-01', -100, payee: 'Small'),
      _line('2026-12-02', -300, payee: 'Large'),
      _line('2026-12-03', -300, payee: 'Large'),
    ]);
    expect(
      [for (final p in t.payees) (p.payee, p.total)],
      [('Large', 600), ('Small', 100)],
    );
  });
}
