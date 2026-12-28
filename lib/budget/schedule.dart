import 'dart:math' as math;

import '../core/month.dart';
import '../data/database.dart';
import 'budget_math.dart';
import 'split.dart';

/// How often a scheduled transaction comes back. Stored by [name].
enum Repeat { week, twoWeeks, month, quarter, year }

Repeat? repeatOf(String? name) =>
    Repeat.values.where((r) => r.name == name).firstOrNull;

/// The occurrence that follows [date], or null for what happens once.
/// Monthly and longer repetitions fall on [day], or on the last day of a
/// month too short for it.
DateTime? nextOccurrence(DateTime date, Repeat? every, {int? day}) {
  DateTime months(int count) {
    final first = DateTime(date.year, date.month + count);
    final last = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, math.min(day ?? date.day, last));
  }

  return switch (every) {
    null => null,
    Repeat.week => DateTime(date.year, date.month, date.day + 7),
    Repeat.twoWeeks => DateTime(date.year, date.month, date.day + 14),
    Repeat.month => months(1),
    Repeat.quarter => months(3),
    Repeat.year => months(12),
  };
}

/// The days [s] falls on, from its next occurrence through [last].
List<DateTime> occurrences(ScheduledRow s, DateTime last) {
  final days = <DateTime>[];
  final every = repeatOf(s.every);
  for (
    DateTime? d = s.date == null ? null : parseDay(s.date!);
    d != null && !d.isAfter(last);
    d = nextOccurrence(d, every, day: s.day)
  ) {
    days.add(d);
  }
  return days;
}

/// The [count] occurrences of [s] after its next one.
List<DateTime> laterOccurrences(ScheduledRow s, int count) {
  final every = repeatOf(s.every);
  final days = <DateTime>[];
  var d = s.date == null ? null : parseDay(s.date!);
  while (days.length < count) {
    d = d == null ? null : nextOccurrence(d, every, day: s.day);
    if (d == null) break;
    days.add(d);
  }
  return days;
}

/// The scheduled transactions still to come, soonest first. Those of an
/// account count the transfers it receives.
List<ScheduledRow> upcoming(BudgetData data, {String? accountId}) {
  final live = {
    for (final a in data.accounts)
      if (!a.deleted) a.id,
  };
  return [
    for (final s in data.scheduled)
      if (!s.deleted &&
          s.date != null &&
          live.contains(s.accountId) &&
          (accountId == null ||
              s.accountId == accountId ||
              s.transferAccountId == accountId))
        s,
  ]..sort((a, b) {
    final byDate = a.date!.compareTo(b.date!);
    if (byDate != 0) return byDate;
    final byPayee = a.payee.compareTo(b.payee);
    return byPayee != 0 ? byPayee : a.id.compareTo(b.id);
  });
}

/// One occurrence to come of a scheduled transaction, with what it puts in
/// the category looked at.
typedef ComingShare = ({DateTime date, ScheduledRow row, int amount});

/// What the scheduled transactions will do to a category in a month.
class CategoryForecast {
  const CategoryForecast({
    this.coming = const [],
    this.earlier = 0,
    required this.available,
  });

  /// The occurrences of the month, soonest first.
  final List<ComingShare> coming;

  /// What the occurrences of the months before it change to what the month
  /// carries over.
  final int earlier;

  /// What is left once all of them are entered.
  final int available;

  int get total => coming.fold(0, (sum, o) => sum + o.amount);

  bool get isEmpty => coming.isEmpty && earlier == 0;
}

/// What is to come in the category of [line], a line of [budget].
CategoryForecast categoryForecast(
  BudgetData data,
  BudgetMonth budget,
  CategoryBudget line,
) {
  // What a card owes moves with every purchase made with it, not with what
  // is filed under its category.
  if (line.isCard) return CategoryForecast(available: line.available);
  final id = line.category.id;
  final counted = {
    for (final a in data.accounts)
      if (!a.deleted && a.kind != 'tracking') a.id,
  };
  final end = monthPeriod(budget.month, budget.startDay).last;
  final coming = <ComingShare>[];
  final before = <Month, int>{};
  for (final s in upcoming(data)) {
    final amount = s.partFor(id);
    if (amount == null || !counted.contains(s.accountId)) continue;
    for (final date in occurrences(s, end)) {
      final month = budgetMonthOf(date, budget.startDay);
      if (month == budget.month) {
        coming.add((date: date, row: s, amount: amount));
      } else {
        before[month] = (before[month] ?? 0) + amount;
      }
    }
  }
  coming.sort((a, b) => a.date.compareTo(b.date));

  // A month only hands over what is left: one that ends below zero hands
  // over nothing, so these amounts cannot just be added up.
  var earlier = 0;
  if (before.isNotEmpty) {
    var month = before.keys.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    for (; month != budget.month; month = month.next) {
      final left = lineOf(computeBudget(data, month), id)?.available ?? 0;
      final then = left + earlier + (before[month] ?? 0);
      earlier = math.max(0, then) - math.max(0, left);
    }
  }
  return CategoryForecast(
    coming: coming,
    earlier: earlier,
    available:
        line.available + earlier + coming.fold(0, (sum, o) => sum + o.amount),
  );
}

/// What the scheduled transactions bring in and take out from [today]
/// through [days] days later, each occurrence counted.
typedef Forecast = ({int inflow, int outflow, int count, DateTime until});

Forecast forecast(List<ScheduledRow> scheduled, DateTime today, int days) {
  final from = DateTime(today.year, today.month, today.day);
  final until = DateTime(today.year, today.month, today.day + days);
  var inflow = 0;
  var outflow = 0;
  var count = 0;
  for (final s in scheduled) {
    for (final d in occurrences(s, until)) {
      if (d.isBefore(from)) continue;
      count++;
      if (s.amount > 0) {
        inflow += s.amount;
      } else {
        outflow += s.amount;
      }
    }
  }
  return (inflow: inflow, outflow: outflow, count: count, until: until);
}
