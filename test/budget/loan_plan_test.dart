import 'package:flutter_test/flutter_test.dart';
import 'package:pecule/budget/budget_math.dart';
import 'package:pecule/budget/loan_plan.dart';
import 'package:pecule/budget/loans.dart';
import 'package:pecule/core/month.dart';
import 'package:pecule/data/database.dart';

final _today = DateTime(2026, 12, 20);

AccountRow _loan({int? rate, int? insurance, int? other}) => AccountRow(
  id: 'loan',
  name: 'Moto',
  kind: 'tracking',
  type: 'Prêt',
  deleted: false,
  pinned: false,
  loanRate: rate,
  loanInsurance: insurance,
  loanOther: other,
);

TransactionRow _line(String date, int amount, {String payee = ''}) =>
    TransactionRow(
      id: '$date $amount $payee',
      accountId: 'loan',
      date: date,
      payee: payee,
      memo: '',
      amount: amount,
      inflow: false,
      cleared: true,
      pending: false,
      bankLabel: '',
      deleted: false,
      reconciled: false,
    );

ScheduledRow _planned(
  String date,
  int amount, {
  String accountId = 'bank',
  String? to = 'loan',
  String every = 'month',
}) => ScheduledRow(
  id: 'planned',
  accountId: accountId,
  transferAccountId: to,
  date: date,
  payee: '',
  memo: '',
  amount: amount,
  inflow: false,
  every: every,
  deleted: false,
);

LoanPlan _plan(
  List<TransactionRow> lines, {
  AccountRow? loan,
  List<ScheduledRow> scheduled = const [],
}) => LoanPlan.of(
  BudgetData(
    groups: const [],
    categories: const [],
    assignments: const [],
    accounts: const [],
    transactions: lines,
    scheduled: scheduled,
  ),
  loan ?? _loan(),
  _today,
);

final _opening = _line('2026-09-01', -100000, payee: openingPayee);
List<TransactionRow> _paid(List<int> months, {int amount = 10000}) => [
  for (final m in months) _line('2026-${'$m'.padLeft(2, '0')}-05', amount),
];

void main() {
  test('a loan without interest ends when its payments cover it', () {
    final plan = _plan([
      _opening,
      ..._paid([9, 10, 11, 12]),
    ]);
    expect(plan.owed, 60000);
    expect(plan.most, 100000);
    expect(plan.repaid, 40);
    expect(plan.payment, 10000);
    expect(plan.next, const Month(2027, 1));
    expect(plan.nextDay, DateTime(2027, 1, 5));
    final run = plan.run()!;
    expect(run.months, 6);
    expect(run.interest, 0);
    expect(plan.endOf(run.months), const Month(2027, 6));
    expect(plan.balances, [
      (const Month(2026, 9), 90000),
      (const Month(2026, 10), 80000),
      (const Month(2026, 11), 70000),
      (const Month(2026, 12), 60000),
    ]);
  });

  test('a month is charged on what is left, the insurance on top', () {
    final plan = _plan([
      _opening,
      ..._paid([12]),
      _line('2026-12-05', -500, payee: interestPayee),
      _line('2026-12-05', -200, payee: insurancePayee),
    ], loan: _loan(rate: 6000, insurance: 200));
    expect(plan.owed, 90700);
    expect(plan.months.single.principal, 9300);
    final run = plan.run()!;
    // 0.5 % of 907,00, and 2,00, out of the 100,00 paid.
    expect(run.owed[1], 90700 + 454 + 200 - 10000);
    expect(run.owed.last, 0);
    expect(run.months, 10);
  });

  test('paying more ends sooner and costs less', () {
    final plan = _plan([
      _opening,
      ..._paid([12]),
    ], loan: _loan(rate: 6000));
    final base = plan.run()!;
    final more = plan.run(extra: 5000)!;
    final once = plan.run(once: 45000)!;
    expect(more.months, lessThan(base.months));
    expect(more.interest, lessThan(base.interest));
    expect(once.owed.first, plan.owed - 45000);
    expect(once.months, lessThan(base.months));
    expect(plan.run(once: plan.owed)!.months, 0);
  });

  test('a debt its payments do not cover never ends', () {
    final plan = _plan([
      _opening,
      ..._paid([12], amount: 400),
    ], loan: _loan(rate: 6000));
    expect(plan.payment, 400);
    expect(plan.run(), isNull);
    expect(plan.run(extra: 10000), isNotNull);
  });

  test('a lump sum does not change what is usually paid', () {
    final plan = _plan([
      _opening,
      ..._paid([9, 10, 12]),
      ..._paid([11], amount: 30000),
    ]);
    expect(plan.payment, 10000);
  });

  test('payments too far apart say nothing of the next ones', () {
    expect(_plan([_opening]).payment, isNull);
    expect(
      _plan([
        _opening,
        ..._paid([9]),
      ]).payment,
      isNull,
    );
    expect(
      _plan([
        _opening,
        ..._paid([9]),
      ]).run(),
      isNull,
    );
  });

  test('the month in progress only counts once paid', () {
    final plan = _plan([
      _opening,
      ..._paid([11]),
    ]);
    expect(plan.payment, 10000);
    expect(plan.next, const Month(2026, 12));
    // The 5th is gone: nothing says when this one comes.
    expect(plan.nextDay, isNull);
  });

  test('a payment scheduled tells the amount and the day', () {
    final transfer = _plan(
      [_opening],
      scheduled: [_planned('2027-01-10', -20000)],
    );
    expect(transfer.payment, 20000);
    expect(transfer.next, const Month(2027, 1));
    expect(transfer.nextDay, DateTime(2027, 1, 10));
    expect(transfer.run()!.months, 5);
    final direct = _plan(
      [_opening],
      scheduled: [_planned('2027-01-10', 25000, accountId: 'loan', to: null)],
    );
    expect(direct.payment, 25000);
    final other = _plan(
      [_opening],
      scheduled: [_planned('2027-01-10', -20000, every: 'year')],
    );
    expect(other.payment, isNull);
  });

  test('a loan paid off is over', () {
    final plan = _plan([
      _opening,
      ..._paid([11, 12], amount: 50000),
    ]);
    expect(plan.over, isTrue);
    expect(plan.repaid, 100);
    expect(plan.run()!.months, 0);
    expect(_plan(const []).over, isFalse);
  });

  test('corrections and reductions are not payments', () {
    final plan = _plan([
      _opening,
      _line('2026-12-01', 500, payee: adjustmentPayee),
      _line('2026-12-05', 300, payee: loanOtherPayee),
    ]);
    expect(plan.months, isEmpty);
  });

  group('steps', () {
    List<(int, Month, int, bool)> steps(LoanPlan plan) => [
      for (final s in plan.steps(plan.run()))
        (s.share, s.month, s.left, s.done),
    ];

    test('come from what was owed, then from what is planned', () {
      // 1 000,00 paid back 100,00 a month from July.
      final plan = _plan([
        _line('2026-06-15', -100000, payee: openingPayee),
        for (var m = 7; m <= 12; m++)
          _line('2026-${'$m'.padLeft(2, '0')}-05', 10000),
      ]);
      expect(steps(plan), [
        (25, const Month(2026, 9), 70000, true),
        (50, const Month(2026, 11), 50000, true),
        (75, const Month(2027, 2), 20000, false),
        (100, const Month(2027, 4), 0, false),
      ]);
      expect(plan.lastPayment(plan.run()!), 10000);
    });

    test('money borrowed again puts them off', () {
      final plan = _plan([
        _line('2026-08-15', -100000, payee: openingPayee),
        _line('2026-09-05', 60000),
        _line('2026-10-05', -50000),
        _line('2026-11-05', 30000),
        _line('2026-12-05', 1000),
      ]);
      expect(steps(plan).first, (25, const Month(2026, 11), 60000, true));
      expect(steps(plan).where((s) => s.$4), hasLength(1));
    });

    test('several in the same month count as the last', () {
      final plan = _plan([
        _line('2026-11-15', -100000, payee: openingPayee),
        _line('2026-12-05', 80000),
      ]);
      expect(steps(plan), [
        (75, const Month(2026, 12), 20000, true),
        (100, const Month(2027, 1), 0, false),
      ]);
    });

    test('a share is never told before it is reached', () {
      final plan = _plan([
        _line('2026-11-15', -100000, payee: openingPayee),
        _line('2026-12-05', 24900),
      ]);
      expect(plan.repaid, 24);
      expect(steps(plan).first.$4, isFalse);
    });

    test('nothing tells those to come without an end', () {
      final plan = _plan([
        _line('2026-01-15', -100000, payee: openingPayee),
        _line('2026-02-05', 30000),
      ]);
      expect(plan.run(), isNull);
      expect(steps(plan), [(25, const Month(2026, 2), 70000, true)]);
    });

    test('the last payment bears its interest and its charges', () {
      final plan = _plan([
        _line('2026-11-15', -30000, payee: openingPayee),
        _line('2026-12-05', 20000),
      ], loan: _loan(rate: 12000, insurance: 500));
      final run = plan.run()!;
      expect((run.months, plan.lastPayment(run)), (1, 10600));
    });
  });
}
