import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../budget/budget_math.dart';
import '../../budget/stats.dart';
import '../../budget/stored_names.dart';
import '../../core/money.dart';
import '../../core/month.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../labels.dart';
import '../widgets.dart';
import 'charts.dart';
import 'stats_cards.dart';
import 'stats_figures.dart';
import 'stats_view.dart';

/// The labels under a chart of [months], as many as fit without touching:
/// the last one always, and the first when it is far enough.
List<(int, String)> monthTicks(List<Month> months, {int most = 6}) {
  final n = months.length;
  final every = math.max(1, (n / most).ceil());
  return [
    for (var i = (n - 1) % every; i < n; i += every)
      (i, shortMonthName(months[i])),
  ];
}

List<(double, String)> moneyTicks(int max) => [
  for (final v in niceTicks(max)) (v.toDouble(), formatEuros(v)),
];

/// Whether the months looked at keep within what they were given. With
/// [onTap], the card of the home, whose chart does not answer the pointer.
StatCard monthAnswer(StatsPen p, {VoidCallback? onTap}) {
  final f = p.f;
  final home = onTap != null;
  final perDay = home ? f.pace.pace : p.view.perDay ?? f.pace.pace;
  final (title, say) = _answer(f, perDay);
  final blank = f.spent == 0 && f.assigned <= 0;
  final c = p.colors;
  return StatCard(
    id: 'month',
    question: home
        ? Stats.question(Question.month, live: f.live, single: f.single)
        : null,
    headline: true,
    title: title,
    say: say,
    onTap: onTap,
    legend: f.single || blank
        ? const []
        : [
            (LegendKey(c.chartOther), l10n.statsAssignedTitle),
            (LegendKey(c.accent), l10n.commonSpent),
          ],
    chart: blank
        ? null
        : f.single
        ? (w) => _curve(p, w, perDay: perDay, home: home)
        : (w) => _columns(p, w, home: home),
    table: blank ? null : _table(p, perDay),
    foot: !home && f.live && f.today.day < f.pace.days && !blank
        ? (_) => _WhatIf(p, perDay: perDay)
        : null,
  );
}

(String, String) _answer(Figures f, int perDay) {
  final assigned = f.assigned;
  if (assigned <= 0) {
    return (
      f.spent == 0
          ? l10n.statsNoSpending
          : l10n.statsSpentTotal(formatEuros(f.spent)),
      l10n.statsNothingAssigned,
    );
  }
  final pace = f.pace;
  final left = pace.days - pace.day;
  if (!f.live || left == 0) {
    final margin = assigned - f.spent;
    final text = f.current && left > 0
        ? l10n.statsHeldTextSoFar
        : l10n.statsHeldText;
    return (
      margin >= 0
          ? l10n.statsHeldYes(formatEuros(margin))
          : l10n.statsHeldNo(formatEuros(-margin)),
      text(formatEuros(f.spent), formatEuros(assigned)),
    );
  }
  final margin = assigned - f.expected(pace.days, perDay);
  final day = dayOfMonth(pace.days);
  final ahead = f.ahead.values.fold(0, (sum, v) => sum + v);
  // Rounded down: a cent over would no longer hold.
  final most = math.max(0, assigned - f.spent - ahead) ~/ left ~/ 100 * 100;
  final now = formatEuros(pace.pace);
  final title = margin >= 0
      ? l10n.statsHoldYes(formatEuros(margin), day)
      : l10n.statsHoldNo(formatEuros(-margin), day);
  if (f.spent > assigned) {
    return (title, l10n.statsHoldOver(formatEuros(f.spent - assigned)));
  }
  return (
    title,
    assigned - f.expected(pace.days, pace.pace) >= 0
        ? l10n.statsHoldRateYes(now, formatEuros(most))
        : l10n.statsHoldRateNo(formatEuros(most), now),
  );
}

/// What is spent as the days go by, up to what was given.
Widget _curve(
  StatsPen p,
  double width, {
  required int perDay,
  required bool home,
}) {
  final f = p.f;
  final pace = f.pace;
  final day = pace.day;
  final days = pace.days;
  final running = pace.running;
  final ahead = f.live && day < days;
  final end = f.expected(days, perDay);
  final last = ahead ? end : pace.spent;
  // The day in progress, unless its label would touch those of the ends.
  final ticks = {
    0: dayOfMonth(1),
    if (day > 4 && days - day > 3) day - 1: dayOfMonth(day),
    days - 1: dayOfMonth(days),
  };
  return LineChart(
    width: width,
    height: 140,
    spec: LineSpec(
      n: days,
      max: math.max(1, math.max(last, f.assigned)) * 1.2,
      semantics: l10n.statsEndAria(
        days,
        formatEuros(last),
        formatEuros(f.assigned),
      ),
      solid: [for (var d = 1; d <= day; d++) (d - 1, running[d].toDouble())],
      dashed: [
        if (ahead)
          for (var d = day; d <= days; d++)
            (d - 1, f.expected(d, perDay).toDouble()),
      ],
      reference: f.assigned <= 0
          ? null
          : (
              value: f.assigned.toDouble(),
              label: l10n.statsAssigned(formatEuros(f.assigned)),
            ),
      marks: [
        if (ahead)
          (i: day - 1, v: pace.spent.toDouble(), text: null, color: null),
        (
          i: days - 1,
          v: last.toDouble(),
          text: '${ahead ? '≈\u00A0' : ''}${formatEuros(last)}',
          color: null,
        ),
      ],
      xs: [for (final e in ticks.entries) (e.key, e.value)],
      tip: home
          ? null
          : (i) => ChartTip(
              i < day
                  ? l10n.statsAtDay(dayOfMonth(i + 1))
                  : l10n.statsEstimateAt(i + 1),
              [
                TipRow(
                  formatCents(
                    i < day ? running[i + 1] : f.expected(i + 1, perDay),
                  ),
                  i < day ? l10n.statsSpentLower : l10n.statsExpectedPlural,
                  color: p.colors.accent,
                  dashed: i >= day,
                ),
              ],
            ),
    ),
  );
}

/// What each month was given, beside what it spent.
Widget _columns(StatsPen p, double width, {required bool home}) {
  final f = p.f;
  final c = p.colors;
  final max = f.held.fold(
    1,
    (m, h) => [m, h.assigned, h.spent].reduce(math.max),
  );
  return ColumnChart(
    width: width,
    height: 150,
    spec: ColumnSpec(
      max: max * 1.08,
      ticks: moneyTicks(max),
      current: f.held.length - 1,
      items: [
        for (final h in f.held)
          ColumnItem(
            label: shortMonthName(h.month),
            semantics: l10n.statsMonthAria(
              monthTitle(h.month),
              formatEuros(h.spent),
              formatEuros(h.assigned),
            ),
            a: h.assigned.toDouble(),
            colorA: c.chartOther,
            b: h.spent.toDouble(),
            colorB: c.accent,
            tip: home
                ? null
                : ChartTip(monthTitle(h.month), [
                    TipRow(
                      formatCents(h.assigned),
                      l10n.statsAssignedTitle,
                      color: c.chartOther,
                      box: true,
                    ),
                    TipRow(
                      formatCents(h.spent),
                      l10n.commonSpent,
                      color: c.accent,
                      box: true,
                    ),
                  ]),
          ),
      ],
    ),
  );
}

StatTable _table(StatsPen p, int perDay) {
  final f = p.f;
  if (!f.single) {
    return StatTable(
      header: [
        l10n.statsMonth,
        l10n.statsAssignedTitle,
        l10n.commonSpent,
        l10n.statsLeftOver,
      ],
      widths: const [25, 25, 25, 25],
      rows: [
        for (final h in f.held)
          [
            Cell(Stats.monthAxisYear(h.month)),
            p.cell(h.assigned),
            p.cell(h.spent),
            p.cell(h.assigned - h.spent),
          ],
      ],
      footer: [
        Cell(l10n.statsTotal),
        p.cell(f.assigned),
        p.cell(f.spent),
        p.cell(f.assigned - f.spent),
      ],
    );
  }
  final pace = f.pace;
  final marks = {
    1,
    5,
    10,
    15,
    20,
    25,
    pace.day,
    pace.days,
  }.where((d) => d <= pace.days).toList()..sort();
  return StatTable(
    header: [l10n.statsDay, l10n.commonSpent, if (f.live) l10n.statsEstimate],
    widths: f.live ? const [38, 31, 31] : const [56, 44],
    rows: [
      for (final d in marks)
        [
          Cell(l10n.statsAtDay(dayOfMonth(d))),
          d <= pace.day ? p.cell(pace.running[d]) : const Cell('—'),
          if (f.live)
            d > pace.day ? p.cell(f.expected(d, perDay)) : const Cell('—'),
        ],
    ],
  );
}

/// Tries another daily spending on the rest of the month.
class _WhatIf extends StatelessWidget {
  const _WhatIf(this.p, {required this.perDay});

  final StatsPen p;
  final int perDay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final top = math.max(80, (p.f.pace.pace * 2 / 100 / 10).ceil() * 10);
    final value = (perDay / 100).round().clamp(0, top);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(height: 1, color: c.line),
        const SizedBox(height: 12),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Text(
                l10n.statsWhatIfDaily,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            Figure(
              formatEuros(value * 100),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 6,
            activeTrackColor: c.accent,
            inactiveTrackColor: c.accentSoft,
            activeTickMarkColor: Colors.transparent,
            inactiveTickMarkColor: Colors.transparent,
            thumbColor: c.accent,
            overlayColor: c.accent.withValues(alpha: 0.12),
            showValueIndicator: ShowValueIndicator.never,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
          child: Slider(
            value: value.toDouble(),
            max: top.toDouble(),
            divisions: top,
            semanticFormatterCallback: (v) => formatEuros(v.round() * 100),
            onChanged: (v) =>
                p.change((view) => view.copyWith(perDay: v.round() * 100)),
          ),
        ),
      ],
    );
  }
}

List<StatCard> monthCards(StatsPen p) => [
  monthAnswer(p),
  if (!p.f.single) _byMonth(p),
  p.f.live ? _watch(p) : _over(p),
  if (p.f.single) _calendar(p),
  if (p.f.live) _cash(p),
];

StatCard _byMonth(StatsPen p) => StatCard(
  id: 'by-month',
  title: l10n.statsByMonth,
  foot: (_) => Column(
    children: [
      for (final h in p.f.held.reversed)
        FigureRow(
          name: Stats.inProgressIf(
            monthTitle(h.month),
            h.month == p.f.month && p.f.current,
          ),
          figure: p.money(h.assigned - h.spent, plus: true),
          sub: l10n.statsHeldText(
            formatEuros(h.spent),
            formatEuros(h.assigned),
          ),
        ),
    ],
  ),
);

/// The categories over, or empty before the month ends.
StatCard _watch(StatsPen p) {
  final f = p.f;
  final list = risks(f.budget, f.lines, f.today);
  return StatCard(
    id: 'watch',
    title: l10n.statsWatchTitle,
    say: list.isEmpty ? l10n.statsWatchNone : '',
    right: true,
    table: list.isEmpty
        ? null
        : StatTable(
            header: [l10n.commonCategory, l10n.statsLeft, l10n.statsWatch],
            widths: const [40, 30, 30],
            rows: [
              for (final r in list)
                [
                  Cell(r.line.category.name),
                  p.cell(r.line.available),
                  Cell(
                    r.day == 0
                        ? l10n.statsAlreadyOver
                        : l10n.statsRunsOut(dayOfMonth(r.day)),
                  ),
                ],
            ],
          ),
    chart: list.isEmpty
        ? null
        : (_) => Column(
            children: [
              for (final r in list)
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              r.line.category.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14),
                            ),
                            StatText(
                              r.line.available < 0
                                  ? l10n.statsTooMuch(
                                      formatCents(-r.line.available),
                                    )
                                  : l10n.statsLeftShort(
                                      formatCents(r.line.available),
                                    ),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    r.day == 0
                        ? StatusBadge(
                            l10n.statsAlreadyOver,
                            CategoryStatus.over,
                          )
                        : StatusBadge(
                            l10n.statsRunsOut(dayOfMonth(r.day)),
                            CategoryStatus.under,
                          ),
                  ],
                ),
            ],
          ),
  );
}

/// The categories that spent more than they had.
StatCard _over(StatsPen p) {
  final f = p.f;
  final list = f.overspent;
  return StatCard(
    id: 'over',
    title: l10n.statsOverTitle,
    say: list.isEmpty ? l10n.statsOverNone : '',
    right: true,
    table: list.isEmpty
        ? null
        : StatTable(
            header: [
              l10n.commonCategory,
              if (!f.single) l10n.statsMonth,
              l10n.statsGap,
            ],
            widths: f.single ? const [60, 40] : const [44, 22, 34],
            rows: [
              for (final o in list)
                [
                  Cell(o.name),
                  if (!f.single) Cell('${o.months}', figure: true),
                  p.cell(o.amount),
                ],
            ],
          ),
    chart: list.isEmpty
        ? null
        : (_) => Column(
            children: [
              for (final o in list)
                FigureRow(
                  name: o.name,
                  figure: p.money(o.amount, plus: true),
                  sub: f.single
                      ? null
                      : l10n.statsMonthsOver(o.months, f.range.count),
                ),
            ],
          ),
  );
}

/// The month as a calendar, each day shaded by what was spent.
StatCard _calendar(StatsPen p) {
  final f = p.f;
  final c = p.colors;
  final month = f.month;
  final byDay = f.pace.byDay;
  final counts = paymentsByDay(f.lines, month);
  final day = f.pace.day;
  final past = byDay.sublist(1, day + 1);
  final top = past.fold(0, math.max);
  final busiest = past.indexOf(top) + 1;
  final empty = past.where((v) => v <= 0).length;
  final picked = p.view.day ?? (f.live || top == 0 ? day : busiest);
  DateTime date(int d) => DateTime(month.year, month.month, d);
  Color tone(int v) => v > 0
      ? softColor(c, c.accent, (12 + 88 * math.sqrt(v / top)).round())
      : c.surfaceMuted;

  return StatCard(
    id: 'calendar',
    title: l10n.statsHeat,
    right: true,
    say: top <= 0
        ? l10n.statsNoSpending
        : l10n.statsHeatSay(dayOfMonth(busiest), formatCents(top), empty),
    chart: (w) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        _HeatGrid(
          width: w,
          offset: weekColumn(date(1)),
          days: f.pace.days,
          today: f.live ? day : 0,
          picked: picked,
          onPick: (d) => p.change((view) => view.copyWith(day: d)),
          label: (d) => Stats.heatAria(
            date(d),
            d > day ? null : formatCents(math.max(0, byDay[d])),
          ),
          color: (d) => d > day ? null : tone(math.max(0, byDay[d])),
        ),
        StatText(
          Stats.heatRead(
            date(picked),
            picked > day ? null : formatCents(math.max(0, byDay[picked])),
            counts[picked],
          ),
          style: TextStyle(fontSize: 13, color: c.text),
        ),
      ],
    ),
    table: StatTable(
      header: [l10n.statsDay, l10n.commonSpent, l10n.commonTransactions],
      widths: const [38, 31, 31],
      rows: [
        for (var d = 1; d <= day; d++)
          [
            Cell(Stats.heatRow(date(d))),
            p.cell(math.max(0, byDay[d])),
            Cell('${counts[d]}', figure: true),
          ],
      ],
    ),
  );
}

class _HeatGrid extends StatelessWidget {
  const _HeatGrid({
    required this.width,
    required this.offset,
    required this.days,
    required this.today,
    required this.picked,
    required this.onPick,
    required this.label,
    required this.color,
  });

  final double width;

  /// Empty cells before the 1st.
  final int offset;
  final int days;

  /// 0 in a month gone by.
  final int today;
  final int picked;
  final ValueChanged<int> onPick;
  final String Function(int day) label;

  /// Null for a day still to come.
  final Color? Function(int day) color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const gap = 4.0;
    final cell = (width - gap * 6) / 7;
    Widget day(int d) {
      final fill = color(d);
      final on = fill == null ? c.textTertiary : readableOn(fill, c);
      return Semantics(
        button: true,
        selected: d == picked,
        label: label(d),
        excludeSemantics: true,
        child: MouseRegion(
          onEnter: (_) => onPick(d),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onPick(d),
            child: Container(
              constraints: BoxConstraints(
                minHeight: context.metrics.touch ? 44 : 36,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(6),
                border: d == picked
                    ? Border.all(color: c.text, width: 2)
                    : fill == null
                    ? Border.all(color: c.chartGrid)
                    : null,
              ),
              child: Text(
                '$d',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: d == today ? FontWeight.w700 : FontWeight.w400,
                  color: on,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final head in inWeekOrder(Stats.weekHeads))
          SizedBox(
            width: cell,
            child: ExcludeSemantics(
              child: Text(
                head,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              ),
            ),
          ),
        for (var i = 0; i < offset; i++) SizedBox(width: cell),
        for (var d = 1; d <= days; d++) SizedBox(width: cell, child: day(d)),
      ],
    );
  }
}

DateTime _addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

/// The balance of the main account over the three months to come.
StatCard _cash(StatsPen p) {
  final f = p.f;
  final c = p.colors;
  final id = mainAccount(f.data, f.today);
  final account = f.data.accounts.where((a) => a.id == id).firstOrNull;
  if (account == null) {
    return StatCard(
      id: 'cash',
      title: l10n.statsCash,
      tag: l10n.statsEstimate,
      say: l10n.statsNoCash,
    );
  }
  const days = 90;
  final pace = p.view.perDay ?? f.pace.pace;
  final alert = p.view.alert;
  final forecast = cashForecast(
    f.data,
    account.id,
    f.today,
    pace: pace,
    days: days,
  );
  final balance = forecast.balance;
  final events = forecast.events;
  final low = balance.reduce(math.min);
  final lowAt = balance.indexOf(low);
  final under = low < alert;
  final top = math.max(balance.reduce(math.max), alert);
  final bottom = math.min(0, low);
  DateTime dateAt(int i) => _addDays(f.today, i);
  final keyDays = {
    0,
    lowAt,
    for (final (i, e) in events.indexed)
      if (i > 0 && e.isNotEmpty) i,
    days,
  }.toList()..sort();
  final payees = {
    for (final day in events)
      for (final e in day)
        e.payee.isEmpty ? l10n.commonNoPayee : payeeLabel(e.payee),
  }.toList();

  return StatCard(
    id: 'cash',
    title: l10n.statsCash,
    tag: l10n.statsEstimate,
    say: l10n.statsCashSay(
      account.name,
      formatCents(low),
      longDayMonth(dateAt(lowAt)),
    ),
    status: under
        ? (text: l10n.statsUnderAlert, color: c.warn, icon: PcIcons.warn)
        : (text: l10n.statsAboveAlert, color: c.ok, icon: PcIcons.check),
    chart: (w) => LineChart(
      width: w,
      height: 170,
      spec: LineSpec(
        n: days + 1,
        min: bottom.toDouble(),
        max: top <= 0 ? 1 : top * 1.1,
        ticks: moneyTicks(math.max(0, top)),
        semantics: l10n.statsCashAria(
          account.name,
          formatCents(low),
          longDayMonth(dateAt(lowAt)),
        ),
        dashed: [for (final (i, v) in balance.indexed) (i, v.toDouble())],
        reference: (
          value: alert.toDouble(),
          label: l10n.statsAlertAt(formatEuros(alert)),
        ),
        marks: [
          (i: 0, v: balance.first.toDouble(), text: null, color: null),
          (
            i: lowAt,
            v: low.toDouble(),
            text: null,
            color: under ? c.warn : c.accent,
          ),
        ],
        xs: [
          (0, l10n.commonToday),
          (45, dayMonth(dateAt(45))),
          (days, dayMonth(dateAt(days))),
        ],
        tip: (i) => ChartTip(
          '${i == 0 ? l10n.commonToday : l10n.statsOn(longDayMonth(dateAt(i)))}'
          '${i == lowAt ? l10n.statsLowPointLower : ''}',
          [
            TipRow(
              formatCents(balance[i]),
              i == 0 ? l10n.statsBalanceLower : l10n.statsExpectedBalance,
              color: c.accent,
              dashed: i > 0,
            ),
            for (final e in events[i])
              TipRow(
                formatCents(e.amount, plus: true),
                payeeLabel(e.payee),
                color: c.chartOther,
              ),
          ],
        ),
      ),
    ),
    foot: (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        StepRow(
          label: l10n.statsAlert,
          value: formatEuros(alert),
          what: l10n.statsAlertLower,
          minus: () => p.change(
            (view) => view.copyWith(alert: math.max(0, view.alert - 10000)),
          ),
          plus: () =>
              p.change((view) => view.copyWith(alert: view.alert + 10000)),
        ),
        Text(
          Stats.cashNote(payees, account.name),
          style: TextStyle(fontSize: 12.5, height: 1.4, color: c.textTertiary),
        ),
      ],
    ),
    table: StatTable(
      header: [
        l10n.commonDate,
        l10n.statsMovement,
        l10n.statsExpectedBalanceTitle,
      ],
      widths: const [38, 31, 31],
      rows: [
        for (final i in keyDays)
          [
            Cell(
              '${i == 0 ? l10n.commonToday : Stats.longDay(dateAt(i))}'
              '${i == lowAt ? l10n.statsLowPointLower : ''}',
            ),
            if (events[i].isEmpty)
              const Cell('—')
            else
              () {
                final sum = events[i].fold(0, (s, e) => s + e.amount);
                return Cell(
                  p.money(sum, plus: true),
                  csv: csvCents(sum),
                  figure: true,
                );
              }(),
            p.cell(balance[i]),
          ],
      ],
    ),
  );
}
