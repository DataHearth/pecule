import '../core/month.dart';
import 'stats.dart';

/// The months the statistics are about, [from] and [to] included.
class MonthRange {
  const MonthRange(this.from, this.to);

  final Month from;
  final Month to;

  int get count => from.monthsUntil(to) + 1;

  bool get single => from == to;

  List<Month> get months => monthsUpTo(to, count);

  @override
  bool operator ==(Object other) =>
      other is MonthRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => '$from..$to';
}

enum PeriodKind { month, three, six, twelve, year, all, custom }

/// A choice of months. All but [PeriodKind.custom] follow the calendar: the
/// three last months are others once the month is over.
class StatsPeriod {
  const StatsPeriod(this.kind) : range = null;

  const StatsPeriod.custom(MonthRange this.range) : kind = PeriodKind.custom;

  final PeriodKind kind;

  /// The months of a custom period.
  final MonthRange? range;

  MonthRange _asked(Month now, Month first) => switch (kind) {
    PeriodKind.month => MonthRange(now, now),
    PeriodKind.three => MonthRange(now.plus(-2), now),
    PeriodKind.six => MonthRange(now.plus(-5), now),
    PeriodKind.twelve => MonthRange(now.plus(-11), now),
    PeriodKind.year => MonthRange(Month(now.year, 1), now),
    PeriodKind.all => MonthRange(first, now),
    PeriodKind.custom => range!,
  };

  /// The months this stands for when it is [now], without those before
  /// [first], the first month the budget has data for, nor those to come.
  MonthRange months(Month now, Month first) {
    final asked = _asked(now, first);
    final low = first.compareTo(now) > 0 ? now : first;
    Month within(Month m) => m.compareTo(low) < 0
        ? low
        : m.compareTo(now) > 0
        ? now
        : m;
    return MonthRange(within(asked.from), within(asked.to));
  }

  /// As many months just before when [step] is -1, just after when it is 1;
  /// null when there are none. A year moves by calendar years.
  StatsPeriod? moved(int step, Month now, Month first) {
    if (kind == PeriodKind.all) return null;
    final asked = _asked(now, first);
    final length = kind == PeriodKind.year ? 12 : asked.count;
    final from = asked.from.plus(step * length);
    final to = from.plus(length - 1);
    if (from.compareTo(now) > 0 || to.compareTo(first) < 0) return null;
    if (length == 1 && from == now) return const StatsPeriod(PeriodKind.month);
    return StatsPeriod.custom(MonthRange(from, to));
  }

  @override
  bool operator ==(Object other) =>
      other is StatsPeriod && other.kind == kind && other.range == range;

  @override
  int get hashCode => Object.hash(kind, range);
}
