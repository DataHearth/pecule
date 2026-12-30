import 'dart:math' as math;

import '../../budget/budget_math.dart';
import '../../budget/period.dart';
import '../../budget/stats.dart';
import '../../core/month.dart';
import '../../data/database.dart';
import '../../l10n/l10n.dart';
import '../../budget/stored_names.dart';

/// The first month the budget has a transaction in, or [now] without one.
Month firstMonth(BudgetData data, Month now) {
  String? first;
  for (final t in data.transactions) {
    final date = t.date;
    if (t.deleted || date == null) continue;
    if (first == null || date.compareTo(first) < 0) first = date;
  }
  return first == null ? now : Month.parse(first);
}

/// A month of budget: what its categories were given, and what was spent.
typedef Held = ({Month month, int assigned, int spent});

/// A category that spent more than it had, in [months] of the months seen.
typedef Overspent = ({String name, int amount, int months});

/// The figures every card draws from, over the months of [range].
class Figures {
  Figures(this.data, DateTime now, this.range)
    : now = DateTime(now.year, now.month, now.day),
      lines = spendingLines(data);

  final BudgetData data;

  /// Today, whatever the months looked at.
  final DateTime now;
  final MonthRange range;
  final List<Spend> lines;

  /// The last month looked at.
  Month get month => range.to;

  /// The day things are looked at from: today, or the last day of a month
  /// gone by.
  late final today = monthCutoff(month, now);

  /// The last month looked at is still in progress.
  late final current = month == Month.of(now);

  /// Only the month in progress is looked at.
  bool get live => range.single && current;

  bool get single => range.single;

  late final budget = computeBudget(
    data,
    live ? budgetMonthOfDay(data, dayKey(now)) : month,
  );

  late final pace = monthPace(lines, month, today);

  /// What was spent over the months looked at, up to [today].
  late final spentLines = () {
    final from = firstDay(range.from);
    return [
      for (final l in lines)
        if (!l.date.isBefore(from) && !l.date.isAfter(today)) l,
    ];
  }();

  late final spent = spentLines.fold(0, (sum, l) => sum + l.amount);

  late final income = range.months.fold(0, (s, m) => s + incomeIn(data, m));

  /// The months a chart draws: at least six for context, none before the
  /// budget held anything.
  late final history = monthsWithData(
    data,
    monthsUpTo(month, math.max(6, range.count)),
  );

  late final _held = () {
    final assigned = <Month, int>{};
    final over = <String, Overspent>{};
    void see(Month m, CategoryBudget line) {
      if (m.compareTo(range.from) < 0 || line.category.hidden) return;
      if (savesAhead(line.category, m)) return;
      assigned[m] = (assigned[m] ?? 0) + line.assigned;
      if (line.available >= 0) return;
      final id = line.category.id;
      over[id] = (
        name: line.category.name,
        amount: (over[id]?.amount ?? 0) - line.available,
        months: (over[id]?.months ?? 0) + 1,
      );
    }

    final last = single
        ? budget
        : computeBudget(
            data,
            month,
            before: (m, line) {
              if (!line.category.deleted) see(m, line);
            },
          );
    for (final line in last.categories) {
      see(month, line);
    }
    return (
      months: <Held>[
        for (final m in range.months)
          (month: m, assigned: assigned[m] ?? 0, spent: spentIn(m)),
      ],
      over: over.values.toList()..sort((a, b) => b.amount.compareTo(a.amount)),
    );
  }();

  /// Each month looked at, against what it was given.
  List<Held> get held => _held.months;

  /// The categories that spent more than they had, the largest first.
  List<Overspent> get overspent => _held.over;

  late final assigned = held.fold(0, (sum, h) => sum + h.assigned);

  /// The recurring charges still to come this month, by day.
  late final ahead = live ? chargesAhead(data, today) : const <int, int>{};

  /// Spending expected by the end of [day], at [perDay] from now on.
  int expected(int day, int perDay) =>
      expectedBy(pace, perDay, day) +
      ahead.entries
          .where((e) => e.key <= day)
          .fold(0, (sum, e) => sum + e.value);

  /// How many months the usual level is the average of: as many as looked at,
  /// but at least five when the budget goes back that far.
  late final usualMonths = monthsBefore(
    lines,
    range.from,
    math.max(5, range.count),
  ).length;

  late final moved = shiftsOf(lines);

  /// The gaps of [lines] with their usual level, however small with [least] 0.
  List<Shift>? shiftsOf(List<Spend> lines, {int least = unusualFrom}) => shifts(
    lines,
    month,
    today,
    count: range.count,
    history: math.max(5, range.count),
    threshold: least,
  );

  /// The gap under which spending is as usual.
  static const unusualFrom = 1000;

  late final categories = {for (final c in data.categories) c.id: c};
  late final groups = {for (final g in data.groups) g.id: g};

  late final balances = balancesOn(data, today);

  /// Net worth at the end of [m], or today.
  int netOf(Month m) => worthOn(data, monthCutoff(m, now)).net;

  /// Net worth month after month, from the one before the first looked at.
  late final nets = [
    for (final m in monthsWithData(
      data,
      monthsUpTo(month, math.max(6, range.count + 1)),
    ))
      (m, netOf(m)),
  ];

  /// The month the change of net worth counts from: the one before the first
  /// looked at, or the first there is.
  late final worthSince =
      nets.where((n) => n.$1 == range.from.previous).firstOrNull ?? nets.first;

  late final net = nets.last.$2;

  /// Spent in [m], up to today.
  int spentIn(Month m) => spentBetween(lines, firstDay(m), monthCutoff(m, now));

  String categoryName(String? id) => id == null
      ? l10n.commonNoCategory
      : categories[id]?.name ?? l10n.commonNoCategory;

  String groupName(String? id) => switch (groups[id]) {
    final group? => groupLabel(group),
    null => l10n.commonNoCategory,
  };

  String? groupOf(String? categoryId) =>
      categoryId == null ? null : categories[categoryId]?.groupId;

  late final liveGroups = data.groups.where((g) => !g.deleted).toList()
    ..sort((a, b) => a.position.compareTo(b.position));

  /// What [lines] took out of each group, largest first.
  List<Share> byGroup(Iterable<Spend> lines) {
    final out = <String?, int>{};
    for (final l in lines) {
      final id = groupOf(l.categoryId);
      out[id] = (out[id] ?? 0) + l.amount;
    }
    return [
      for (final MapEntry(key: id, value: amount) in out.entries)
        if (amount != 0) (id: id, name: groupName(id), amount: amount),
    ]..sort((a, b) {
      final byAmount = b.amount.compareTo(a.amount);
      return byAmount != 0 ? byAmount : a.name.compareTo(b.name);
    });
  }

  List<AccountRow> get budgetAccounts =>
      data.accounts.where((a) => !a.deleted && a.kind != 'tracking').toList();
}
