import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../budget/budget_math.dart';
import '../../budget/period.dart';
import '../../core/month.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../accounts/accounts_screen.dart' show accountType;
import '../icons.dart';
import '../labels.dart';
import '../panel.dart';
import '../widgets.dart';
import 'stats_cards.dart';
import 'stats_export.dart';
import 'stats_figures.dart';
import 'stats_month.dart';
import 'stats_period.dart';
import 'stats_spending.dart';
import 'stats_unusual.dart';
import 'stats_view.dart';
import 'stats_worth.dart';

/// Four questions about the money of a period, each with its answer; a tap
/// on one opens what the answer comes from.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key, required this.wide, required this.desktop});

  /// There is room for two columns.
  final bool wide;
  final bool desktop;

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  /// Kept while nothing they come from changes: they go through every
  /// transaction, and a slider redraws the screen on each step.
  Figures? _figures;
  Month? _first;

  String? _toast;
  bool _toastOk = true;
  Timer? _toastTimer;

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  StatsViewNotifier get _view => ref.read(statsViewProvider.notifier);

  void _show(String message, {bool ok = true}) {
    _toastTimer?.cancel();
    setState(() {
      _toast = message;
      _toastOk = ok;
    });
    _toastTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  Figures _figuresOf(BudgetData data, DateTime today, StatsPeriod period) {
    final last = _figures;
    final day = DateTime(today.year, today.month, today.day);
    final same = last != null && identical(last.data, data) && last.now == day;
    final now = Month.of(day);
    final first = _first = same ? _first! : firstMonth(data, now);
    final range = period.months(now, first);
    return _figures = same && last.range == range
        ? last
        : Figures(data, day, range);
  }

  List<StatCard> _cards(StatsPen pen, Question question) => switch (question) {
    Question.month => monthCards(pen),
    Question.spending => spendingCards(pen),
    Question.unusual => unusualCards(pen),
    Question.worth => worthCards(pen),
  };

  /// Writes the tables of the question open, or of the four of them.
  Future<void> _export(StatsPen pen, Question? question) async {
    final cards = [
      for (final q in question == null ? Question.values : [question])
        ..._cards(pen, q),
    ];
    final range = pen.f.range;
    final name = l10n.statsFile(
      Stats.fileSection(question),
      range.single ? range.to.key : '${range.from.key}_${range.to.key}',
    );
    try {
      final saved = await ref.read(fileSaverProvider)(
        name,
        csvDocument([for (final card in cards) ?card.table?.csv(card.title)]),
      );
      if (saved != null && mounted) _show(l10n.statsFileSaved(saved));
    } catch (_) {
      if (mounted) _show(l10n.commonExportFailed, ok: false);
    }
  }

  void _options(StatsPen pen, StatsView view) {
    void pickAccount() => showPicker<String?>(
      context,
      title: l10n.commonAccount,
      selected: view.account,
      onPick: (id) =>
          _view.change((view) => view.copyWith(account: id, opened: null)),
      options: [
        PickOption(null, l10n.commonAllAccounts),
        for (final a in pen.f.budgetAccounts)
          PickOption(a.id, a.name, subtitle: accountType(a)),
      ],
    );
    final account = pen.f.budgetAccounts
        .where((a) => a.id == view.account)
        .firstOrNull;
    showPanel(
      context,
      (_) => _Options(
        rows: [
          if (view.question == Question.spending)
            (
              icon: PcIcons.accounts,
              label: l10n.commonAccount,
              value: account?.name ?? l10n.commonAllAccounts,
              onTap: pickAccount,
            ),
          if (view.question != null)
            (
              icon: view.tables ? PcIcons.reports : PcIcons.menu,
              label: view.tables ? l10n.statsAsCharts : l10n.statsAsTables,
              value: null,
              onTap: () =>
                  _view.change((view) => view.copyWith(tables: !view.tables)),
            ),
          (
            icon: PcIcons.download,
            label: l10n.statsExport,
            value: null,
            onTap: () => _export(pen, view.question),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(budgetDataProvider).value;
    final today = ref.watch(todayProvider);
    final view = ref.watch(statsViewProvider);
    if (data == null) return const SizedBox();
    final f = _figuresOf(data, today, view.period);
    final pen = StatsPen(
      f: f,
      view: view,
      colors: context.colors,
      desktop: widget.desktop,
      change: _view.change,
    );
    final question = view.question;
    final wide = widget.wide;
    final margin = !wide
        ? const EdgeInsets.fromLTRB(16, 4, 16, 24)
        : widget.desktop
        ? const EdgeInsets.fromLTRB(24, 20, 24, 28)
        : const EdgeInsets.fromLTRB(20, 16, 20, 28);
    final gap = wide ? 18.0 : 14.0;

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth - margin.horizontal;
        // Two columns only where a chart still has room in each.
        final two = wide && width >= 620;
        return SingleChildScrollView(
          key: PageStorageKey('stats-${question?.name}'),
          padding: margin,
          child: question == null
              ? CardRows(
                  width: width,
                  gap: gap,
                  columns: two ? 2 : 1,
                  cards: [
                    monthAnswer(pen, onTap: () => _view.open(Question.month)),
                    spendingAnswer(
                      pen,
                      onTap: () => _view.open(Question.spending),
                    ),
                    unusualAnswer(
                      pen,
                      onTap: () => _view.open(Question.unusual),
                    ),
                    worthAnswer(pen, onTap: () => _view.open(Question.worth)),
                  ],
                )
              : CardColumns(
                  cards: _cards(pen, question),
                  width: width,
                  gap: gap,
                  two: two,
                  tables: view.tables,
                ),
        );
      },
    );

    // The shell holds every back while this screen shows, and passes on
    // those it does not take: here, from a question to the four of them.
    return PopScope(
      canPop: question == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && question != null) _view.open(null);
      },
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, pen, view),
              Expanded(child: body),
            ],
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: wide ? 24 : 16,
            child: IgnorePointer(
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: peculeCurve,
                  child: _toast == null
                      ? const SizedBox.shrink()
                      : ToastPill(_toast!, key: ValueKey(_toast), ok: _toastOk),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, StatsPen pen, StatsView view) {
    final c = context.colors;
    final m = context.metrics;
    final question = view.question;
    final title = Semantics(
      header: true,
      child: Text(
        question == null
            ? l10n.commonStatistics
            : Stats.question(question, live: pen.f.live, single: pen.f.single),
        style: TextStyle(
          fontSize: question == null && !widget.desktop ? 20 : 17,
          height: 1.25,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    );
    PeriodBar period({bool expand = false}) => PeriodBar(
      period: view.period,
      now: Month.of(pen.f.now),
      first: _first!,
      onPick: _view.period,
      expand: expand,
    );
    final more = IconAction(
      icon: PcIcon(PcIcons.more, size: 22, stroke: 3, color: c.textSecondary),
      label: l10n.statsOptions,
      size: m.touch ? 44 : m.controlHeight,
      onTap: () => _options(pen, view),
    );
    final back = question == null
        ? null
        : IconAction(
            icon: PcIcon(PcIcons.back, size: 20, color: c.textSecondary),
            label: l10n.commonBack,
            size: m.touch ? 44 : m.controlHeight,
            onTap: () => _view.open(null),
          );
    if (!widget.wide) {
      return SafeArea(
        bottom: false,
        minimum: EdgeInsets.fromLTRB(back == null ? 16 : 6, 8, 6, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 4,
              children: [
                ?back,
                Expanded(child: title),
                more,
              ],
            ),
            Padding(
              padding: EdgeInsets.only(left: back == null ? 0 : 10, right: 10),
              child: period(expand: true),
            ),
          ],
        ),
      );
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: EdgeInsets.fromLTRB(back == null ? 24 : 12, 6, 16, 6),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        spacing: 8,
        children: [
          ?back,
          Expanded(child: title),
          period(),
          more,
        ],
      ),
    );
  }
}

typedef _Option = ({
  String icon,
  String label,
  String? value,
  VoidCallback onTap,
});

class _Options extends StatelessWidget {
  const _Options({required this.rows});

  final List<_Option> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(title: l10n.statsOptions),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in rows)
                Tappable(
                  onTap: () {
                    Navigator.of(context).pop();
                    row.onTap();
                  },
                  child: Container(
                    constraints: BoxConstraints(
                      minHeight: context.metrics.rowHeight,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      spacing: 12,
                      children: [
                        PcIcon(row.icon, color: c.textSecondary),
                        Expanded(
                          child: Text(
                            row.label,
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                        if (row.value case final value?)
                          Flexible(
                            child: Text(
                              value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
