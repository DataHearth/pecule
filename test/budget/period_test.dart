import 'package:flutter_test/flutter_test.dart';
import 'package:pecule/budget/period.dart';
import 'package:pecule/core/month.dart';

const _now = Month(2026, 12);
const _first = Month(2025, 10);

MonthRange _range(int fromYear, int from, int toYear, int to) =>
    MonthRange(Month(fromYear, from), Month(toYear, to));

void main() {
  test('the months each period stands for', () {
    MonthRange of(PeriodKind kind) => StatsPeriod(kind).months(_now, _first);
    expect(of(PeriodKind.month), _range(2026, 12, 2026, 12));
    expect(of(PeriodKind.three), _range(2026, 10, 2026, 12));
    expect(of(PeriodKind.six), _range(2026, 7, 2026, 12));
    expect(of(PeriodKind.twelve), _range(2026, 1, 2026, 12));
    expect(of(PeriodKind.year), _range(2026, 1, 2026, 12));
    expect(of(PeriodKind.all), _range(2025, 10, 2026, 12));
    expect(of(PeriodKind.twelve).count, 12);
    expect(of(PeriodKind.three).months, const [
      Month(2026, 10),
      Month(2026, 11),
      Month(2026, 12),
    ]);
  });

  test('no month from before the budget or still to come', () {
    const early = Month(2026, 11);
    expect(
      const StatsPeriod(PeriodKind.twelve).months(_now, early),
      _range(2026, 11, 2026, 12),
    );
    expect(
      StatsPeriod.custom(_range(2024, 1, 2027, 3)).months(_now, _first),
      _range(2025, 10, 2026, 12),
    );
    // Nothing but transactions of a later month.
    expect(
      const StatsPeriod(PeriodKind.all).months(_now, const Month(2027, 2)),
      _range(2026, 12, 2026, 12),
    );
  });

  test('a period moves by its own length', () {
    const month = StatsPeriod(PeriodKind.month);
    final november = month.moved(-1, _now, _first)!;
    expect(november, StatsPeriod.custom(_range(2026, 11, 2026, 11)));
    expect(november.moved(1, _now, _first), month);
    expect(month.moved(1, _now, _first), isNull);

    const three = StatsPeriod(PeriodKind.three);
    final before = three.moved(-1, _now, _first)!;
    expect(before.months(_now, _first), _range(2026, 7, 2026, 9));
    expect(
      before.moved(1, _now, _first)!.months(_now, _first),
      three.months(_now, _first),
    );

    // The year before starts with the budget, but still moves as a year.
    final year = const StatsPeriod(PeriodKind.year).moved(-1, _now, _first)!;
    expect(year.months(_now, _first), _range(2025, 10, 2025, 12));
    expect(year.moved(-1, _now, _first), isNull);
    expect(
      year.moved(1, _now, _first)!.months(_now, _first),
      _range(2026, 1, 2026, 12),
    );
    expect(const StatsPeriod(PeriodKind.all).moved(-1, _now, _first), isNull);
  });
}
