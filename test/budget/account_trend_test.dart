import 'package:flutter_test/flutter_test.dart';
import 'package:pecule/budget/account_trend.dart';
import 'package:pecule/budget/account_types.dart';
import 'package:pecule/budget/budget_math.dart';
import 'package:pecule/core/month.dart';
import 'package:pecule/data/database.dart';

final _today = DateTime(2026, 12, 20, 15);

TransactionRow _line(
  String date,
  int amount, {
  String payee = 'Shop',
  String account = 'a',
  String? category,
  String? transfer,
}) => TransactionRow(
  id: '$account $date $amount $payee',
  accountId: account,
  date: date,
  payee: payee,
  memo: '',
  amount: amount,
  categoryId: category,
  inflow: false,
  cleared: true,
  transferId: transfer,
  pending: false,
  bankLabel: '',
  deleted: false,
  reconciled: false,
);

ScheduledRow _planned(String date, int amount, {String payee = 'Boss'}) =>
    ScheduledRow(
      id: '$date $payee',
      accountId: 'a',
      date: date,
      payee: payee,
      memo: '',
      amount: amount,
      inflow: amount > 0,
      deleted: false,
    );

AccountTrend? _trend(
  List<TransactionRow> lines, {
  String type = checkingType,
  List<ScheduledRow> scheduled = const [],
}) {
  final account = AccountRow(
    id: 'a',
    name: 'Account',
    kind: kindOfType(type),
    type: type,
    deleted: false,
    pinned: false,
  );
  CategoryRow category(String id, {String? account}) => CategoryRow(
    id: id,
    groupId: 'g',
    name: id,
    position: 0,
    hidden: false,
    goalRefill: false,
    goalRepeat: false,
    deleted: false,
    accountId: account,
  );
  return AccountTrend.of(
    BudgetData(
      groups: const [GroupRow(id: 'g', name: 'G', position: 0, deleted: false)],
      categories: [
        category('food'),
        if (account.kind == 'credit') category('pay', account: 'a'),
      ],
      assignments: const [],
      accounts: [account],
      transactions: lines,
      scheduled: scheduled,
    ),
    account,
    _today,
  );
}

void main() {
  test('the past goes back thirty days, or to the first transaction', () {
    final old = _trend([
      _line('2026-01-01', 100000, payee: openingPayee),
      _line('2026-11-20', -1000),
      _line('2026-11-21', -2000),
      _line('2026-12-20', -500),
      _line('2026-12-21', -9999),
    ])!;
    expect(old.past, hasLength(trendDays + 1));
    expect((old.past.first, old.past[1], old.balance), (99000, 97000, 96500));

    final young = _trend([_line('2026-12-18', 100), _line('2026-12-20', 50)])!;
    expect(young.past, [100, 100, 150]);
    expect(_trend([]), isNull);
    expect(_trend([_line('2026-12-01', -5)], type: loanType), isNull);
  });

  test('a month is held against the one before by the same day', () {
    final t = _trend([
      _line('2026-11-01', 500000, payee: openingPayee),
      _line('2026-11-03', 200000),
      _line('2026-11-20', -3000),
      _line('2026-11-21', -4000),
      _line('2026-12-02', 210000),
      _line('2026-12-03', -700),
      _line('2026-12-04', -900, payee: adjustmentPayee),
    ])!;
    expect(t.month, (inflow: 210000, outflow: 700));
    expect(t.before, (inflow: 200000, outflow: 3000));
    expect(t.beforeDay, DateTime(2026, 11, 20));
  });

  test('the outlook counts what is scheduled and the usual pace', () {
    // 90 days at 10 € each.
    final o = _trend(
      [
        _line('2026-01-01', 100000, payee: openingPayee),
        _line('2026-12-01', -90000, category: 'food'),
      ],
      scheduled: [
        _planned('2026-12-24', -5000, payee: 'Rent'),
        _planned('2026-12-28', 200000),
      ],
    )!.outlook!;
    expect(o.balance.take(5), [10000, 9000, 8000, 7000, 1000]);
    expect(o.underAt, 6);
    expect((o.low, o.lowAt), (-2000, 7));
    expect(o.income, (day: 8, payee: 'Boss'));
    expect(o.balance, hasLength(trendDays + 1));
  });

  test('an account below zero gets back over it, or does not', () {
    final lines = [_line('2026-01-01', -5000, payee: openingPayee)];
    final back = _trend(lines, scheduled: [_planned('2026-12-25', 8000)])!;
    expect(back.outlook!.backAt, 5);
    final not = _trend(lines, scheduled: [_planned('2026-12-25', 1000)])!;
    expect(not.outlook!.backAt, isNull);
    expect(_trend(lines)!.outlook, isNull, reason: 'nothing tells more');
  });

  test('a card is held against what its category keeps', () {
    final t = _trend([
      _line('2026-12-05', -6000, category: 'food'),
      // Without a category, nothing is kept for it.
      _line('2026-12-06', -1000),
    ], type: creditCardType)!;
    expect((t.balance, t.setAside, t.outlook), (-7000, 6000, null));
  });

  test('money put away is followed by the month', () {
    final t = _trend([
      _line('2026-08-10', 100000, payee: openingPayee),
      _line('2026-09-10', 20000, transfer: 'b'),
      _line('2026-11-10', 1500, payee: adjustmentPayee),
      _line('2026-12-10', 20000, transfer: 'c'),
    ], type: investmentType)!;
    expect(t.ends, [
      (const Month(2026, 8), 100000),
      (const Month(2026, 9), 120000),
      (const Month(2026, 10), 120000),
      (const Month(2026, 11), 121500),
      (const Month(2026, 12), 141500),
    ]);
    expect((t.change, t.put, t.outlook), (41500, 40000, null));

    final long = _trend([_line('2024-01-10', 100)], type: savingsType)!;
    expect(long.ends, hasLength(13));
    expect(
      _trend([_line('2026-12-10', 100)], type: savingsType)!.ends,
      isEmpty,
    );
  });
}
