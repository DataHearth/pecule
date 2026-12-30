import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../budget/loan_plan.dart';
import '../../budget/loans.dart';
import '../../budget/stored_names.dart';
import '../../core/money.dart';
import '../../core/month.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../labels.dart';
import '../stats/charts.dart';
import '../stats/stats_cards.dart';
import 'loan_fields.dart';

/// Where a loan stands, above its transactions: the payments made and those
/// left, what the last one was spent on, and what paying more would change.
class LoanCards extends StatefulWidget {
  const LoanCards(this.plan, {super.key, this.brief = false});

  final LoanPlan plan;

  /// Only the payments made and those left, for a preview of the loan.
  final bool brief;

  @override
  State<LoanCards> createState() => _LoanCardsState();
}

class _LoanCardsState extends State<LoanCards> {
  /// The simulator, folded where the transactions are right under it.
  var _open = false;

  /// The steps, folded to the next one.
  var _stepsOpen = false;

  /// What is tried in the simulator; null until a slider is moved.
  int? _extra;
  var _once = 0;

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final two = width >= 620;
        return CardColumns(
          cards: [
            _book(context, plan),
            if (!widget.brief) ...[
              ?_split(context, plan),
              ?_steps(context, plan),
              ?_whatIf(context, plan, open: _open || two),
            ],
          ],
          width: width,
          gap: 14,
          two: two,
          tables: false,
        );
      },
    );
  }

  StatCard _book(BuildContext context, LoanPlan plan) {
    final c = context.colors;
    final run = plan.run();
    final payment = plan.payment;
    final paid = plan.months.length;
    final (title, say) = plan.over
        ? (l10n.loanOver, l10n.loanSquares(paid, percent0(100)))
        : run != null
        ? (
            l10n.loanLeft(run.months, monthYear(plan.endOf(run.months))),
            l10n.loanSquares(paid, percent0(plan.repaid.toDouble())),
          )
        : payment != null
        ? (l10n.loanEndless, l10n.loanEndlessText(formatEuros(payment)))
        : paid == 0
        ? (l10n.loanNoPayment, l10n.loanNoPaymentText)
        : (l10n.loanIrregular, l10n.loanIrregularText);
    final squares = _Squares.of(plan, run?.months ?? 0);
    final day = plan.nextDay;
    return StatCard(
      id: 'loan-book',
      headline: true,
      title: title,
      say: say,
      legend: [
        if (paid > 0) (LegendKey(c.accent), l10n.loanPaid),
        if (squares.missed) (_Square(_State.missed, size: 10), l10n.loanMissed),
        if (run != null && run.months > 0)
          (
            _Square(_State.next, size: 10),
            day == null
                ? l10n.loanNext
                : l10n.loanNextOn(shortDate(dayKey(day))),
          ),
        if (run != null && run.months > 1)
          (_Square(_State.toCome, size: 10), l10n.loanToCome),
      ],
      chart: squares.states.isEmpty
          ? null
          : (w) => _Grid(squares, paid: paid, left: run?.months ?? 0, width: w),
    );
  }

  StatCard? _split(BuildContext context, LoanPlan plan) {
    final c = context.colors;
    final last = plan.months.lastOrNull;
    final charged =
        last != null &&
        (last.interest != 0 || last.insurance != 0 || last.other != 0);
    // Without a rate, the date above counts on a loan that costs nothing.
    final hint = plan.loan.loanRate != null || plan.over
        ? null
        : (double _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.loanNoRate,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: c.textSecondary,
                ),
              ),
              LinkButton(
                label: l10n.loanGiveRate,
                icon: PcIcons.chevR,
                onTap: () => showLoanTerms(context, plan.loan),
              ),
            ],
          );
    if (last == null && hint == null) return null;
    final parts = [
      if (last != null) ...[
        (color: c.accent, name: l10n.loanPrincipal, amount: last.principal),
        (
          color: c.chartSeries[1],
          name: payeeLabel(interestPayee),
          amount: last.interest,
        ),
        (
          color: c.chartOther,
          name: payeeLabel(insurancePayee),
          amount: last.insurance,
        ),
        (
          color: c.textTertiary,
          name: payeeLabel(loanOtherPayee),
          amount: last.other,
        ),
      ],
    ];
    final sum = parts.fold(0, (sum, p) => sum + math.max(0, p.amount));
    return StatCard(
      id: 'loan-split',
      title: l10n.loanSplit,
      say: last == null || !charged
          ? ''
          : last.principal <= 0
          ? l10n.loanSplitNone(formatEuros(last.paid))
          : l10n.loanSplitText(
              formatEuros(last.paid),
              formatEuros(last.principal),
            ),
      chart: !charged
          ? null
          : (w) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                ShareBar([
                  for (final p in parts)
                    if (p.amount > 0) (color: p.color, share: p.amount / sum),
                ], width: w),
                Column(
                  children: [
                    for (final p in parts)
                      if (p.amount != 0)
                        FigureRow(
                          dense: true,
                          lead: LegendKey(p.color),
                          name: p.name,
                          figure: formatCents(p.amount),
                        ),
                  ],
                ),
              ],
            ),
      foot: hint,
    );
  }

  StatCard? _steps(BuildContext context, LoanPlan plan) {
    final run = plan.run();
    final steps = plan.steps(run);
    if (steps.isEmpty) return null;
    final next = steps.where((s) => !s.done).firstOrNull;
    if (next != null && !_stepsOpen) {
      return StatCard(
        id: 'loan-steps',
        question: l10n.loanStepNext,
        title: l10n.loanStepIn(
          percent0(next.share.toDouble()),
          monthYear(next.month),
        ),
        onTap: () => setState(() => _stepsOpen = true),
      );
    }
    return StatCard(
      id: 'loan-steps',
      title: l10n.loanSteps,
      // Alone with where the last payment went once the loan is over.
      right: plan.over,
      chart: (_) => _Steps([
        for (final s in steps)
          if (s.done)
            (
              title: monthTitle(s.month),
              say: s.left == 0
                  ? l10n.loanStepNothing
                  : l10n.loanStepWas(formatEuros(s.left)),
              share: s.share,
              reached: true,
            ),
        if (!plan.over)
          (
            title: l10n.commonToday,
            say: l10n.loanStepPaid(plan.months.length),
            share: plan.repaid,
            reached: true,
          ),
        for (final s in steps)
          if (!s.done)
            (
              title: monthTitle(s.month),
              say: s.left == 0
                  ? l10n.loanStepLast(formatEuros(plan.lastPayment(run!)))
                  : l10n.loanStepLeft(formatEuros(s.left)),
              share: s.share,
              reached: false,
            ),
      ]),
    );
  }

  StatCard? _whatIf(BuildContext context, LoanPlan plan, {required bool open}) {
    final payment = plan.payment;
    if (payment == null || plan.owed == 0) return null;
    final c = context.colors;
    final step = _stepFor(payment, const [500, 1000, 2000, 5000, 10000, 50000]);
    // A lump sum of about half the debt, and never more than all of it.
    final onceStep = _stepFor(plan.owed * 2 ~/ 5, const [
      5000,
      10000,
      20000,
      50000,
      100000,
      200000,
      500000,
      1000000,
    ]);
    final onceMax = math.min(30, plan.owed ~/ onceStep) * onceStep;
    final extra = math.min(_extra ?? 5 * step, 30 * step);
    final once = math.min(_once, onceMax);
    final base = plan.run();
    final run = plan.run(extra: extra, once: once);
    if (!open) {
      final won = base == null || run == null ? 0 : base.months - run.months;
      return StatCard(
        id: 'loan-what-if',
        right: true,
        question: l10n.loanWhatIf,
        title: won > 0
            ? l10n.loanTeaser(formatEuros(extra), loanTime(won))
            : run == null
            ? l10n.loanEndless
            : l10n.loanDoneIn(monthYear(plan.endOf(run.months))),
        onTap: () => setState(() => _open = true),
      );
    }
    final end = run == null || run.months == 0
        ? null
        : monthYear(plan.endOf(run.months));
    return StatCard(
      id: 'loan-what-if',
      right: true,
      title: l10n.loanWhatIf,
      say: [
        run == null
            ? l10n.loanEndless
            : end == null
            ? l10n.loanDoneNow
            : l10n.loanDoneIn(end),
        if (base != null)
          l10n.loanOtherwise(monthYear(plan.endOf(base.months))),
      ].join(' '),
      legend: [
        if (run != null)
          (LegendKey(c.accent, line: true, dashed: true), l10n.loanWith),
        if (base != null)
          (LegendKey(c.chartOther, line: true, dashed: true), l10n.loanWithout),
      ],
      chart: run == null
          ? null
          : (w) => _Descent(plan, base: base, run: run, width: w),
      foot: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          AmountSlider(
            label: l10n.loanExtra,
            value: extra,
            max: 30 * step,
            step: step,
            plus: true,
            onChanged: (v) => setState(() => _extra = v),
          ),
          if (onceMax > 0)
            AmountSlider(
              label: l10n.loanOnce,
              value: once,
              max: onceMax,
              step: onceStep,
              onChanged: (v) => setState(() => _once = v),
            ),
          if (base != null && run != null)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  _Result(l10n.loanSooner, loanTime(base.months - run.months)),
                  if (base.interest > 0)
                    _Result(
                      l10n.loanLessInterest,
                      formatEuros(base.interest - run.interest),
                    ),
                ],
              ),
            ),
          Text(
            l10n.loanPenalty,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: c.textTertiary,
            ),
          ),
        ],
      ),
    );
  }

  /// The smallest of [steps] of which thirty reach [amount].
  static int _stepFor(int amount, List<int> steps) =>
      steps.firstWhere((s) => 30 * s >= amount, orElse: () => steps.last);
}

/// `6 mois`, `2 ans et 3 mois`.
String loanTime(int months) => switch ((months ~/ 12, months % 12)) {
  (0, final m) => l10n.loanMonths(m),
  (final y, 0) => l10n.loanYears(y),
  (final y, final m) => l10n.loanYearsMonths(
    l10n.loanYears(y),
    l10n.loanMonths(m),
  ),
};

enum _State { paid, missed, next, toCome }

/// One square a month, from the first payment to the last.
class _Squares {
  const _Squares(this.states, this.last);

  factory _Squares.of(LoanPlan plan, int left) {
    final paid = {for (final m in plan.months) m.month};
    final states = <Month, _State>{for (final m in paid) m: _State.paid};
    if (plan.months.isNotEmpty) {
      final until = plan.over ? plan.months.last.month : plan.next;
      for (
        var m = plan.months.first.month;
        m.compareTo(until) < 0;
        m = m.next
      ) {
        states.putIfAbsent(m, () => _State.missed);
      }
    }
    for (var i = 0; i < left; i++) {
      states[plan.next.plus(i)] = i == 0 ? _State.next : _State.toCome;
    }
    return _Squares(
      states,
      plan.over
          ? plan.months.lastOrNull?.month
          : left > 0
          ? plan.endOf(left)
          : null,
    );
  }

  final Map<Month, _State> states;

  /// The month the loan ends in.
  final Month? last;

  bool get missed => states.containsValue(_State.missed);
}

class _Square extends StatelessWidget {
  const _Square(
    this.state, {
    required this.size,
    this.width,
    this.flag = false,
  });

  final _State state;
  final double size;

  /// As wide as it is high without it.
  final double? width;

  /// Marks the end of the loan.
  final bool flag;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: width ?? size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: switch (state) {
          _State.paid => c.accent,
          _State.toCome => c.surfaceMuted,
          _State.next || _State.missed => null,
        },
        border: switch (state) {
          _State.next => Border.all(color: c.accent, width: 2),
          _State.missed => Border.all(color: c.textTertiary),
          _ => null,
        },
        borderRadius: BorderRadius.circular(size < 12 ? 3 : 5),
      ),
      child: flag && size >= 14
          ? PcIcon(
              PcIcons.flag,
              size: size * 0.62,
              color: state == _State.paid ? c.onAccent : c.text,
            )
          : null,
    );
  }
}

/// The squares, a year to a line. The longer the loan, the lower the lines.
class _Grid extends StatelessWidget {
  const _Grid(
    this.squares, {
    required this.paid,
    required this.left,
    required this.width,
  });

  final _Squares squares;
  final int paid;
  final int left;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final months = squares.states.keys.toList()..sort();
    final first = months.first.year;
    final years = months.last.year - first + 1;
    final height = years <= 5
        ? 20.0
        : years <= 10
        ? 14.0
        : 8.0;
    final gap = height < 14 ? 3.0 : 4.0;
    final small = TextStyle(fontSize: 11, height: 1, color: c.textTertiary);
    final label = MediaQuery.textScalerOf(context).scale(30) + 6;
    final each = (width - label - 12 * gap) / 12;
    Widget line(Widget head, Widget Function(int month) cell) => Row(
      spacing: gap,
      children: [
        SizedBox(width: label, child: head),
        for (var m = 1; m <= 12; m++) SizedBox(width: each, child: cell(m)),
      ],
    );
    // Lines too low for a year each only show one in five.
    bool named(int i) => height >= 14 || i % 5 == 0;
    return Semantics(
      label: l10n.loanGridAria(paid, left),
      child: ExcludeSemantics(
        child: Column(
          spacing: gap,
          children: [
            line(
              const SizedBox.shrink(),
              (m) => FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(monthAxis(Month(first, m))[0], style: small),
              ),
            ),
            for (var i = 0; i < years; i++)
              SizedBox(
                height: height,
                child: line(
                  named(i)
                      ? OverflowBox(
                          maxHeight: double.infinity,
                          alignment: Alignment.centerLeft,
                          child: Text('${first + i}', style: small),
                        )
                      : const SizedBox.shrink(),
                  (m) {
                    final month = Month(first + i, m);
                    final state = squares.states[month];
                    return state == null
                        ? const SizedBox.shrink()
                        : _Square(
                            state,
                            size: height,
                            width: each,
                            flag: month == squares.last,
                          );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

typedef _StepLine = ({String title, String say, int share, bool reached});

/// The way of a loan from top to bottom, a dot for each step.
class _Steps extends StatelessWidget {
  const _Steps(this.lines);

  final List<_StepLine> lines;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const strong = TextStyle(
      fontSize: 14,
      height: 1.35,
      fontWeight: FontWeight.w600,
    );
    // The dots stand in the middle of the first line, whatever its size.
    final first = MediaQuery.textScalerOf(context).scale(14) * 1.35;
    return Column(
      children: [
        for (final (i, l) in lines.indexed)
          MergeSemantics(
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Column(
                    children: [
                      SizedBox(
                        height: first,
                        child: Center(
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: l.reached ? c.accent : null,
                              border: Border.all(color: c.accent, width: 2),
                            ),
                          ),
                        ),
                      ),
                      if (i + 1 < lines.length)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: lines[i + 1].reached
                                ? c.accent
                                : c.accentSoft,
                          ),
                        ),
                    ],
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: i + 1 < lines.length ? 14 : 0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.title, style: strong),
                          StatText(
                            l.say,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  StatText(percent0(l.share.toDouble()), style: strong),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// One thing paying more would change.
class _Result extends StatelessWidget {
  const _Result(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.accentSoft,
            borderRadius: BorderRadius.circular(context.metrics.radius),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12.5, color: c.accentText),
              ),
              StatText(
                value,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: c.accentText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The debt month after month: what it was, then where it goes with and
/// without paying more.
class _Descent extends StatelessWidget {
  const _Descent(
    this.plan, {
    required this.base,
    required this.run,
    required this.width,
  });

  final LoanPlan plan;
  final LoanRun? base;
  final LoanRun run;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Today stands at the end of the month before the next payment.
    final today = plan.next.previous;
    final from = [
      today,
      if (plan.balances.isNotEmpty) plan.balances.first.$1,
    ].reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    final at = from.monthsUntil(today);
    final past = [
      for (final (month, owed) in plan.balances)
        if (month.compareTo(today) < 0) (from.monthsUntil(month), owed),
      (at, plan.owed),
    ];
    final n = at + math.max<int>(base?.months ?? 0, run.months) + 1;
    List<LinePoint> points(LoanRun run) => [
      (at, plan.owed.toDouble()),
      for (final (i, owed) in run.owed.indexed) (at + i, owed.toDouble()),
    ];
    final max = past.fold(0, (max, p) => p.$2 > max ? p.$2 : max);
    int left(LoanRun run, int i) => run.owed.elementAtOrNull(i - at) ?? 0;
    return LineChart(
      width: width,
      height: 160,
      spec: LineSpec(
        n: math.max(2, n),
        max: max * 1.08,
        ticks: moneyTicks(max),
        semantics: l10n.loanChartAria(
          run.months == 0
              ? l10n.commonToday
              : monthYear(plan.endOf(run.months)),
        ),
        solid: [for (final (i, owed) in past) (i, owed.toDouble())],
        dashed: points(run),
        other: base == null ? const [] : points(base!),
        low: base == null ? const [] : points(run),
        high: base == null ? const [] : points(base!),
        marks: [
          (i: at, v: plan.owed.toDouble(), text: null, color: null),
          (i: at + run.months, v: 0, text: null, color: null),
        ],
        xs: [
          if (at > 0) (0, Stats.monthAxisYear(from)),
          if (n > 1) (n - 1, Stats.monthAxisYear(from.plus(n - 1))),
        ],
        tip: (i) => ChartTip(monthTitle(from.plus(i)), [
          if (i <= at)
            for (final (at, owed) in past)
              if (at == i) TipRow(formatEuros(owed), '', color: c.accent),
          if (i > at) ...[
            TipRow(
              formatEuros(left(run, i)),
              l10n.loanWith,
              color: c.accent,
              dashed: true,
            ),
            if (base case final base?)
              TipRow(
                formatEuros(left(base, i)),
                l10n.loanWithout,
                color: c.chartOther,
                dashed: true,
              ),
          ],
        ]),
      ),
    );
  }
}
