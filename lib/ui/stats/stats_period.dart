import 'package:material_ui/material_ui.dart';

import '../../budget/period.dart';
import '../../core/month.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../labels.dart';
import '../panel.dart';
import '../widgets.dart';

/// The period the statistics are about, between two arrows to the ones next
/// to it. A tap on it lists the others.
class PeriodBar extends StatelessWidget {
  const PeriodBar({
    super.key,
    required this.period,
    required this.now,
    required this.first,
    required this.onPick,
    this.expand = false,
  });

  final StatsPeriod period;

  /// The month in progress, and the first one the budget has data for.
  final Month now;
  final Month first;
  final ValueChanged<StatsPeriod> onPick;

  /// Takes the whole width.
  final bool expand;

  Future<void> _choose(BuildContext context) async {
    PeriodKind? picked;
    await showPicker<PeriodKind>(
      context,
      title: l10n.commonPeriod,
      selected: period.kind,
      onPick: (kind) => picked = kind,
      options: [
        for (final kind in PeriodKind.values)
          PickOption(
            kind,
            Stats.periodKind(kind),
            subtitle: kind == PeriodKind.custom
                ? (period.kind == kind
                      ? Stats.range(period.months(now, first))
                      : null)
                : Stats.range(StatsPeriod(kind).months(now, first)),
          ),
      ],
    );
    final kind = picked;
    if (kind == null) return;
    if (kind != PeriodKind.custom) return onPick(StatsPeriod(kind));
    if (!context.mounted) return;
    final range = await showPanel<MonthRange>(
      context,
      (_) => _RangePanel(
        now: now,
        first: first,
        initial: period.months(now, first),
      ),
    );
    if (range != null) onPick(StatsPeriod.custom(range));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = context.metrics;
    final height = m.touch ? 44.0 : m.controlHeight;
    final text = Stats.range(period.months(now, first));
    Widget arrow(String icon, String label, int step) {
      final to = period.moved(step, now, first);
      return IconAction(
        icon: PcIcon(
          icon,
          size: 18,
          color: to == null ? c.line : c.textSecondary,
        ),
        label: label,
        size: height,
        onTap: to == null ? null : () => onPick(to),
      );
    }

    final name = Tappable(
      onTap: () => _choose(context),
      semanticLabel: l10n.commonLabelValue(l10n.commonPeriod, text),
      child: ExcludeSemantics(
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              PcIcon(PcIcons.chevD, size: 16, color: c.textTertiary),
            ],
          ),
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(m.radius),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          arrow(PcIcons.chevL, l10n.statsPreviousPeriod, -1),
          expand ? Expanded(child: name) : name,
          arrow(PcIcons.chevR, l10n.statsNextPeriod, 1),
        ],
      ),
    );
  }
}

/// A year of months at a time, where the first and the last of a period are
/// tapped.
class _RangePanel extends StatefulWidget {
  const _RangePanel({
    required this.now,
    required this.first,
    required this.initial,
  });

  final Month now;
  final Month first;
  final MonthRange initial;

  @override
  State<_RangePanel> createState() => _RangePanelState();
}

class _RangePanelState extends State<_RangePanel> {
  late var _from = widget.initial.from;
  late var _to = widget.initial.to;
  late var _year = widget.initial.to.year;

  /// The first month is tapped, the last one not yet.
  var _half = false;

  void _tap(Month month) => setState(() {
    if (!_half) {
      _from = _to = month;
    } else if (month.compareTo(_from) < 0) {
      _from = month;
    } else {
      _to = month;
    }
    _half = !_half;
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = context.metrics;
    final range = MonthRange(_from, _to);

    Widget year(String icon, String label, int step, bool can) => IconAction(
      icon: PcIcon(icon, size: 18, color: can ? c.textSecondary : c.line),
      label: label,
      onTap: can ? () => setState(() => _year += step) : null,
    );

    Widget cell(Month month) {
      final can =
          month.compareTo(widget.first) >= 0 &&
          month.compareTo(widget.now) <= 0;
      final end = month == _from || month == _to;
      final within = month.compareTo(_from) >= 0 && month.compareTo(_to) <= 0;
      return Expanded(
        child: Tappable(
          onTap: can ? () => _tap(month) : null,
          selected: within,
          semanticLabel: monthTitle(month),
          child: ExcludeSemantics(
            child: Container(
              constraints: BoxConstraints(minHeight: m.touch ? 48 : 40),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: end
                    ? c.accent
                    : within
                    ? c.accentSoft
                    : null,
                borderRadius: BorderRadius.circular(m.radius),
              ),
              child: Text(
                monthAxis(month),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: within ? FontWeight.w600 : FontWeight.w400,
                  color: end
                      ? c.onAccent
                      : within
                      ? c.accentText
                      : can
                      ? c.text
                      : c.textTertiary.withValues(alpha: 0.5),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(title: l10n.statsPickRange),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Text(
                  _half
                      ? l10n.statsPickLast(monthYear(_from))
                      : l10n.statsPickFirst,
                  style: TextStyle(fontSize: 13.5, color: c.textSecondary),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    year(
                      PcIcons.chevL,
                      l10n.statsPreviousYear,
                      -1,
                      _year > widget.first.year,
                    ),
                    SizedBox(
                      width: 72,
                      child: Text(
                        '$_year',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    year(
                      PcIcons.chevR,
                      l10n.statsNextYear,
                      1,
                      _year < widget.now.year,
                    ),
                  ],
                ),
                for (var row = 0; row < 4; row++)
                  Row(
                    spacing: 6,
                    children: [
                      for (var i = 1; i <= 3; i++)
                        cell(Month(_year, row * 3 + i)),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: PrimaryButton(
            label: l10n.statsShowPeriod(
              range.single ? monthYear(_from) : Stats.range(range),
            ),
            onTap: () => Navigator.of(context).pop(range),
          ),
        ),
      ],
    );
  }
}
