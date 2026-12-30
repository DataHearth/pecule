import 'dart:math' as math;

import '../core/month.dart';
import 'budget_math.dart';
import 'schedule.dart';
import 'stats.dart';

/// How many months the chart of a category shows, the one seen included.
const trendMonths = 6;

/// A category over one month.
typedef CategoryMonth = ({Month month, CategoryBudget line});

int _spent(CategoryBudget line) => -line.activity;

/// What the months of a category tell best.
enum CategoryKind {
  /// What was spent from it.
  spending,

  /// What piled up in it.
  saving,

  /// What it keeps for the bill of a card.
  card,
}

/// Where a category stands in its month, and among the ones before it.
class CategoryTrend {
  const CategoryTrend({
    required this.line,
    required this.kind,
    required this.months,
    required this.closed,
    required this.pace,
    required this.payees,
  });

  final CategoryBudget line;
  final CategoryKind kind;

  /// Up to [trendMonths], oldest first, the one seen last; none from before
  /// the category was first used.
  final List<CategoryMonth> months;

  /// The months of [months] before the one seen that are over.
  final List<CategoryMonth> closed;

  /// Null out of the month in progress, and for a category that is not spent
  /// from day to day.
  final CategoryPace? pace;

  /// Who was paid in the month seen, the largest total first.
  final List<PayeeTotal> payees;

  List<int> get _amounts => [for (final m in closed) _spent(m.line)];

  int get low => _amounts.reduce(math.min);

  int get high => _amounts.reduce(math.max);

  int get average =>
      (_amounts.fold(0, (sum, v) => sum + v) / closed.length).round();

  /// How many of [closed] ended overspent.
  int get overs => closed.where((m) => m.line.available < 0).length;

  /// Whether about the same is spent every month.
  bool get steady => average > 0 && high - low <= average * 0.25;

  /// How much what is available grew over [months].
  int get gained => months.last.line.available - months.first.line.available;

  static CategoryTrend of(
    BudgetData data,
    BudgetMonth budget,
    CategoryBudget line,
    CategoryForecast forecast,
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final id = line.category.id;
    var oldest = budget.month;
    for (var i = 1; i < trendMonths; i++) {
      oldest = oldest.previous;
    }
    final months = <CategoryMonth>[];
    computeBudget(
      data,
      budget.month,
      before: (month, l) {
        if (l.category.id != id || month.compareTo(oldest) < 0) return;
        final unused = l.carry == 0 && l.assigned == 0 && l.activity == 0;
        if (months.isEmpty && unused) return;
        months.add((month: month, line: l));
      },
    );
    final running = budgetMonthOf(today, budget.startDay);
    final closed = [
      for (final m in months)
        if (m.month.compareTo(running) < 0) m,
    ];
    months.add((month: budget.month, line: line));

    final lines = spendingLines(data).where((l) => l.categoryId == id).toList();
    final period = monthPeriod(budget.month, budget.startDay);
    final saves =
        savesAhead(line.category, budget.month) ||
        (line.available > 0 && months.every((m) => _spent(m.line) <= 0));
    final kind = line.isCard
        ? CategoryKind.card
        : saves
        ? CategoryKind.saving
        : CategoryKind.spending;
    return CategoryTrend(
      line: line,
      kind: kind,
      months: months,
      closed: closed,
      pace: kind == CategoryKind.spending && budget.month == running
          ? CategoryPace._of(line, forecast, lines, budget.startDay, today)
          : null,
      payees: topPayees(lines, period.first, period.last, count: lines.length),
    );
  }
}

/// Whether what is left of a category lasts until its month ends.
class CategoryPace {
  const CategoryPace({
    required this.line,
    required this.left,
    required this.planned,
    required this.day,
    required this.last,
    required this.days,
    required this.perDay,
  });

  final CategoryBudget line;

  /// What is available once what is scheduled is taken out.
  final int left;

  /// Whether something still is.
  final bool planned;

  /// Which day of the month it is, from 1, of [days].
  final int day;
  final int days;

  /// The last day of the month.
  final DateTime last;

  /// Spent per day so far, the recurring charges left out.
  final int perDay;

  int get daysLeft => days - day;

  /// What can be spent each day from tomorrow, or today on the last day.
  int get allowed => (left / math.max(1, daysLeft)).round();

  /// Shares of a hundred.
  int get elapsed => (100 * day / days).round();

  int get used {
    final had = line.carry + line.assigned;
    return had <= 0 ? 100 : (100 * math.max(0, -line.activity) / had).round();
  }

  /// The day nothing is left at the pace so far; null when it lasts, and in
  /// the first week, which says little of the rest.
  DateTime? get runsOut {
    if (day < 7 || perDay <= 0 || left <= 0) return null;
    final after = left ~/ perDay + 1;
    if (after > daysLeft) return null;
    return DateTime(last.year, last.month, last.day - daysLeft + after);
  }

  static CategoryPace? _of(
    CategoryBudget line,
    CategoryForecast forecast,
    List<Spend> lines,
    int startDay,
    DateTime today,
  ) {
    final month = budgetMonthOf(today, startDay);
    final period = monthPeriod(month, startDay);
    final previous = monthPeriod(month.previous, startDay);
    final own = lines.where((l) => !l.fixed && l.amount > 0).toList();
    int count(DateTime from, DateTime through) => own
        .where((l) => !l.date.isBefore(from) && !l.date.isAfter(through))
        .length;
    // A bill or two a month are not spread over its days.
    final often = math.max(
      count(period.first, today),
      count(previous.first, previous.last),
    );
    if (often < 3) return null;
    final day = daysBetween(period.first, today) + 1;
    final spent = spentBetween(
      lines.where((l) => !l.fixed),
      period.first,
      today,
    );
    return CategoryPace(
      line: line,
      left: forecast.available,
      planned: forecast.coming.isNotEmpty,
      day: day,
      last: period.last,
      days: daysBetween(period.first, period.last) + 1,
      perDay: math.max(0, (spent / day).round()),
    );
  }
}
