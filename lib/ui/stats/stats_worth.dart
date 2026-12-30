import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../budget/account_types.dart';
import '../../budget/loan_plan.dart';
import '../../budget/stats.dart';
import '../../core/money.dart';
import '../../core/month.dart';
import '../../data/database.dart';
import '../../l10n/l10n.dart';
import '../icons.dart';
import '../labels.dart';
import '../widgets.dart';
import 'charts.dart';
import 'stats_cards.dart';
import 'stats_month.dart' show monthTicks;

/// Whether what is owned less what is owed went up.
StatCard worthAnswer(StatsPen p, {VoidCallback? onTap}) {
  final f = p.f;
  final home = onTap != null;
  final nets = f.nets;
  final (since, then) = f.worthSince;
  final change = f.net - then;
  final from = Stats.monthSeen(since, f.month);
  final alone = nets.length < 2 || since == f.month;
  final empty = nets.every((n) => n.$2 == 0);
  final values = [for (final n in nets) n.$2];
  final low = values.reduce(math.min);
  final high = values.reduce(math.max);
  final both = low < 0 && high > 0;
  final span = high - low;
  final pad = span == 0 ? math.max(10000, high.abs() ~/ 10) : span * 0.2;
  final last = nets.length - 1;
  return StatCard(
    id: 'worth',
    question: home ? l10n.statsAskWorth : null,
    headline: true,
    onTap: onTap,
    title: empty
        ? l10n.statsNoWorth
        : alone
        ? l10n.statsWorthStart(formatEuros(f.net))
        : change.abs() < 50
        ? l10n.statsWorthFlat(from)
        : change > 0
        ? l10n.statsWorthUp(formatEuros(change), from)
        : l10n.statsWorthDown(formatEuros(-change), from),
    say: empty ? '' : l10n.statsWorthSay,
    chart: empty || alone
        ? null
        : (w) => LineChart(
            width: w,
            height: 140,
            spec: LineSpec(
              n: nets.length,
              min: low - pad * 1.2,
              max: high + pad * 1.2,
              zero: both,
              semantics:
                  '${l10n.statsWorthHistory}. '
                  '${[for (final n in nets) l10n.commonLabelValue(monthTitle(n.$1), formatEuros(n.$2))].join(', ')}',
              solid: [for (final (i, v) in values.indexed) (i, v.toDouble())],
              marks: [
                for (final (i, v) in values.indexed)
                  if (nets.length <= 13 || i == 0 || i == last)
                    (
                      i: i,
                      v: v.toDouble(),
                      text: i == 0 || i == last ? formatEuros(v) : null,
                      color: null,
                    ),
              ],
              xs: monthTicks([for (final n in nets) n.$1]),
              tip: home
                  ? null
                  : (i) => ChartTip(monthTitle(nets[i].$1), [
                      TipRow(
                        formatCents(values[i]),
                        l10n.statsNet,
                        color: p.colors.accent,
                      ),
                    ]),
            ),
          ),
    table: empty
        ? null
        : StatTable(
            header: [l10n.statsMonth, l10n.statsNet, l10n.statsGap],
            widths: const [34, 33, 33],
            rows: [
              for (final (i, (m, v)) in nets.indexed)
                [
                  Cell(Stats.monthAxisYear(m)),
                  p.cell(v),
                  i == 0 ? const Cell('—') : p.cell(v - values[i - 1]),
                ],
            ],
          ),
  );
}

List<StatCard> worthCards(StatsPen p) => [
  worthAnswer(p),
  _accounts(p),
  // The goals, the reserve and the projection start from today: they would
  // say nothing of a month gone by.
  if (p.f.current) ...[_goals(p), _reserve(p), ?_ahead(p)],
];

StatCard _accounts(StatsPen p) {
  final f = p.f;
  final c = p.colors;
  final all = [
    for (final a in f.data.accounts)
      if (!a.deleted) (account: a, balance: f.balances[a.id] ?? 0),
  ];
  final have = all.where((a) => a.balance > 0).toList()
    ..sort((a, b) => b.balance.compareTo(a.balance));
  final owe = all.where((a) => a.balance < 0).toList()
    ..sort((a, b) => a.balance.compareTo(b.balance));
  int sum(List<({AccountRow account, int balance})> list) =>
      list.fold(0, (sum, a) => sum + a.balance.abs());

  Month? loanEnd(AccountRow account) {
    if (account.type != loanType) return null;
    final plan = LoanPlan.of(f.data, account, f.today);
    final run = plan.run();
    return run == null || run.months == 0 ? null : plan.endOf(run.months);
  }

  Widget row(({AccountRow account, int balance}) a) {
    // Only a loan is paid back little by little: a card is, every month.
    final repaid = a.balance < 0 && a.account.kind == 'tracking'
        ? repaidShare(f.data, a.account.id, f.today)
        : null;
    final end = repaid != null && f.current ? loanEnd(a.account) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FigureRow(
          name: a.account.name,
          figure: p.money(a.balance.abs()),
          sub: repaid == null
              ? null
              : end == null
              ? l10n.statsRepaid(percent0(repaid.toDouble()))
              : l10n.statsRepaidEnd(
                  percent0(repaid.toDouble()),
                  monthYear(end),
                ),
        ),
        if (repaid != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Meter(percent: repaid, color: c.accent, height: 6),
          ),
      ],
    );
  }

  return StatCard(
    id: 'accounts',
    title: l10n.commonAccounts,
    say: all.every((a) => a.balance == 0)
        ? l10n.statsNoWorth
        : f.current
        ? ''
        : l10n.statsAtDay(dayMonthYear(f.today)),
    chart: have.isEmpty && owe.isEmpty
        ? null
        : (_) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (have.isNotEmpty) ...[
                FigureRow(
                  name: l10n.statsYouHave,
                  figure: p.money(sum(have)),
                  strong: true,
                ),
                for (final a in have) row(a),
              ],
              if (have.isNotEmpty && owe.isNotEmpty)
                Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  color: c.line,
                ),
              if (owe.isNotEmpty) ...[
                FigureRow(
                  name: l10n.statsYouOwe,
                  figure: p.money(sum(owe)),
                  strong: true,
                ),
                for (final a in owe) row(a),
              ],
            ],
          ),
    table: have.isEmpty && owe.isEmpty
        ? null
        : StatTable(
            header: [l10n.commonAccount, l10n.commonBalance],
            widths: const [56, 44],
            rows: [
              for (final a in [...have, ...owe])
                [Cell(a.account.name), p.cell(a.balance)],
            ],
            footer: [Cell(l10n.statsNet), p.cell(f.net)],
          ),
  );
}

StatCard _goals(StatsPen p) {
  final f = p.f;
  final c = p.colors;
  final goals = goalForecasts(f.data, f.budget);
  final late = goals.where((g) => g.late).length;
  String when(GoalForecast g) => g.left == 0
      ? l10n.statsGoalReached
      : g.months == null
      ? l10n.statsNever
      : () {
          final month = f.budget.month.plus(g.months!);
          return month.year == f.month.year
              ? Stats.capMonth(month)
              : monthTitle(month);
        }();
  return StatCard(
    id: 'goals',
    title: l10n.commonGoals,
    right: true,
    say: goals.isEmpty ? l10n.statsNoGoals : Stats.goalsSay(late, goals.length),
    chart: goals.isEmpty
        ? null
        : (_) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              for (final g in goals)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: Text(
                            g.line.category.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        Text(
                          when(g),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Meter(percent: g.share, color: c.accent, height: 6),
                    if (g.left > 0)
                      StatText(
                        g.dueIn == null
                            ? l10n.statsGoalLeft(formatEuros(g.left))
                            : l10n.statsGoalLeftDue(
                                formatEuros(g.left),
                                Stats.monthSeen(
                                  f.budget.month.plus(g.dueIn!),
                                  f.month,
                                ),
                              ),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textSecondary,
                        ),
                      ),
                    if (g.late && g.months != null)
                      Row(
                        spacing: 6,
                        children: [
                          PcIcon(PcIcons.clock, size: 14, color: c.warn),
                          Expanded(
                            child: Text(
                              l10n.statsMonthsLate(g.months! - g.dueIn!),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: c.warn,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
            ],
          ),
    table: goals.isEmpty
        ? null
        : StatTable(
            header: [l10n.commonGoal, l10n.statsLeft, l10n.statsReachedOn],
            widths: const [38, 28, 34],
            rows: [
              for (final g in goals)
                [Cell(g.line.category.name), p.cell(g.left), Cell(when(g))],
            ],
          ),
  );
}

StatCard _reserve(StatsPen p) {
  final f = p.f;
  final days = bufferDays(f.data, f.lines, f.month, f.today);
  return StatCard(
    id: 'reserve',
    title: days == null
        ? l10n.statsNoBuffer
        : l10n.statsWithoutIncome(math.max(0, days)),
    say: days == null ? '' : l10n.statsWithoutIncomeText,
    right: true,
  );
}

/// Net worth over the twelve months to come, at the pace of the last ones.
StatCard? _ahead(StatsPen p) {
  final f = p.f;
  final c = p.colors;
  final nets = f.nets.length > 6 ? f.nets.sublist(f.nets.length - 6) : f.nets;
  if (nets.every((n) => n.$2 == 0)) return null;
  final net = f.net;
  final gain0 = monthlyTrend([for (final n in nets) n.$2]);
  final gain = gain0 + p.view.gainShift;
  final last = nets.length - 1;
  final up = gain >= 0;
  final lowF = up ? 0.7 : 1.3;
  final highF = up ? 1.3 : 0.7;
  int at(int k, [double factor = 1]) => worthAhead(net, gain, k, factor);
  final loans = loansOn(f.data, f.today);
  final repay0 = -monthlyTrend([
    for (final n in nets) loansOn(f.data, monthCutoff(n.$1, f.today)),
  ]);
  final repay = math.max(0, repay0 + p.view.repayShift);
  Month ahead(int k) => f.month.plus(k);
  final labels = [
    for (final n in nets) monthAxis(n.$1),
    for (var k = 1; k <= 12; k++) monthAxis(ahead(k)),
  ];
  final n = labels.length;
  final values = [for (final n in nets) n.$2, at(12, lowF), at(12, highF)];
  final lo = values.reduce(math.min);
  final hi = values.reduce(math.max);
  final pad = hi == lo ? math.max(100, hi.abs() ~/ 10) : 0;
  return StatCard(
    id: 'worth-ahead',
    title: l10n.statsWorthAhead,
    tag: l10n.statsEstimate,
    say: Stats.worthAheadSay(
      formatEuros(at(12)),
      formatEuros(at(12, lowF)),
      formatEuros(at(12, highF)),
      loans > 0 ? formatEuros(math.max(0, loans - 12 * repay)) : null,
    ),
    legend: [
      (LegendKey(c.accent, line: true), l10n.statsSeen),
      (LegendKey(c.accent, line: true, dashed: true), l10n.statsEstimate),
      (LegendKey(Color.lerp(c.surface, c.accent, 0.22)!), l10n.statsRange),
    ],
    chart: (w) => LineChart(
      width: w,
      height: 170,
      spec: LineSpec(
        n: n,
        min: (lo - (hi - lo) * 0.15 - pad).toDouble(),
        max: (hi + (hi - lo) * 0.12 + pad).toDouble(),
        zero: lo < 0 && hi > 0,
        semantics: l10n.statsWorthAheadAria(formatEuros(at(12))),
        solid: [for (final (i, p) in nets.indexed) (i, p.$2.toDouble())],
        dashed: [for (var k = 0; k <= 12; k++) (last + k, at(k).toDouble())],
        low: [for (var k = 0; k <= 12; k++) (last + k, at(k, lowF).toDouble())],
        high: [
          for (var k = 0; k <= 12; k++) (last + k, at(k, highF).toDouble()),
        ],
        marks: [
          (i: last, v: net.toDouble(), text: l10n.commonToday, color: null),
          (
            i: n - 1,
            v: at(12).toDouble(),
            text: formatEuros(at(12)),
            color: null,
          ),
        ],
        xs: [
          if (last > 1) (0, labels[0]),
          (last, labels[last]),
          (n - 1, Stats.monthAxisYear(ahead(12))),
        ],
        tip: (i) => i <= last
            ? ChartTip(monthTitle(nets[i].$1), [
                TipRow(
                  formatCents(nets[i].$2),
                  l10n.statsSeenLower,
                  color: c.accent,
                ),
              ])
            : ChartTip(monthTitle(ahead(i - last)), [
                TipRow(
                  formatEuros(at(i - last)),
                  l10n.statsExpectedLower,
                  color: c.accent,
                  dashed: true,
                ),
                TipRow(
                  l10n.statsBetween(
                    formatEuros(at(i - last, lowF)),
                    formatEuros(at(i - last, highF)),
                  ),
                  l10n.statsRangeLower,
                ),
              ]),
      ),
    ),
    foot: (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        StepRow(
          label: l10n.statsNetSaving,
          value: formatEuros(gain),
          what: l10n.statsNetSavingLower,
          minus: () => p.change(
            (view) => view.copyWith(gainShift: view.gainShift - 5000),
          ),
          plus: () => p.change(
            (view) => view.copyWith(gainShift: view.gainShift + 5000),
          ),
        ),
        if (loans > 0)
          StepRow(
            label: l10n.statsRepay,
            value: formatEuros(repay),
            what: l10n.statsRepayLower,
            minus: () => p.change(
              (view) => view.copyWith(
                repayShift: math.max(-repay0, view.repayShift - 1000),
              ),
            ),
            plus: () => p.change(
              (view) => view.copyWith(repayShift: view.repayShift + 1000),
            ),
          ),
        Text(
          l10n.statsWorthNote,
          style: TextStyle(fontSize: 12.5, height: 1.4, color: c.textTertiary),
        ),
      ],
    ),
    table: StatTable(
      header: [l10n.statsMonth, l10n.statsWorth, l10n.statsRange],
      widths: const [34, 28, 38],
      rows: [
        for (final n in nets)
          [Cell(Stats.monthAxisYear(n.$1)), p.cell(n.$2), const Cell('—')],
        for (final k in const [3, 6, 9, 12])
          [
            Cell(Stats.monthAxisYear(ahead(k))),
            p.cell(at(k)),
            Cell(
              l10n.statsBetween(
                formatEuros(at(k, lowF)),
                formatEuros(at(k, highF)),
              ),
              figure: true,
            ),
          ],
      ],
    ),
  );
}
