import 'package:flutter_test/flutter_test.dart';
import 'package:pecule/budget/budget_math.dart';
import 'package:pecule/budget/split.dart';
import 'package:pecule/budget/transaction_facts.dart';
import 'package:pecule/core/month.dart';
import 'package:pecule/data/database.dart';

TransactionRow _line(
  String date,
  int amount, {
  String payee = 'Bistrot',
  String? category = 'food',
  String? transfer,
  String? split,
}) => TransactionRow(
  id: '$date $amount',
  accountId: 'bank',
  date: date,
  payee: payee,
  memo: '',
  amount: amount,
  categoryId: split == null ? category : null,
  inflow: false,
  cleared: true,
  transferId: transfer,
  pending: false,
  bankLabel: '',
  deleted: false,
  reconciled: false,
  split: split,
);

CategoryRow _category(String id) => CategoryRow(
  id: id,
  groupId: 'group',
  name: id,
  position: 0,
  hidden: false,
  goalRefill: false,
  goalRepeat: false,
  deleted: false,
);

BudgetData _data(List<TransactionRow> lines, {int assigned = 0}) => BudgetData(
  groups: const [
    GroupRow(id: 'group', name: 'Group', position: 0, deleted: false),
  ],
  categories: [_category('food'), _category('home')],
  assignments: [
    AssignmentRow(
      id: 'a',
      categoryId: 'food',
      month: '2026-12',
      amount: assigned,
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
);

void main() {
  PayeeHabit? habit(List<int> amounts) {
    final lines = [
      for (final (i, amount) in amounts.indexed)
        _line('2026-${'${i + 1}'.padLeft(2, '0')}-05', -amount),
    ];
    return payeeHabit(_data(lines), lines.last);
  }

  test('a transaction is compared with those before it', () {
    final h = habit([9000, 1000, 1000, 1000, 1000, 1000, 1200])!;
    expect(h.visits.map((v) => v.amount), [1000, 1000, 1000, 1000, 1000, 1200]);
    expect(h.usual, 1000);
    expect(h.habit, Habit.more);
    expect(h.yearCount, 7);
    expect(h.yearTotal, 15200);
    expect(habit([1000, 1000, 1040])!.habit, Habit.same);
    expect(habit([1000, 1000, 800])!.habit, Habit.less);
    expect(habit([1000, 1000, 500])!.habit, Habit.muchLess);
    expect(habit([1000, 1000, 2000])!.habit, Habit.muchMore);
  });

  test('one or two times make no habit', () {
    expect(habit([1000])!.first, isTrue);
    expect(habit([1000])!.habit, isNull);
    expect(habit([1000, 1200])!.first, isFalse);
    expect(habit([1000, 1200])!.usual, isNull);
  });

  test('what came later, or the other way, is left out', () {
    final t = _line('2026-06-05', -1000);
    final data = _data([
      _line('2026-05-05', -1000, payee: 'BISTROT'),
      t,
      _line('2026-05-20', 300),
      _line('2026-07-05', -9000),
      _line('2025-06-05', -700),
    ]);
    final h = payeeHabit(data, t)!;
    expect(h.visits.map((v) => v.amount), [700, 1000, 1000]);
    // The same day a year before is a thirteenth month.
    expect(h.yearCount, 2);
  });

  test('what the app writes itself has no habit', () {
    for (final payee in ['', openingPayee, adjustmentPayee]) {
      final t = _line('2026-06-05', -1000, payee: payee);
      expect(payeeHabit(_data([t]), t), isNull);
    }
    final alone = _line('2026-06-05', -1000, transfer: 'other');
    expect(payeeHabit(_data([alone]), alone), isNull);
  });

  test('a transaction weighs in what its category spent that month', () {
    final t = _line('2026-12-13', -4850);
    final data = _data([
      t,
      _line('2026-12-02', -17910),
      _line('2026-11-02', -5000),
    ], assigned: 12000);
    final w = categoryWeights(data, t).single;
    expect(w.month, const Month(2026, 12));
    expect(w.spent, 22760);
    expect(w.others, 17910);
    expect(w.percent, 21);
    expect(w.left, 0);
    expect(w.line.available, 12000 - 22760);
  });

  test('a refund does not make a transaction weigh more than all', () {
    final t = _line('2026-12-13', -4000);
    final data = _data([t, _line('2026-12-14', 3000)], assigned: 5000);
    final w = categoryWeights(data, t).single;
    expect(w.percent, 100);
    expect(w.others, 0);
    expect(w.left, 4000);
  });

  test('a split weighs in each of its categories, money in in none', () {
    final split = _line(
      '2026-12-13',
      -3000,
      split: encodeSplit([
        (categoryId: 'food', amount: -1000),
        (categoryId: 'home', amount: -2000),
      ]),
    );
    expect(categoryWeights(_data([split]), split).map((w) => w.amount), [
      1000,
      2000,
    ]);
    final refund = _line('2026-12-13', 3000);
    expect(categoryWeights(_data([refund]), refund), isEmpty);
  });
}
