import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/preferences.dart';
import '../../budget/account_trend.dart';
import '../../budget/stored_names.dart';
import '../../core/money.dart';
import '../../core/month.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../labels.dart';
import '../stats/charts.dart';
import '../stats/stats_cards.dart';
import '../stats/stats_month.dart' show monthTicks;
import '../widgets.dart';

/// Where an account stands, above its transactions: what to expect of it,
/// its balance over time, and what came in and went out this month. It folds
/// down to its title, the same for every account of the device.
class AccountCard extends ConsumerWidget {
  const AccountCard(this.trend, {super.key, required this.wide});

  final AccountTrend trend;

  /// Next to a table of transactions, which it leaves the room to at first.
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final radius = context.metrics.radiusLarge;
    final open = ref.watch(prefsProvider).accountCard ?? !wide;
    final (:title, :say, :status) = _verdict(c, trend);
    final head = Semantics(
      expanded: open,
      child: Tappable(
        radius: radius,
        onTap: () => ref
            .read(preferencesProvider.notifier)
            .set('account_card', '${!open}'),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, wide ? 12 : 16, 14, wide ? 12 : 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              if (status case (:final color, :final icon))
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: PcIcon(icon, size: 18, color: color),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    StatText(
                      title,
                      style: TextStyle(
                        fontSize: wide ? 15 : 17,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (say.isNotEmpty && (open || wide))
                      StatText(
                        say,
                        style: TextStyle(
                          fontSize: wide ? 13 : 13.5,
                          height: 1.45,
                          color: c.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: const Duration(milliseconds: 220),
                curve: peculeCurve,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: PcIcon(PcIcons.chevD, size: 18, color: c.textTertiary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          head,
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = box.maxWidth;
                  final spec = _spec(c, trend);
                  if (spec == null) return _Flows(trend);
                  if (width < 620) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [
                        LineChart(width: width, height: 130, spec: spec),
                        Divider(height: 1, color: c.line),
                        _Flows(trend),
                      ],
                    );
                  }
                  const side = 210.0;
                  return Row(
                    spacing: 28,
                    children: [
                      LineChart(
                        width: width - side - 28,
                        height: 120,
                        spec: spec,
                      ),
                      SizedBox(
                        width: side,
                        child: _Flows(trend, stacked: true),
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

String _signed(int cents) =>
    cents > 0 ? '+${formatEuros(cents)}' : formatEuros(cents);

typedef _Verdict = ({
  String title,
  String say,
  ({Color color, String icon})? status,
});

DateTime _ahead(AccountTrend t, int days) =>
    DateTime(t.today.year, t.today.month, t.today.day + days);

_Verdict _verdict(PeculeColors c, AccountTrend t) {
  final warn = (color: c.warn, icon: PcIcons.warn);
  final bad = (color: c.bad, icon: PcIcons.warn);
  if (t.setAside case final aside?) {
    final owed = -t.balance;
    if (owed <= 0) {
      return (title: l10n.accountCardClear, say: '', status: null);
    }
    return (
      title: aside >= owed
          ? l10n.accountCardReady
          : l10n.accountCardShort(formatCents(owed - math.max(0, aside))),
      say: l10n.accountCardSay(
        formatCents(owed),
        formatCents(math.max(0, aside)),
      ),
      status: aside >= owed ? null : warn,
    );
  }
  if (t.outlook case final outlook?) {
    String day(int i) => longDayMonth(_ahead(t, i));
    final low = outlook.lowAt == 0
        ? l10n.accountLowToday
        : l10n.accountLow(formatEuros(outlook.low), day(outlook.lowAt));
    if (t.balance < 0) {
      return (
        title: l10n.accountOverdrawn(formatCents(-t.balance)),
        say: switch (outlook.backAt) {
          final at? => l10n.accountBack(day(at)),
          null => l10n.accountNotBack(day(trendDays)),
        },
        status: bad,
      );
    }
    if (outlook.underAt case final at?) {
      return (title: l10n.accountUnder(day(at)), say: low, status: warn);
    }
    if (outlook.income case (day: final at, :final payee)) {
      return (
        title: l10n.accountUntilIncome,
        say: [
          l10n.accountIncome(
            payee.isEmpty ? l10n.commonNoPayee : payeeLabel(payee),
            day(at),
          ),
          low,
        ].join(' '),
        status: null,
      );
    }
    return (title: l10n.accountHolds(trendDays), say: low, status: null);
  }
  final change = t.change;
  final months = t.ends.length - 1;
  final period = months > 0
      ? l10n.accountMonths(months)
      : l10n.accountDays(math.max(1, t.past.length - 1));
  return (
    title: change.abs() < 50
        ? l10n.accountFlat(period)
        : change > 0
        ? l10n.accountUp(formatEuros(change), period)
        : l10n.accountDown(formatEuros(-change), period),
    say: t.ends.isEmpty
        ? ''
        : t.account.kind == 'tracking'
        ? l10n.accountPut(_signed(t.put), _signed(change - t.put))
        : months > 1 && change >= 50 * months
        ? l10n.accountPerMonth(formatEuros((change / months).round()))
        : '',
    status: null,
  );
}

/// Null with a single point, which draws no line.
LineSpec? _spec(PeculeColors c, AccountTrend t) {
  final monthly = t.ends.isNotEmpty;
  final past = monthly ? [for (final (_, v) in t.ends) v] : t.past;
  final outlook = t.outlook;
  final ahead = outlook?.balance ?? const <int>[];
  final now = past.length - 1;
  final n = past.length + math.max<int>(0, ahead.length - 1);
  if (n < 2) return null;

  final values = [...past, ...ahead];
  final low = values.reduce(math.min);
  final high = values.reduce(math.max);
  final pad = high == low
      ? math.max(10000, high.abs() ~/ 10)
      : (high - low) * 0.25;
  DateTime dateAt(int i) => _ahead(t, i - now);
  final last = ahead.isEmpty ? past.last : ahead.last;
  final lowAt = outlook == null || outlook.lowAt == 0
      ? null
      : now + outlook.lowAt;
  LineMark mark(int i, int v, {bool text = true, Color? color}) =>
      (i: i, v: v.toDouble(), text: text ? formatEuros(v) : null, color: color);

  return LineSpec(
    n: n,
    min: low - pad.toDouble(),
    max: high + pad * 1.3,
    zero: low < 0 && high > 0,
    semantics: l10n.accountAria(
      t.account.name,
      monthly ? monthYear(t.ends.first.$1) : longDate(dateAt(0)),
      monthly ? monthYear(t.ends.last.$1) : longDate(dateAt(n - 1)),
      formatEuros(past.first),
      formatEuros(last),
    ),
    solid: [for (final (i, v) in past.indexed) (i, v.toDouble())],
    dashed: [for (final (i, v) in ahead.indexed) (now + i, v.toDouble())],
    marks: [
      if (outlook == null && now > 0) mark(0, past.first),
      mark(now, past.last, text: outlook == null),
      if (lowAt != null)
        mark(lowAt, outlook!.low, color: outlook.low < 0 ? c.warn : c.accent),
    ],
    xs: monthly
        ? monthTicks([for (final (m, _) in t.ends) m])
        : [
            // Too close to today, the two would run into each other.
            if (now >= n / 4) (0, dayMonth(dateAt(0))),
            (now, l10n.commonToday),
            if (outlook != null) (n - 1, dayMonth(dateAt(n - 1))),
          ],
    tip: (i) => monthly
        ? ChartTip(monthTitle(t.ends[i].$1), [
            TipRow(formatCents(past[i]), l10n.statsBalanceLower),
          ])
        : ChartTip(
            i == now ? l10n.commonToday : l10n.statsOn(longDayMonth(dateAt(i))),
            [
              TipRow(
                formatCents(i <= now ? past[i] : ahead[i - now]),
                i <= now ? l10n.statsBalanceLower : l10n.statsExpectedBalance,
                color: c.accent,
                dashed: i > now,
              ),
              if (i > now)
                for (final e in outlook!.events[i - now])
                  TipRow(
                    formatCents(e.amount, plus: true),
                    e.payee.isEmpty ? l10n.commonNoPayee : payeeLabel(e.payee),
                    color: c.chartOther,
                  ),
            ],
          ),
  );
}

/// What came in and went out this month, against the month before by the
/// same day.
class _Flows extends StatelessWidget {
  const _Flows(this.trend, {this.stacked = false});

  final AccountTrend trend;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = trend;
    final month = monthName(Month.of(t.today));
    final day = dayMonth(t.beforeDay);
    final card = t.account.kind == 'credit';
    Widget flow(String label, int now, int before) {
      final change = now - before;
      final small = TextStyle(fontSize: 12.5, color: c.textSecondary);
      return MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(label, style: small),
            Figure(
              formatEuros(now),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (before > 0)
              StatText(
                change.abs() < 50
                    ? l10n.accountSameAs(day)
                    : change > 0
                    ? l10n.accountMoreThan(formatEuros(change), day)
                    : l10n.accountLessThan(formatEuros(-change), day),
                style: small,
              ),
          ],
        ),
      );
    }

    final incoming = flow(
      card ? l10n.accountPaidBack(month) : l10n.accountIn(month),
      t.month.inflow,
      t.before.inflow,
    );
    final outgoing = flow(
      card ? l10n.accountSpent(month) : l10n.accountOut(month),
      t.month.outflow,
      t.before.outflow,
    );
    final both = card ? [outgoing, incoming] : [incoming, outgoing];
    return stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: both,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [for (final f in both) Expanded(child: f)],
          );
  }
}
