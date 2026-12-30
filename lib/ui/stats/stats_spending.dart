import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../budget/schedule.dart';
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

/// The colour of a group: its own whatever its rank, from its place in the
/// budget. Past the last of the series, all share the neutral one.
Color _groupColor(Figures f, PeculeColors c, String? id) {
  final i = f.liveGroups.indexWhere((g) => g.id == id);
  return i < 0 || i >= c.chartSeries.length ? c.chartOther : c.chartSeries[i];
}

/// The groups spending went to, as shares of a bar.
StatCard spendingAnswer(StatsPen p, {required VoidCallback onTap}) {
  final f = p.f;
  final c = p.colors;
  final shares = topShares(f.byGroup(f.spentLines), 4, l10n.statsOthers);
  final total = shares.fold(0, (sum, s) => sum + s.amount);
  final top = shares.firstOrNull;
  return StatCard(
    id: 'spending',
    question: l10n.statsWhere,
    headline: true,
    onTap: onTap,
    title: top == null
        ? l10n.statsNoSpending
        : 2 * top.amount > total
        ? l10n.statsHalfIn(top.name)
        : l10n.statsTopIn(top.name, percent0(100 * top.amount / total)),
    say: top == null ? '' : _total(f, f.spent),
    chart: top == null
        ? null
        : (w) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              _ShareBar([
                for (final s in shares)
                  (color: _groupColor(f, c, s.id), share: s.amount / total),
              ], width: w),
              Column(
                children: [
                  for (final s in shares)
                    FigureRow(
                      dense: true,
                      lead: LegendKey(_groupColor(f, c, s.id)),
                      name: s.name,
                      figure: formatEuros(s.amount),
                    ),
                ],
              ),
            ],
          ),
  );
}

String _total(Figures f, int spent) => f.single
    ? l10n.statsSpentTotal(formatEuros(spent))
    : l10n.statsSpentPerMonth(
        formatEuros(spent),
        formatEuros((spent / f.range.count).round()),
      );

/// Shares of a whole side by side; the widest say theirs.
class _ShareBar extends StatelessWidget {
  const _ShareBar(this.shares, {required this.width});

  final List<({Color color, double share})> shares;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final room = width - 2 * (shares.length - 1);
    return ExcludeSemantics(
      child: SizedBox(
        height: 28,
        child: Row(
          spacing: 2,
          children: [
            for (final s in shares)
              Container(
                width: room * s.share,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 8),
                clipBehavior: Clip.hardEdge,
                decoration: BoxDecoration(
                  color: s.color,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: room * s.share < 56
                    ? null
                    : Figure(
                        percent0(100 * s.share),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: readableOn(s.color, c),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The key a line without a category goes by when opened.
const _loose = '';

List<StatCard> spendingCards(StatsPen p) {
  final f = p.f;
  final account = f.budgetAccounts
      .where((a) => a.id == p.view.account)
      .firstOrNull;
  bool kept(Spend l) => account == null || l.accountId == account.id;
  final lines = f.spentLines.where(kept).toList();
  return [
    _cascade(p, lines, f.lines.where(kept).toList(), account?.name),
    _who(p, lines),
    if (f.current && account == null) _recurring(p),
  ];
}

typedef _Step = ({
  String? id,
  String name,
  int amount,
  double from,
  double to,
  bool ends,
});

/// From what came in to what is left, one bar for each group on the way.
StatCard _cascade(
  StatsPen p,
  List<Spend> lines,
  List<Spend> every,
  String? account,
) {
  final f = p.f;
  final groups = f.byGroup(lines);
  final spent = lines.fold(0, (sum, l) => sum + l.amount);
  final whole = account == null && f.income > 0;
  final left = f.income - spent;
  var at = whole ? f.income : spent;
  final steps = <_Step>[
    if (whole)
      (
        id: null,
        name: l10n.statsReceived,
        amount: f.income,
        from: 0,
        to: at.toDouble(),
        ends: true,
      ),
    for (final g in groups)
      () {
        final from = at.toDouble();
        at -= g.amount;
        return (
          id: g.id ?? _loose,
          name: g.name,
          amount: -g.amount,
          from: from,
          to: at.toDouble(),
          ends: false,
        );
      }(),
    if (whole)
      (
        id: null,
        name: left < 0 ? l10n.statsMissing : l10n.statsRemains,
        amount: left,
        from: 0,
        to: left.toDouble(),
        ends: true,
      ),
  ];
  final usual = {
    for (final s in f.shiftsOf(every, least: 0) ?? const <Shift>[])
      s.categoryId: s.usual,
  };
  return StatCard(
    id: 'cascade',
    headline: true,
    title: groups.isEmpty
        ? l10n.statsNoSpending
        : !whole
        ? _total(f, spent)
        : left < 0
        ? l10n.statsCascadeOver(formatEuros(-left))
        : f.current
        ? l10n.statsCascadeLeft(formatEuros(left), formatEuros(f.income))
        : l10n.statsCascadeWasLeft(formatEuros(left), formatEuros(f.income)),
    say: [
      if (account != null) l10n.statsFromAccount(account),
      if (groups.isNotEmpty) l10n.statsCascadeText,
    ].join(' '),
    chart: groups.isEmpty
        ? null
        : (w) => _Cascade(p, steps, lines: lines, usual: usual, width: w),
    table: groups.isEmpty
        ? null
        : StatTable(
            header: [l10n.commonCategory, l10n.commonSpent, l10n.statsUsual],
            widths: const [40, 30, 30],
            rows: [
              for (final g in groups)
                for (final (id, amount) in _inGroup(f, lines, g.id))
                  [
                    Cell(f.categoryName(id)),
                    p.cell(amount),
                    usual.isEmpty ? const Cell('—') : p.cell(usual[id] ?? 0),
                  ],
            ],
            footer: [Cell(l10n.statsTotal), p.cell(spent), const Cell('')],
          ),
  );
}

/// What the categories of [group] took, the largest first.
List<(String?, int)> _inGroup(Figures f, List<Spend> lines, String? group) {
  final out = <String?, int>{};
  for (final l in lines) {
    if (f.groupOf(l.categoryId) != group) continue;
    out[l.categoryId] = (out[l.categoryId] ?? 0) + l.amount;
  }
  return [for (final e in out.entries) (e.key, e.value)]
    ..sort((a, b) => b.$2.compareTo(a.$2));
}

class _Cascade extends StatelessWidget {
  const _Cascade(
    this.p,
    this.steps, {
    required this.lines,
    required this.usual,
    required this.width,
  });

  final StatsPen p;
  final List<_Step> steps;
  final List<Spend> lines;
  final Map<String?, int> usual;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ends = [
      0.0,
      for (final s in steps) ...[s.from, s.to],
    ];
    final low = ends.reduce(math.min);
    final high = ends.reduce(math.max);
    final scale = high == low ? 0.0 : width / (high - low);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in steps)
          if (s.ends)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: _step(c, s, low, scale),
            )
          else ...[
            Tappable(
              selected: p.view.opened == s.id,
              onTap: () => p.change(
                (view) =>
                    view.copyWith(opened: view.opened == s.id ? null : s.id),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: _step(c, s, low, scale),
              ),
            ),
            Fold(
              open: p.view.opened == s.id,
              child: p.view.opened == s.id
                  ? _Inside(
                      p,
                      group: s.id == _loose ? null : s.id,
                      lines: lines,
                      usual: usual,
                      width: width,
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
      ],
    );
  }

  Widget _step(PeculeColors c, _Step s, double low, double scale) {
    final open = !s.ends && p.view.opened == s.id;
    final weight = s.ends || open ? FontWeight.w600 : FontWeight.w400;
    final start = math.min(s.from, s.to);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          spacing: 6,
          children: [
            Expanded(
              child: Row(
                spacing: 6,
                children: [
                  Flexible(
                    child: Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: weight),
                    ),
                  ),
                  if (!s.ends)
                    PcIcon(
                      open ? PcIcons.chevD : PcIcons.chevR,
                      size: 14,
                      color: c.textTertiary,
                    ),
                ],
              ),
            ),
            Figure(
              p.money(s.amount),
              style: TextStyle(fontSize: 13.5, fontWeight: weight),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.only(left: math.max(0, (start - low) * scale)),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                height: 12,
                width: math.max(3, (s.to - s.from).abs() * scale),
                decoration: BoxDecoration(
                  // What comes in or is left, against what goes out.
                  color: s.ends && s.amount >= 0 ? c.accent : c.chartSeries[1],
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// What a line of the cascade holds: its categories against their usual
/// level or, without categories, who was paid.
class _Inside extends StatelessWidget {
  const _Inside(
    this.p, {
    required this.group,
    required this.lines,
    required this.usual,
    required this.width,
  });

  final StatsPen p;
  final String? group;
  final List<Spend> lines;
  final Map<String?, int> usual;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = p.f;
    final marked = group != null && usual.isNotEmpty;
    final rows = group == null
        ? [
            for (final t in topPayees(
              lines.where((l) => f.groupOf(l.categoryId) == null).toList(),
              firstDay(f.range.from),
              f.today,
              count: 8,
            ))
              (_payee(t.payee), t.total, 0),
          ]
        : [
            for (final (id, amount) in _inGroup(f, lines, group))
              (f.categoryName(id), amount, usual[id] ?? 0),
          ];
    final top = rows.fold(
      1,
      (m, r) => [m, r.$2, if (marked) r.$3].reduce(math.max),
    );
    final track = math.min(180.0, width * 0.3);
    const style = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
    final figures = widestFigure(context, [
      for (final r in rows) p.money(r.$2),
    ], style);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(context.metrics.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (marked)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                f.current ? l10n.statsUsualMarkSoFar : l10n.statsUsualMark,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: c.textSecondary,
                ),
              ),
            ),
          for (final (name, amount, usual) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                  ExcludeSemantics(
                    child: _UsualBar(
                      width: track,
                      value: math.max(0, amount) / top,
                      usual: marked ? math.max(0, usual) / top : null,
                      over: marked && amount - usual >= Figures.unusualFrom,
                    ),
                  ),
                  SizedBox(
                    width: figures,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Figure(p.money(amount), style: style),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _UsualBar extends StatelessWidget {
  const _UsualBar({
    required this.width,
    required this.value,
    required this.usual,
    required this.over,
  });

  final double width;

  /// Shares of the width.
  final double value;
  final double? usual;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget bar(double width, Color color) => Positioned(
      left: 0,
      top: 4,
      width: width,
      height: 8,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
    return SizedBox(
      width: width,
      height: 16,
      child: Stack(
        children: [
          bar(width, c.surfaceMuted),
          bar(width * value, over ? c.chartSeries[1] : c.chartOther),
          if (usual case final usual?)
            Positioned(
              left: (width - 2) * usual,
              top: 0,
              bottom: 0,
              width: 2,
              child: ColoredBox(color: c.text),
            ),
        ],
      ),
    );
  }
}

String _payee(String payee) =>
    payee.isEmpty ? l10n.commonNoPayee : payeeLabel(payee);

StatCard _who(StatsPen p, List<Spend> lines) {
  final f = p.f;
  final from = firstDay(f.range.from);
  final list = topPayees(lines, from, f.today, count: 5);
  final more = topPayees(lines, from, f.today, count: 20);
  return StatCard(
    id: 'who',
    title: l10n.statsWho,
    right: true,
    say: list.isEmpty ? l10n.statsNoSpending : '',
    chart: list.isEmpty
        ? null
        : (_) => Column(
            children: [
              for (final t in list)
                FigureRow(
                  dense: true,
                  name: _payee(t.payee),
                  figure: p.money(t.total),
                ),
            ],
          ),
    table: list.isEmpty
        ? null
        : StatTable(
            header: [
              l10n.commonPayee,
              l10n.statsCount,
              l10n.statsTotal,
              l10n.statsBasket,
            ],
            widths: const [31, 23, 23, 23],
            rows: [
              for (final t in more)
                [
                  Cell(_payee(t.payee)),
                  Cell('${t.count}', figure: true),
                  p.cell(t.total),
                  p.cell((t.total / t.count).round()),
                ],
            ],
          ),
  );
}

StatCard _recurring(StatsPen p) {
  final charges = recurringCharges(p.f.data);
  final perMonth = charges.fold(0, (sum, ch) => sum + ch.perMonth);
  const few = 3;
  final all = p.view.allCharges || charges.length <= few + 1;
  return StatCard(
    id: 'recurring',
    title: l10n.statsRecurring,
    right: true,
    say: charges.isEmpty
        ? l10n.statsNoFixed
        : l10n.statsFixedSay(formatEuros(perMonth), formatEuros(perMonth * 12)),
    chart: charges.isEmpty
        ? null
        : (_) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final ch in all ? charges : charges.take(few))
                FigureRow(
                  name: _payee(ch.row.payee),
                  figure: formatCents(-ch.row.amount),
                  sub: Stats.chargeLine(
                    repeatLabel(ch.every),
                    parseDay(ch.row.date!),
                    ch.every == Repeat.month ? null : formatCents(ch.perMonth),
                  ),
                ),
              if (charges.length > few + 1)
                LinkButton(
                  label: all
                      ? l10n.statsLess
                      : l10n.statsAllCharges(charges.length),
                  icon: all ? PcIcons.chevU : PcIcons.chevR,
                  onTap: () => p.change(
                    (view) => view.copyWith(allCharges: !view.allCharges),
                  ),
                ),
            ],
          ),
    table: charges.isEmpty
        ? null
        : StatTable(
            header: [l10n.commonPayee, l10n.commonAmount, l10n.statsPerMonth],
            widths: const [40, 30, 30],
            rows: [
              for (final ch in charges)
                [
                  Cell(_payee(ch.row.payee)),
                  p.cell(-ch.row.amount),
                  p.cell(ch.perMonth),
                ],
            ],
          ),
  );
}
