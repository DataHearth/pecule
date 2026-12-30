import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../budget/budget_math.dart';
import '../../budget/category_trend.dart';
import '../../budget/stats.dart' show PayeeTotal;
import '../../budget/stored_names.dart';
import '../../core/money.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../labels.dart';
import '../stats/charts.dart';
import '../stats/stats_cards.dart';

/// One of the cards that read a category, as wide as its room.
class CategoryCard extends StatelessWidget {
  const CategoryCard(this.card, {super.key});

  final StatCard card;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        StatCardView(card: card, width: box.maxWidth, table: false),
  );
}

/// An amount per day: the cents count when it is small.
String _daily(int cents) =>
    cents.abs() < 1000 ? formatCents(cents) : formatEuros(cents);

/// Whether what is left lasts the month, over how far the month and the
/// budget are.
StatCard paceCard(PeculeColors c, CategoryPace p) {
  final until = longDayMonth(p.last);
  final available = p.line.available;
  final out = p.runsOut;
  final over = available < 0;
  final (title, says, watch) = over
      ? (l10n.categoryOver(p.daysLeft), <String>[], false)
      : available == 0
      ? (l10n.categoryEmpty(until), <String>[], false)
      : p.left <= 0
      ? (l10n.categoryPlannedAll, <String>[], p.left < 0)
      : out != null
      ? (
          l10n.categoryRunsOut(longDayMonth(out)),
          [l10n.categoryTooFast(_daily(p.perDay), _daily(p.allowed), until)],
          true,
        )
      : (
          p.daysLeft == 0
              ? l10n.categoryLastDay(_daily(p.left))
              : l10n.categoryPerDay(_daily(p.allowed), until),
          [
            if (p.perDay > 0) l10n.categoryPace(_daily(p.perDay)),
            if (p.planned) l10n.categoryPlannedCounted,
          ],
          false,
        );
  return StatCard(
    id: 'pace',
    title: title,
    say: says.join(' '),
    status: watch
        ? (text: l10n.categoryToWatch, color: c.warn, icon: PcIcons.warn)
        : null,
    chart: (_) => Column(
      spacing: 12,
      children: [
        _Meter(
          label: l10n.categoryMonthGone,
          percent: p.elapsed,
          color: c.chartOther,
        ),
        _Meter(
          label: l10n.categoryBudgetSpent,
          percent: p.used,
          color: over ? c.bad : c.accent,
        ),
      ],
    ),
  );
}

class _Meter extends StatelessWidget {
  const _Meter({
    required this.label,
    required this.percent,
    required this.color,
  });

  final String label;
  final int percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 5,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 13, color: c.textSecondary),
                ),
              ),
              Figure(
                percent0(percent.toDouble()),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 8,
              color: c.surfaceMuted,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (percent / 100).clamp(0, 1).toDouble(),
                child: ColoredBox(color: color, child: const SizedBox.expand()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The months of the category, or null before the second one.
StatCard? monthsCard(PeculeColors c, CategoryTrend t) {
  if (t.months.length < 2) return null;
  final spending = t.kind == CategoryKind.spending;
  final soft = softColor(c, c.accent, 45);
  int value(CategoryBudget l) => spending ? -l.activity : l.available;
  bool over(CategoryBudget l) => l.available < 0;
  final last = t.months.length - 1;
  final seen = t.months.last.month;

  // Spending is held against what the month was given, savings against what
  // they are for.
  final goal = t.line.category.goalAmount;
  final reference = switch (t.kind) {
    CategoryKind.spending => t.line.assigned > 0 ? t.line.assigned : null,
    CategoryKind.saving =>
      t.line.category.goalKind == 'target' ||
              t.line.category.goalKind == 'balance'
          ? goal
          : null,
    CategoryKind.card => null,
  };
  final (title, say) = switch (t.kind) {
    CategoryKind.spending => _spendingSay(t),
    CategoryKind.saving => _savingSay(t),
    CategoryKind.card => (l10n.categoryCardAside, ''),
  };
  final top = [
    1,
    for (final m in t.months) value(m.line),
    ?reference,
  ].reduce(math.max);
  return StatCard(
    id: 'months',
    title: title,
    say: say,
    legend: [
      if (reference != null)
        (
          LegendKey(c.textSecondary, line: true, dashed: true),
          spending
              ? l10n.categoryAssignedIn(monthName(seen), formatEuros(reference))
              : l10n.commonLabelValue(l10n.commonGoal, formatEuros(reference)),
        ),
      if (spending && t.months.any((m) => over(m.line)))
        (LegendKey(c.bad), l10n.categoryOverspent),
    ],
    chart: (width) => ColumnChart(
      width: width,
      height: 116,
      spec: ColumnSpec(
        max: top * 1.05,
        current: last,
        reference: reference?.toDouble(),
        items: [
          for (final (i, m) in t.months.indexed)
            ColumnItem(
              label: shortMonthName(m.month),
              a: value(m.line).toDouble(),
              colorA: over(m.line)
                  ? c.bad
                  : i == last
                  ? c.accent
                  : soft,
              semantics: l10n.commonLabelValue(
                monthTitle(m.month),
                [
                  l10n.commonLabelValue(
                    spending ? l10n.commonSpent : l10n.commonAvailable,
                    formatCents(value(m.line)),
                  ),
                  l10n.commonLabelValue(
                    l10n.budgetAssigned,
                    formatCents(m.line.assigned),
                  ),
                ].join(', '),
              ),
              tip: ChartTip(monthTitle(m.month), [
                TipRow(
                  formatCents(value(m.line)),
                  spending ? l10n.commonSpent : l10n.commonAvailable,
                ),
                TipRow(formatCents(m.line.assigned), l10n.budgetAssigned),
              ]),
            ),
        ],
      ),
    ),
  );
}

(String, String) _spendingSay(CategoryTrend t) {
  final n = t.closed.length;
  if (n == 0 || t.high <= 0) return (l10n.categoryNothingBefore, '');
  if (n == 1) {
    return (
      l10n.categoryOneMonth(
        formatEuros(t.average),
        monthName(t.closed.single.month),
      ),
      t.overs > 0 ? l10n.categoryMoreThanHeld : '',
    );
  }
  final range = l10n.categoryRange(formatEuros(t.low), formatEuros(t.high), n);
  if (t.overs > 0) return (l10n.categoryOvers(t.overs, n), range);
  if (t.steady) return (l10n.categorySteady(formatEuros(t.average)), range);
  return (
    l10n.categoryVaries(formatEuros(t.low), formatEuros(t.high)),
    l10n.categoryAverage(formatEuros(t.average), n),
  );
}

(String, String) _savingSay(CategoryTrend t) {
  final n = t.months.length - 1;
  final gained = t.gained;
  final period = l10n.accountMonths(n);
  return (
    gained.abs() < 50
        ? l10n.accountFlat(period)
        : gained > 0
        ? l10n.accountUp(formatEuros(gained), period)
        : l10n.accountDown(formatEuros(-gained), period),
    n > 1 && gained >= 50 * n
        ? l10n.accountPerMonth(formatEuros((gained / n).round()))
        : '',
  );
}

/// Who was paid from the category in the month seen, or null with a single
/// payee, which compares with nothing.
StatCard? payeesCard(
  CategoryTrend t, {
  required bool current,
  required String month,
}) {
  const most = 5;
  final all = t.payees;
  if (all.length < 2) return null;
  final shown = all.take(all.length == most + 1 ? most + 1 : most).toList();
  final rest = all.skip(shown.length).fold(0, (sum, p) => sum + p.total);
  return StatCard(
    id: 'payees',
    title: current ? l10n.categoryWhere : l10n.categoryWhereIn(month),
    chart: (width) =>
        _Payees(shown: shown, others: all.length - shown.length, rest: rest),
  );
}

class _Payees extends StatelessWidget {
  const _Payees({
    required this.shown,
    required this.others,
    required this.rest,
  });

  final List<PayeeTotal> shown;
  final int others;
  final int rest;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const style = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600);
    final rows = [
      for (final p in shown)
        (
          p.payee.isEmpty ? l10n.commonNoPayee : payeeLabel(p.payee),
          p.total,
          c.accent,
        ),
      if (others > 0) (l10n.categoryOtherPayees(others), rest, c.chartOther),
    ];
    final top = rows.map((r) => r.$2).reduce(math.max);
    final figures = widestFigure(context, [
      for (final r in rows) formatEuros(r.$2),
    ], style);
    return Column(
      children: [
        for (final (name, total, color) in rows)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                spacing: 10,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: math.max(0.02, total / top),
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: figures,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Figure(formatEuros(total), style: style),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
