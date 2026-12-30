import 'dart:math' as math;

import '../core/month.dart';
import '../core/search.dart';
import '../data/database.dart';
import 'budget_math.dart';
import 'loans.dart';
import 'split.dart';

/// One of the times a payee was paid, or paid: [amount] is never negative.
typedef Visit = ({String id, DateTime date, int amount});

/// How an amount compares with the usual one.
enum Habit { muchLess, less, same, more, muchMore }

/// How a transaction sits among those before it with the same payee.
class PayeeHabit {
  const PayeeHabit({
    required this.visits,
    required this.first,
    required this.yearCount,
    required this.yearTotal,
  });

  /// The latest ones, oldest first; the transaction itself comes last.
  final List<Visit> visits;

  /// Nothing came before it.
  final bool first;

  /// The transactions of the twelve months that end with this one.
  final int yearCount;
  final int yearTotal;

  /// The average of those before it; null with a single one, which makes no
  /// habit.
  int? get usual {
    final before = visits.take(visits.length - 1);
    if (before.length < 2) return null;
    return (before.fold(0, (sum, v) => sum + v.amount) / before.length).round();
  }

  Habit? get habit {
    final usual = this.usual;
    if (usual == null || usual == 0) return null;
    return switch (visits.last.amount / usual) {
      < 0.7 => Habit.muchLess,
      < 0.95 => Habit.less,
      <= 1.05 => Habit.same,
      <= 1.3 => Habit.more,
      _ => Habit.muchMore,
    };
  }
}

/// What the app writes itself: nobody is paid.
const _nobody = {
  '',
  openingPayee,
  adjustmentPayee,
  interestPayee,
  insurancePayee,
  loanOtherPayee,
};

/// How [t] compares with the [count] before it at most, or null when it has
/// no payee, or counts nowhere yet.
PayeeHabit? payeeHabit(BudgetData data, TransactionRow t, {int count = 5}) {
  final date = t.date;
  if (date == null || t.amount == 0 || _nobody.contains(t.payee)) return null;
  final same = [
    for (final o in data.transactions)
      if (!o.deleted &&
          o.date != null &&
          o.amount.sign == t.amount.sign &&
          sameText(o.payee, t.payee))
        o,
  ]..sort(newestFirst);
  final at = same.indexWhere((o) => o.id == t.id);
  if (at < 0) return null;
  // Money moved between accounts has no payee to know better.
  if (t.transferId != null && at == same.length - 1) return null;
  final upTo = same.sublist(at);
  final day = parseDay(date);
  final since = dayKey(DateTime(day.year - 1, day.month, day.day));
  final year = upTo.where((o) => o.date!.compareTo(since) > 0);
  return PayeeHabit(
    visits: [
      for (final o in upTo.take(count + 1).toList().reversed)
        (id: o.id, date: parseDay(o.date!), amount: o.amount.abs()),
    ],
    first: upTo.length == 1,
    yearCount: year.length,
    yearTotal: year.fold(0, (sum, o) => sum + o.amount.abs()),
  );
}

/// What a transaction weighs in what its category spent that month.
class CategoryWeight {
  const CategoryWeight({
    required this.line,
    required this.month,
    required this.amount,
  });

  final CategoryBudget line;
  final Month month;

  /// What this transaction spent of it, never negative.
  final int amount;

  /// What the category spent over the month: at least [amount], whatever was
  /// refunded.
  int get spent => math.max(amount, -line.activity);
  int get others => spent - amount;
  int get left => math.max(0, line.available);

  /// Share of [spent], in percent.
  int get percent => (100 * amount / spent).round();
}

/// What [t] weighs in each category it spent from, in the order of its
/// shares.
List<CategoryWeight> categoryWeights(BudgetData data, TransactionRow t) {
  final shares = [
    for (final s in t.shares)
      if (s.amount < 0) s,
  ];
  final date = t.date;
  if (date == null || t.transferId != null || shares.isEmpty) return const [];
  final month = budgetMonthOfDay(data, date);
  final lines = {
    for (final line in computeBudget(data, month).categories)
      line.category.id: line,
  };
  return [
    for (final s in shares)
      if (lines[s.categoryId] case final line?)
        CategoryWeight(line: line, month: month, amount: -s.amount),
  ];
}
