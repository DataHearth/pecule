import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../budget/stats.dart' show niceTicks;
import '../../core/money.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../labels.dart';
import '../widgets.dart';
import 'charts.dart';
import 'stats_export.dart';
import 'stats_figures.dart';
import 'stats_view.dart';

/// What the cards are drawn from: the figures, and what the screen shows.
class StatsPen {
  const StatsPen({
    required this.f,
    required this.view,
    required this.colors,
    required this.desktop,
    required this.change,
  });

  final Figures f;
  final StatsView view;
  final PeculeColors colors;
  final bool desktop;
  final void Function(StatsView Function(StatsView view) edit) change;

  /// An amount of a list: whole euros on touch layouts, cents on a desktop.
  String money(int cents, {bool plus = false}) => desktop
      ? formatCents(cents, plus: plus)
      : '${plus && cents > 0 ? '+' : ''}${formatEuros(cents)}';

  Cell cell(int cents) => Cell.money(cents, desktop: desktop);
}

/// One cell of a card's table, with what an export writes for it.
class Cell {
  const Cell(this.text, {String? csv, this.figure = false}) : csv = csv ?? text;

  /// An amount: whole euros on touch layouts, cents on a desktop, always
  /// cents in an export.
  Cell.money(int cents, {required bool desktop})
    : text = desktop ? formatCents(cents) : formatEuros(cents),
      csv = csvCents(cents),
      figure = true;

  final String text;
  final String csv;

  /// Set in the amount face.
  final bool figure;
}

/// The figures of a card as a table: what the chart shows, for those who
/// read numbers better than shapes, and what an export writes.
class StatTable {
  const StatTable({
    required this.header,
    required this.rows,
    required this.widths,
    this.footer,
  });

  final List<String> header;
  final List<List<Cell>> rows;
  final List<Cell>? footer;

  /// Share of the width of each column; the first is left-aligned, the
  /// others right-aligned.
  final List<double> widths;

  CsvTable csv(String title) => (
    title: title,
    header: header,
    rows: [
      for (final row in [...rows, ?footer]) [for (final c in row) c.csv],
    ],
  );
}

/// One card: an answer, what shows it and the same figures as a table.
class StatCard {
  const StatCard({
    required this.id,
    required this.title,
    this.question,
    this.headline = false,
    this.tag,
    this.say = '',
    this.status,
    this.legend = const [],
    this.chart,
    this.table,
    this.foot,
    this.right = false,
    this.onTap,
  });

  final String id;
  final String title;

  /// Above [title], when it is the answer to it.
  final String? question;

  /// Sets [title] large: the answer a page is about.
  final bool headline;
  final String? tag;

  /// A sentence or two under the title.
  final String say;
  final ({String text, Color color, String icon})? status;

  /// Keys of the chart, hidden with it.
  final List<(Widget, String)> legend;
  final Widget Function(double width)? chart;

  /// What replaces the chart for those who read numbers better than shapes.
  final StatTable? table;

  /// Under the chart or the table, whichever shows.
  final Widget Function(double width)? foot;

  /// The column it goes in when there are two.
  final bool right;

  /// Makes a button of the whole card.
  final VoidCallback? onTap;
}

/// Whether [text] tells an amount or a share, which hides with the others.
bool _figures(String text) =>
    text.contains(moneyFormat.currency.symbol) || text.contains('%');

/// A sentence, hidden with the amounts when it tells one.
class StatText extends StatelessWidget {
  const StatText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => _figures(text)
      ? Amount.text(text, style: style, wrap: true)
      : Text(text, style: style);
}

/// The [cards] one under the other, or in two columns.
class CardColumns extends StatelessWidget {
  const CardColumns({
    super.key,
    required this.cards,
    required this.width,
    required this.gap,
    required this.two,
    required this.tables,
  });

  final List<StatCard> cards;
  final double width;
  final double gap;
  final bool two;
  final bool tables;

  @override
  Widget build(BuildContext context) {
    Widget column(Iterable<StatCard> cards, double width) => SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          for (final card in cards)
            StatCardView(
              key: ValueKey(card.id),
              card: card,
              width: width,
              table: tables,
            ),
        ],
      ),
    );
    if (!two || cards.every((card) => card.right == cards.first.right)) {
      return column(cards, width);
    }
    final half = (width - gap) / 2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: gap,
      children: [
        column(cards.where((card) => !card.right), half),
        column(cards.where((card) => card.right), half),
      ],
    );
  }
}

/// The [cards] in rows of [columns], each row as tall as its tallest card.
class CardRows extends StatelessWidget {
  const CardRows({
    super.key,
    required this.cards,
    required this.width,
    required this.gap,
    required this.columns,
  });

  final List<StatCard> cards;
  final double width;
  final double gap;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final each = (width - gap * (columns - 1)) / columns;
    Widget view(StatCard card) => SizedBox(
      width: each,
      child: StatCardView(card: card, width: each, table: false),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        for (var i = 0; i < cards.length; i += columns)
          columns == 1
              ? view(cards[i])
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap,
                    children: [
                      for (final card in cards.skip(i).take(columns))
                        view(card),
                    ],
                  ),
                ),
      ],
    );
  }
}

class StatCardView extends StatelessWidget {
  const StatCardView({
    super.key,
    required this.card,
    required this.width,
    required this.table,
  });

  final StatCard card;
  final double width;
  final bool table;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = context.metrics.radiusLarge;
    final inner = width - 34;
    final status = card.status;
    final shownTable = table ? card.table : null;
    final body = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              if (card.question case final question?)
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        question,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    PcIcon(PcIcons.chevR, size: 18, color: c.textTertiary),
                  ],
                ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: card.onTap == null,
                    child: StatText(
                      card.title,
                      style: card.headline
                          ? const TextStyle(
                              fontSize: 19,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                            )
                          : const TextStyle(
                              fontSize: 16,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                            ),
                    ),
                  ),
                  if (card.tag case final tag?)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.infoBackground,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: c.info,
                        ),
                      ),
                    ),
                ],
              ),
              if (card.say.isNotEmpty)
                StatText(
                  card.say,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: c.textSecondary,
                  ),
                ),
              if (status != null)
                Row(
                  spacing: 6,
                  children: [
                    PcIcon(status.icon, size: 16, color: status.color),
                    Expanded(
                      child: Text(
                        status.text,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: status.color,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (card.legend.isNotEmpty && shownTable == null)
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                for (final (key, label) in card.legend)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      key,
                      Flexible(
                        child: StatText(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          if (shownTable != null)
            TableView(shownTable, width: inner)
          else
            ?card.chart?.call(inner),
          ?card.foot?.call(inner),
        ],
      ),
    );
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: card.onTap == null
            ? body
            : Tappable(onTap: card.onTap, radius: radius, child: body),
      ),
    );
    return card.onTap == null
        ? Semantics(container: true, explicitChildNodes: true, child: box)
        : box;
  }
}

/// A name and its figure, over what explains it.
class FigureRow extends StatelessWidget {
  const FigureRow({
    super.key,
    required this.name,
    required this.figure,
    this.lead,
    this.sub,
    this.strong = false,
    this.dense = false,
  });

  final String name;
  final String figure;

  /// Before the name: the key of a colour.
  final Widget? lead;
  final String? sub;

  /// The total of what follows.
  final bool strong;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 5 : 7),
      child: Row(
        spacing: 9,
        children: [
          ?lead,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: strong ? 16 : 14,
                    fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (sub case final sub?)
                  StatText(
                    sub,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: c.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          Figure(
            figure,
            style: TextStyle(
              fontSize: strong ? 15 : 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// An assumption behind an estimate, between two buttons that change it.
class StepRow extends StatelessWidget {
  const StepRow({
    super.key,
    required this.label,
    required this.value,
    required this.what,
    required this.minus,
    required this.plus,
  });

  final String label;
  final String value;

  /// What the buttons change, read by screen readers.
  final String what;
  final VoidCallback minus;
  final VoidCallback plus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = context.metrics.touch ? 44.0 : 30.0;
    Widget step(String icon, String label, VoidCallback onTap) => Tappable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: c.line),
          borderRadius: BorderRadius.circular(context.metrics.radius),
        ),
        child: PcIcon(icon, size: 16),
      ),
    );
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 13, height: 1.4, color: c.textSecondary),
          ),
        ),
        step(PcIcons.minus, l10n.statsDecrease(what), minus),
        SizedBox(
          width: 74,
          child: Center(
            child: Figure(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        step(PcIcons.plus, l10n.statsIncrease(what), plus),
      ],
    );
  }
}

List<(double, String)> moneyTicks(int max) => [
  for (final v in niceTicks(max)) (v.toDouble(), formatEuros(v)),
];

/// Shares of a whole side by side; the widest say theirs.
class ShareBar extends StatelessWidget {
  const ShareBar(
    this.shares, {
    super.key,
    required this.width,
    this.labels = true,
  });

  final List<({Color color, double share})> shares;
  final double width;

  /// Writes on the widest what they are of the whole.
  final bool labels;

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
                child: !labels || room * s.share < 56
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

/// An amount to try, from nothing to [max], [step] by step.
class AmountSlider extends StatelessWidget {
  const AmountSlider({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.step,
    required this.onChanged,
    this.plus = false,
  });

  final String label;
  final int value;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  /// The amount comes on top of another.
  final bool plus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    String text(int cents) =>
        '${plus && cents > 0 ? '+' : ''}${formatEuros(cents)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 14)),
              ),
              Figure(
                text(value),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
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
          child: Semantics(
            label: label,
            child: Slider(
              value: value.toDouble(),
              max: max.toDouble(),
              divisions: max ~/ step,
              semanticFormatterCallback: (v) => text(v.round()),
              onChanged: (v) => onChanged((v / step).round() * step),
            ),
          ),
        ),
      ],
    );
  }
}

class LinkButton extends StatelessWidget {
  const LinkButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final children = [
      Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: c.accentText,
        ),
      ),
      PcIcon(icon, size: 16, color: c.accentText),
    ];
    return Tappable(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: context.metrics.controlHeight < 44 ? 30 : 44,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: children,
        ),
      ),
    );
  }
}

class TableView extends StatelessWidget {
  const TableView(this.table, {super.key, required this.width});

  final StatTable table;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rowHeight = context.metrics.rowHeight;
    final total = table.widths.fold(0.0, (a, b) => a + b);
    final columns = [for (final share in table.widths) width * share / total];
    double pad(int i) => columns[i] < 96 ? 6 : 12;
    Widget line(
      List<Widget> cells, {
      required double height,
      bool border = true,
    }) => Container(
      height: height,
      decoration: BoxDecoration(
        border: border ? Border(bottom: BorderSide(color: c.line)) : null,
      ),
      child: Row(
        children: [
          for (final (i, cell) in cells.indexed)
            SizedBox(
              width: columns[i],
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad(i)),
                child: Align(
                  alignment: i == 0
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: cell,
                ),
              ),
            ),
        ],
      ),
    );

    // What is too wide for its column on a narrow phone is set smaller
    // rather than cut.
    Widget fit(Widget child, int i) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: i == 0 ? Alignment.centerLeft : Alignment.centerRight,
      child: child,
    );

    final headStyle = DefaultTextStyle.of(context).style.merge(
      TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.77,
        color: c.textTertiary,
      ),
    );
    final scaler = MediaQuery.textScalerOf(context);
    // A heading goes on two lines between its words; only a word wider
    // than its column is set smaller.
    Widget head(String label, int i) {
      final upper = label.toUpperCase();
      final widest = upper
          .split(' ')
          .map(
            (word) => (TextPainter(
              text: TextSpan(text: word, style: headStyle),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
            )..layout()).width,
          )
          .fold(0.0, math.max);
      final text = Text(
        upper,
        maxLines: 2,
        textAlign: i == 0 ? TextAlign.left : TextAlign.right,
        style: headStyle,
      );
      return widest <= columns[i] - 2 * pad(i) ? text : fit(text, i);
    }

    Widget text(Cell cell, int i, {bool bold = false}) {
      final style = TextStyle(
        fontSize: 13.5,
        fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
      );
      if (cell.figure) return fit(Figure(cell.text, style: style), i);
      if (i > 0) return fit(Text(cell.text, style: style), i);
      return Text(
        cell.text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line([
          for (final (i, h) in table.header.indexed) head(h, i),
        ], height: 38),
        for (final row in table.rows)
          line([
            for (final (i, cell) in row.indexed) text(cell, i),
          ], height: rowHeight),
        if (table.footer case final footer?)
          line([
            for (final (i, cell) in footer.indexed) text(cell, i, bold: true),
          ], height: rowHeight),
      ],
    );
  }
}
