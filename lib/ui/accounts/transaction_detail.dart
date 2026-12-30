import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../budget/budget_math.dart';
import '../../budget/split.dart';
import '../../budget/transaction_facts.dart';
import '../../core/money.dart';
import '../../core/month.dart';
import '../../data/database.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../labels.dart';
import '../stats/charts.dart';
import '../stats/stats_cards.dart';
import '../transactions/form_parts.dart';
import '../transactions/split_view.dart';
import '../widgets.dart';
import 'account_widgets.dart';
import 'register_panels.dart';
import 'register_rows.dart';

/// Opens what there is to know of the transaction called [id]: full screen
/// on a phone, a dialog otherwise.
Future<void> showTransactionDetail(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  final c = context.colors;
  if (context.metrics.form == PeculeForm.phone) {
    // The route sits above the shell, whose theme carries the metrics.
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InheritedTheme.captureAll(
          context,
          Scaffold(
            backgroundColor: c.background,
            body: SafeArea(
              bottom: false,
              child: TransactionDetail(id, page: true),
            ),
          ),
        ),
      ),
    );
    return;
  }
  await showDialog<void>(
    context: context,
    barrierColor: c.scrim,
    builder: (dialog) => Dialog(
      backgroundColor: c.background,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(dialog.metrics.radiusLarge),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        child: TransactionDetail(id, page: false),
      ),
    ),
  );
}

/// One transaction: what it is, how it compares with those before it, and
/// what it weighs in its category. It closes when the transaction goes.
class TransactionDetail extends ConsumerStatefulWidget {
  const TransactionDetail(this.id, {super.key, required this.page});

  final String id;

  /// Fills the screen, rather than a dialog.
  final bool page;

  @override
  ConsumerState<TransactionDetail> createState() => _TransactionDetailState();
}

class _TransactionDetailState extends ConsumerState<TransactionDetail> {
  void _leave() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    // Something may still be open over it.
    route.isCurrent
        ? Navigator.of(context).pop()
        : Navigator.of(context).removeRoute(route);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = ref.watch(budgetDataProvider).value;
    final duplicate = data?.duplicates
        .where((d) => d.bank.id == widget.id)
        .firstOrNull;
    final t =
        duplicate?.bank ??
        data?.transactions
            .where((t) => t.id == widget.id && !t.deleted)
            .firstOrNull;
    if (data == null || t == null) {
      if (data != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
      }
      return const SizedBox.shrink();
    }
    final actions = RegisterActions(context, ref, data);
    final account = data.accounts.where((a) => a.id == t.accountId).firstOrNull;
    final line = RegisterLine(
      t: t,
      category: registerCategory(data, t),
      duplicateOf: duplicate?.entered,
      byRule: filedByRule(data, t),
    );
    void edit() => actions.open(t);
    final facts = [
      t.pending
          ? l10n.commonToReview
          : t.reconciled
          ? l10n.registerIsReconciled
          : t.cleared
          ? l10n.commonCleared
          : l10n.registerIsUncleared,
      t.bankLabel.isEmpty ? l10n.registerByHand : l10n.registerFromBank,
    ];
    final header = Row(
      spacing: 2,
      children: [
        if (widget.page)
          IconAction(
            icon: const PcIcon(PcIcons.back, size: 24),
            label: l10n.commonBack,
            onTap: _leave,
          )
        else
          const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 1,
            children: [
              Row(
                spacing: 8,
                children: [
                  Flexible(
                    child: Semantics(
                      header: true,
                      child: Text(
                        line.payee,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ),
                  if (t.flag != null) FlagDot(t.flag),
                ],
              ),
              if (t.date case final date?)
                Text(
                  longDate(parseDay(date)),
                  style: TextStyle(fontSize: 12, color: c.textTertiary),
                ),
            ],
          ),
        ),
        IconAction(
          icon: const PcIcon(PcIcons.edit),
          label: l10n.commonEdit,
          onTap: edit,
        ),
        IconAction(
          icon: const PcIcon(PcIcons.more, stroke: 2.6),
          label: l10n.registerActions(line.payee),
          onTap: () => showLineMenu(context, line, actions),
        ),
        if (!widget.page)
          IconAction(
            icon: const PcIcon(PcIcons.x),
            label: l10n.commonClose,
            onTap: _leave,
          ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 12, 8, 0), child: header),
        Flexible(
          child: ListView(
            shrinkWrap: !widget.page,
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Amount(
                    t.amount,
                    plus: true,
                    style: TextStyle(
                      fontSize: 34,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: t.amount > 0 ? c.ok : c.text,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                facts.join(' · '),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: t.pending ? c.warn : c.textSecondary,
                ),
              ),
              if (line.asks) ...[
                const SizedBox(height: 6),
                Center(
                  child: ReviewActions(line: line, actions: actions),
                ),
              ],
              const SizedBox(height: 16),
              FormCard(
                children: [
                  FieldRow(
                    icon: PcIcons.accounts,
                    label: l10n.commonAccount,
                    value: account?.name,
                    placeholder: '—',
                    onTap: edit,
                  ),
                  if (line.category.isNotEmpty)
                    FieldRow(
                      icon: PcIcons.tag,
                      label: l10n.commonCategory,
                      value: line.unfiled ? null : line.category,
                      placeholder: l10n.commonNoCategory,
                      // The shares of a split, and the other side of a
                      // transfer, are the form's.
                      onTap: t.isSplit || t.transferId != null
                          ? edit
                          : () => actions.categorize(t),
                    ),
                  FieldRow(
                    icon: PcIcons.note,
                    label: l10n.commonNote,
                    value: t.memo.isEmpty ? null : t.memo,
                    placeholder: l10n.detailAddNote,
                    onTap: edit,
                  ),
                  if (t.bankLabel.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(
                            l10n.commonBankLabel,
                            style: TextStyle(
                              fontSize: 12,
                              color: c.textTertiary,
                            ),
                          ),
                          Text(
                            t.bankLabel,
                            style: TextStyle(
                              fontFamily: peculeMonoFontFamily,
                              fontSize: 12,
                              height: 1.4,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (t.isSplit)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                      child: SplitDetail(t: t, data: data),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TransactionCards(t, data: data),
            ],
          ),
        ),
      ],
    );
  }
}

/// How a transaction compares with those of the same payee, and what it
/// weighs in its categories. Empty when there is nothing to say.
class TransactionCards extends StatelessWidget {
  const TransactionCards(this.t, {super.key, required this.data});

  final TransactionRow t;
  final BudgetData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final habit = payeeHabit(data, t);
    final cards = [
      if (habit != null) _habit(c, habit),
      for (final weight in categoryWeights(data, t)) _weight(c, weight),
    ];
    return LayoutBuilder(
      builder: (context, box) => CardColumns(
        cards: cards,
        width: box.maxWidth,
        gap: 14,
        two: false,
        tables: false,
      ),
    );
  }

  StatCard _habit(PeculeColors c, PayeeHabit h) {
    final usual = h.usual;
    final top = [
      for (final v in h.visits) v.amount,
      ?usual,
    ].reduce((a, b) => a > b ? a : b);
    return StatCard(
      id: 'habit',
      title: h.first
          ? l10n.detailFirst
          : h.habit == null
          ? l10n.detailSecond
          : l10n.detailHabit(h.habit!.name),
      say: h.first
          ? ''
          : l10n.detailYear(h.yearCount, formatEuros(h.yearTotal)),
      legend: [
        if (usual != null)
          (
            LegendKey(c.textSecondary, line: true, dashed: true),
            l10n.detailUsual(h.visits.length - 1, formatEuros(usual)),
          ),
      ],
      chart: h.first
          ? null
          : (width) => ColumnChart(
              width: width,
              height: 110,
              spec: ColumnSpec(
                max: top * 1.05,
                current: h.visits.length - 1,
                reference: usual?.toDouble(),
                items: [
                  for (final v in h.visits)
                    ColumnItem(
                      label: dayMonth(v.date),
                      a: v.amount.toDouble(),
                      colorA: v.id == t.id
                          ? c.accent
                          : softColor(c, c.accent, 45),
                      semantics: l10n.detailVisitAria(
                        longDate(v.date),
                        formatCents(v.amount),
                      ),
                      tip: ChartTip(longDate(v.date), [
                        TipRow(formatCents(v.amount), ''),
                      ]),
                    ),
                ],
              ),
            ),
    );
  }

  StatCard _weight(PeculeColors c, CategoryWeight w) {
    final soft = softColor(c, c.accent, 45);
    final whole = w.spent + w.left;
    final available = w.line.available;
    final over = w.line.status == CategoryStatus.over;
    return StatCard(
      id: 'weight-${w.line.category.id}',
      title: l10n.detailCategoryIn(w.line.category.name, monthYear(w.month)),
      status: over
          ? (
              text: statusLabel(CategoryStatus.over),
              color: c.bad,
              icon: PcIcons.warn,
            )
          : null,
      say: [
        w.others == 0
            ? l10n.detailAlone(formatEuros(w.spent))
            : l10n.detailWeight(
                percent0(w.percent.toDouble()),
                formatEuros(w.spent),
              ),
        available < 0
            ? l10n.detailShort(formatEuros(-available))
            : available == 0
            ? l10n.detailNoneLeft
            : l10n.detailLeft(formatEuros(available)),
      ].join(' '),
      legend: [
        (LegendKey(c.accent), l10n.detailThis),
        if (w.others > 0) (LegendKey(soft), l10n.detailOthers),
        if (w.left > 0) (LegendKey(c.surfaceMuted), l10n.detailRest),
      ],
      chart: (width) => ShareBar(
        [
          (color: c.accent, share: w.amount / whole),
          if (w.others > 0) (color: soft, share: w.others / whole),
          if (w.left > 0) (color: c.surfaceMuted, share: w.left / whole),
        ],
        width: width,
        labels: false,
      ),
    );
  }
}
