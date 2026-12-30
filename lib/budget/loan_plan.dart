import 'dart:math' as math;

import '../core/month.dart';
import '../data/database.dart';
import 'budget_math.dart';
import 'loans.dart';
import 'schedule.dart';

/// What one month of a loan was paid, and what the charges took of it.
typedef LoanMonth = ({
  Month month,
  int paid,
  int interest,
  int insurance,
  int other,
});

extension LoanMonthShare on LoanMonth {
  /// What the debt really went down by.
  int get principal => paid - interest - insurance - other;
}

/// How a loan goes from a debt to nothing: what is owed at the end of each
/// month to come, today first, and the interest charged on the way.
typedef LoanRun = ({List<int> owed, int interest});

extension LoanRunLength on LoanRun {
  /// Payments left.
  int get months => owed.length - 1;
}

/// A share of a loan paid back, in percent: the month it was or will be
/// reached in, and what is then left.
typedef LoanStep = ({int share, Month month, int left, bool done});

/// Longer than any loan is given for: past it, the debt is said not to end.
const _longest = 600;

/// Where a loan stands, from its lines up to today.
class LoanPlan {
  const LoanPlan._({
    required this.loan,
    required this.owed,
    required this.most,
    required this.months,
    required this.balances,
    required this.payment,
    required this.next,
    required this.nextDay,
  });

  /// Reads the account [loan] in [data].
  factory LoanPlan.of(BudgetData data, AccountRow loan, DateTime today) {
    final key = dayKey(today);
    final now = Month.of(today);
    final lines = [
      for (final t in data.transactions)
        if (!t.deleted &&
            t.accountId == loan.id &&
            t.date != null &&
            t.date!.compareTo(key) <= 0)
          t,
    ]..sort((a, b) => a.date!.compareTo(b.date!));

    final byMonth = <Month, LoanMonth>{};
    final paidOn = <Month, String>{};
    var balance = 0;
    var lowest = 0;
    Month? since;
    final closing = <Month, int>{};
    for (final (i, t) in lines.indexed) {
      final month = Month.parse(t.date!);
      balance += t.amount;
      // Within a day, the order of the lines says nothing.
      if (i + 1 == lines.length || lines[i + 1].date != t.date) {
        lowest = math.min(lowest, balance);
      }
      if (balance < 0) since ??= month;
      closing[month] = balance;
      final m =
          byMonth[month] ??
          (month: month, paid: 0, interest: 0, insurance: 0, other: 0);
      if (isLoanPayment(t)) paidOn[month] ??= t.date!;
      byMonth[month] = (
        month: month,
        paid: m.paid + (isLoanPayment(t) ? t.amount : 0),
        interest: m.interest - (t.payee == interestPayee ? t.amount : 0),
        insurance: m.insurance - (t.payee == insurancePayee ? t.amount : 0),
        other: m.other - (t.payee == loanOtherPayee ? t.amount : 0),
      );
    }
    final months = [
      for (final m in byMonth.values)
        if (m.paid > 0) m,
    ]..sort((a, b) => a.month.compareTo(b.month));
    final balances = <(Month, int)>[];
    if (since != null) {
      var at = 0;
      for (var m = since; m.compareTo(now) <= 0; m = m.next) {
        at = closing[m] ?? at;
        balances.add((m, math.max(0, -at)));
      }
    }

    final planned = _planned(data, loan);
    final paidNow = months.isNotEmpty && months.last.month == now;
    var next = paidNow ? now.next : now;
    DateTime? nextDay;
    if (planned != null) {
      final day = parseDay(planned.date!);
      if (Month.of(day).compareTo(next) >= 0) {
        next = Month.of(day);
        nextDay = day;
      }
    } else if (paidOn.isNotEmpty) {
      // The day of the month the last payment was made on.
      final day = DateTime(
        next.year,
        next.month,
        math.min(
          parseDay(paidOn[months.last.month]!).day,
          DateTime(next.year, next.month + 1, 0).day,
        ),
      );
      if (dayKey(day).compareTo(key) >= 0) nextDay = day;
    }
    return LoanPlan._(
      loan: loan,
      owed: math.max(0, -balance),
      most: -lowest,
      months: months,
      balances: balances,
      payment: planned == null
          ? _usual(months, now)
          : _toLoan(planned, loan).abs(),
      next: next,
      nextDay: nextDay,
    );
  }

  final AccountRow loan;

  /// What is still to be paid back.
  final int owed;

  /// The most that was ever owed.
  final int most;

  /// The months a payment was made in, oldest first.
  final List<LoanMonth> months;

  /// What was owed as each month ended, today for the last one, from the
  /// first month anything was.
  final List<(Month, int)> balances;

  /// What is paid each month: the one scheduled, else the usual one. Null when
  /// too many months went without a payment to tell.
  final int? payment;

  /// The month of the next payment, and its day when it can be told.
  final Month next;
  final DateTime? nextDay;

  bool get over => owed == 0 && most > 0;

  /// The share of the debt paid back, in percent, never ahead of a step not
  /// yet reached.
  int get repaid => most == 0 ? 0 : 100 * (most - owed) ~/ most;

  /// The quarters of the debt, those reached first, then those [run] leads to.
  /// Of several reached in the same month, the last stands for all.
  List<LoanStep> steps(LoanRun? run) {
    final steps = <LoanStep>[];
    for (final share in const [25, 50, 75, 100]) {
      final target = most * (100 - share) ~/ 100;
      LoanStep? step;
      if (owed <= target) {
        // Money borrowed again meanwhile puts the step off.
        for (final (month, left) in balances.reversed) {
          if (left > target) break;
          step = (share: share, month: month, left: left, done: true);
        }
      } else if (run != null) {
        final at = run.owed.indexWhere((left) => left <= target);
        step = (
          share: share,
          month: endOf(at),
          left: run.owed[at],
          done: false,
        );
      }
      if (step == null) continue;
      if (steps.lastOrNull case final last?
          when last.done == step.done && last.month == step.month) {
        steps.removeLast();
      }
      steps.add(step);
    }
    return steps;
  }

  /// What the last payment of [run] comes to, most often less than the others.
  int lastPayment(LoanRun run) {
    final left = run.owed[run.months - 1];
    return left +
        monthlyInterest(left, loan.loanRate ?? 0) +
        (loan.loanInsurance ?? 0) +
        (loan.loanOther ?? 0);
  }

  /// What is left to pay from the next payment on, with [extra] on top of each
  /// and [once] paid today; null when the debt never ends, or when nothing
  /// says what is paid.
  LoanRun? run({int extra = 0, int once = 0}) {
    final payment = this.payment;
    if (payment == null) return null;
    final fees = (loan.loanInsurance ?? 0) + (loan.loanOther ?? 0);
    var left = math.max(0, owed - once);
    final at = [left];
    var interest = 0;
    while (left > 0) {
      if (at.length > _longest) return null;
      final charged = monthlyInterest(left, loan.loanRate ?? 0);
      final after = math.max(0, left + charged + fees - payment - extra);
      if (after >= left) return null;
      left = after;
      interest += charged;
      at.add(left);
    }
    return (owed: at, interest: interest);
  }

  /// The month the last of [months] payments falls in.
  Month endOf(int months) => next.plus(months - 1);
}

/// What [s] brings to [loan], below zero for what it takes.
int _toLoan(ScheduledRow s, AccountRow loan) =>
    s.transferAccountId == loan.id ? -s.amount : s.amount;

/// The payment scheduled every month on [loan].
ScheduledRow? _planned(BudgetData data, AccountRow loan) => data.scheduled
    .where(
      (s) =>
          !s.deleted &&
          s.date != null &&
          repeatOf(s.every) == Repeat.month &&
          (s.accountId == loan.id || s.transferAccountId == loan.id) &&
          _toLoan(s, loan) > 0,
    )
    .firstOrNull;

/// The payment in the middle of those of the last six months: one paid double,
/// or with a lump sum, does not change what is usual. Null when fewer than half
/// of those months had one.
int? _usual(List<LoanMonth> months, Month now) {
  if (months.isEmpty) return null;
  // The month in progress counts once paid.
  final last = months.last.month == now ? now : now.previous;
  final first = [
    last.plus(-5),
    months.first.month,
  ].reduce((a, b) => a.compareTo(b) > 0 ? a : b);
  final paid = [
    for (final m in months)
      if (m.month.compareTo(first) >= 0) m.paid,
  ]..sort();
  final seen = first.monthsUntil(last) + 1;
  return 2 * paid.length < seen ? null : paid[(paid.length - 1) ~/ 2];
}
