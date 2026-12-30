import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../budget/stats.dart';
import '../../core/money.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../labels.dart';
import 'charts.dart';
import 'stats_cards.dart';
import 'stats_figures.dart';
import 'stats_month.dart' show moneyTicks;

/// What strays from the usual level, on both sides of it.
StatCard unusualAnswer(StatsPen p, {VoidCallback? onTap}) {
  final f = p.f;
  final c = p.colors;
  final home = onTap != null;
  final moved = f.moved;
  final top = moved?.firstOrNull;
  final shown = home ? moved?.take(4).toList() : moved;
  final gap = top == null ? 0 : top.now - top.usual;
  return StatCard(
    id: 'unusual',
    question: home ? l10n.statsAskUnusual : null,
    headline: true,
    onTap: onTap,
    title: moved == null
        ? l10n.statsNoHistory
        : top == null
        ? l10n.statsNothingChanged
        : (gap > 0 ? l10n.statsUnusualMore : l10n.statsUnusualLess)(
            f.categoryName(top.categoryId),
            formatEuros(gap.abs()),
          ),
    say: moved == null
        ? ''
        : [
            f.current
                ? l10n.statsUnusualBaseSoFar(f.usualMonths)
                : l10n.statsUnusualBase(f.usualMonths),
            if (!home) l10n.statsUnusualLeast(formatEuros(Figures.unusualFrom)),
          ].join(' '),
    legend: home || top == null
        ? const []
        : [
            (LegendKey(c.chartSeries[1]), l10n.statsMoreThanUsual),
            (LegendKey(c.chartSeries[0]), l10n.statsLessThanUsual),
          ],
    chart: top == null ? null : (w) => _Gaps(p, shown!, width: w, exact: !home),
    table: top == null
        ? null
        : StatTable(
            header: [
              l10n.commonCategory,
              l10n.commonSpent,
              l10n.statsUsual,
              l10n.statsGap,
            ],
            widths: const [31, 23, 23, 23],
            rows: [
              for (final s in moved!)
                [
                  Cell(f.categoryName(s.categoryId)),
                  p.cell(s.now),
                  p.cell(s.usual),
                  p.cell(s.now - s.usual),
                ],
            ],
          ),
  );
}

class _Gaps extends StatelessWidget {
  const _Gaps(this.p, this.list, {required this.width, required this.exact});

  final StatsPen p;
  final List<Shift> list;
  final double width;

  /// Cents where there is room for them.
  final bool exact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    int gap(Shift s) => s.now - s.usual;
    final low = list.fold(0, (m, s) => math.min(m, gap(s)));
    final high = list.fold(0, (m, s) => math.max(m, gap(s)));
    final plot = width * (width < 300 ? 0.26 : 0.34);
    String figure(Shift s) => exact
        ? p.money(gap(s), plus: true)
        : '${gap(s) > 0 ? '+' : ''}${formatEuros(gap(s))}';
    const style = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600);
    // One width for all, or the zero of each line would stand elsewhere.
    final figures = widestFigure(context, list.map(figure), style);
    // Room for the smallest bar on a side that has any.
    final scale = plot / math.max(1, high - low);
    final zero = -low * scale;
    return Column(
      children: [
        for (final s in list)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: Text(
                    p.f.categoryName(s.categoryId),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                ExcludeSemantics(
                  child: SizedBox(
                    width: plot,
                    height: 22,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: gap(s) >= 0
                              ? zero
                              : zero - math.max(3, -gap(s) * scale),
                          top: 5,
                          width: math.max(3, gap(s).abs() * scale),
                          height: 12,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: c.chartSeries[gap(s) >= 0 ? 1 : 0],
                              borderRadius: BorderRadius.horizontal(
                                left: Radius.circular(gap(s) >= 0 ? 0 : 4),
                                right: Radius.circular(gap(s) >= 0 ? 4 : 0),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: zero - 0.5,
                          top: 0,
                          bottom: 0,
                          width: 1,
                          child: ColoredBox(color: c.textTertiary),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: figures,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Figure(figure(s), style: style),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

List<StatCard> unusualCards(StatsPen p) => [
  unusualAnswer(p),
  _trend(p),
  _income(p),
];

/// Every category month after month, against what it usually takes.
StatCard _trend(StatsPen p) {
  final f = p.f;
  final months = f.history;
  final byMonth = [
    for (final m in months) spentByCategory(f.lines, [m]),
  ];
  final now = <String?, int>{};
  for (final l in f.spentLines) {
    now[l.categoryId] = (now[l.categoryId] ?? 0) + l.amount;
  }
  final before = monthsBefore(
    f.lines,
    f.range.from,
    math.max(5, f.range.count),
  );
  final past = spentByCategory(f.lines, before);
  int mean(String? id) => f.single
      ? before.isEmpty
            ? 0
            : ((past[id] ?? 0) / before.length).round()
      : ((now[id] ?? 0) / f.range.count).round();
  final ids = now.keys.where((id) => now[id] != 0).toList()
    ..sort((a, b) => now[b]!.compareTo(now[a]!));
  const few = 8;
  final all = p.view.allTrends || ids.length <= few + 1;
  final partial = f.current && f.pace.day < f.pace.days;
  final nowHead = f.single ? shortMonthName(f.month) : l10n.statsTotal;
  final meanHead = f.single ? l10n.statsAverageColumn : l10n.statsPerMonth;

  return StatCard(
    id: 'trend',
    title: l10n.statsTrend,
    right: true,
    say: ids.isEmpty
        ? l10n.statsNoSpending
        : [
            if (!f.single)
              l10n.statsTrendPeriod
            else if (before.isNotEmpty)
              l10n.statsTrendMean(before.length),
            if (partial)
              l10n.statsStopsAt(
                Stats.capMonth(f.month),
                dayOfMonth(f.pace.day),
              ),
          ].join(' '),
    chart: ids.isEmpty
        ? null
        : (w) => _Trend(
            p,
            width: w,
            heads: (meanHead, nowHead),
            rows: [
              for (final id in all ? ids : ids.take(few))
                (
                  name: f.categoryName(id),
                  values: [for (final m in byMonth) m[id] ?? 0],
                  mean: mean(id),
                  now: now[id]!,
                ),
            ],
            more: ids.length <= few + 1
                ? null
                : LinkButton(
                    label: all
                        ? l10n.statsLess
                        : l10n.statsAllTrends(ids.length),
                    icon: all ? PcIcons.chevU : PcIcons.chevR,
                    onTap: () => p.change(
                      (view) => view.copyWith(allTrends: !view.allTrends),
                    ),
                  ),
          ),
    table: ids.isEmpty
        ? null
        : StatTable(
            header: [l10n.commonCategory, meanHead, nowHead],
            widths: const [40, 30, 30],
            rows: [
              for (final id in ids)
                [Cell(f.categoryName(id)), p.cell(mean(id)), p.cell(now[id]!)],
            ],
          ),
  );
}

typedef _TrendRow = ({String name, List<int> values, int mean, int now});

class _Trend extends StatelessWidget {
  const _Trend(
    this.p, {
    required this.width,
    required this.heads,
    required this.rows,
    required this.more,
  });

  final StatsPen p;
  final double width;
  final (String, String) heads;
  final List<_TrendRow> rows;
  final Widget? more;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // A narrow phone keeps the room for the names.
    final spark = width < 300 ? 40.0 : width * 0.2;
    final figure = width < 300 ? 52.0 : math.max(62.0, width * 0.2);
    Widget line(Widget name, Widget trend, Widget mean, Widget now) => Row(
      spacing: 8,
      children: [
        Expanded(child: name),
        SizedBox(width: spark, child: trend),
        for (final cell in [mean, now])
          SizedBox(
            width: figure,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: cell,
            ),
          ),
      ],
    );
    final head = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: c.textSecondary,
    );
    final rule = BoxDecoration(
      border: Border(bottom: BorderSide(color: c.line)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 8),
          decoration: rule,
          child: line(
            Text(l10n.commonCategory, style: head),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(l10n.statsTrendColumn, style: head),
            ),
            Text(heads.$1, style: head),
            Text(heads.$2, style: head),
          ),
        ),
        for (final (i, row) in rows.indexed)
          Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: i == rows.length - 1 ? null : rule,
            child: line(
              Text(
                row.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5, height: 1.25),
              ),
              SizedBox(width: spark, child: Sparkline(row.values)),
              Figure(
                formatEuros(row.mean),
                style: TextStyle(fontSize: 13, color: c.textSecondary),
              ),
              Figure(
                formatEuros(row.now),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ?more,
      ],
    );
  }
}

/// What came in and what went out, month after month.
StatCard _income(StatsPen p) {
  final f = p.f;
  final c = p.colors;
  final months = [
    for (final m in f.history)
      (month: m, income: incomeIn(f.data, m), spent: f.spentIn(m)),
  ];
  final max = months.fold(
    0,
    (top, m) => [top, m.income, m.spent].reduce(math.max),
  );
  return StatCard(
    id: 'income',
    title: l10n.statsIncomeTitle,
    say: max == 0 ? l10n.statsNoIncome : '',
    legend: max == 0
        ? const []
        : [
            (LegendKey(c.chartOther), l10n.statsIncome),
            (LegendKey(c.accent), l10n.statsExpenses),
          ],
    chart: max == 0
        ? null
        : (w) => ColumnChart(
            width: w,
            height: 150,
            spec: ColumnSpec(
              max: max * 1.08,
              ticks: moneyTicks(max),
              current: months.length - 1,
              items: [
                for (final m in months)
                  ColumnItem(
                    label: shortMonthName(m.month),
                    semantics: l10n.statsIncomeAria(
                      monthTitle(m.month),
                      formatEuros(m.income),
                      formatEuros(m.spent),
                      formatEuros(m.income - m.spent),
                    ),
                    a: m.income.toDouble(),
                    colorA: c.chartOther,
                    b: m.spent.toDouble(),
                    colorB: c.accent,
                    tip: ChartTip(monthTitle(m.month), [
                      TipRow(
                        formatCents(m.income),
                        l10n.statsIncomeLower,
                        color: c.chartOther,
                        box: true,
                      ),
                      TipRow(
                        formatCents(m.spent),
                        l10n.statsExpensesLower,
                        color: c.accent,
                        box: true,
                      ),
                    ]),
                  ),
              ],
            ),
          ),
    table: max == 0
        ? null
        : StatTable(
            header: [
              l10n.statsMonth,
              l10n.statsIncome,
              l10n.statsExpenses,
              l10n.statsLeft,
            ],
            widths: const [25, 25, 25, 25],
            rows: [
              for (final m in months)
                [
                  Cell(Stats.monthAxisYear(m.month)),
                  p.cell(m.income),
                  p.cell(m.spent),
                  p.cell(m.income - m.spent),
                ],
            ],
          ),
  );
}
