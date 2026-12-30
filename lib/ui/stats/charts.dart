import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../theme/pecule_theme.dart';
import '../widgets.dart';

/// [color] blended into the muted surface, at [percent] of its strength.
Color softColor(PeculeColors c, Color color, num percent) =>
    Color.lerp(c.surfaceMuted, color, percent / 100)!;

/// Whichever of the darkest and the lightest ink reads best on [fill].
Color readableOn(Color fill, PeculeColors c) {
  double contrast(Color ink) {
    final a = fill.computeLuminance() + 0.05;
    final b = ink.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  return contrast(c.text) >= contrast(c.background) ? c.text : c.background;
}

/// A number of a chart: in the amount face, and hidden with the amounts.
class Figure extends StatelessWidget {
  const Figure(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    return Amount.text(text, style: base.amount);
  }
}

/// The width the widest of [texts] takes as a [Figure].
double widestFigure(
  BuildContext context,
  Iterable<String> texts,
  TextStyle style,
) {
  final base = DefaultTextStyle.of(context).style.merge(style).amount;
  final scaler = MediaQuery.textScalerOf(context);
  return texts.fold(0.0, (widest, text) {
    final painter = TextPainter(
      text: TextSpan(children: [amountSpan(text)], style: base),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return math.max(widest, width);
  });
}

/// One line of a chart's tooltip: a key, a value and what it is.
class TipRow {
  const TipRow(
    this.value,
    this.name, {
    this.color,
    this.dashed = false,
    this.box = false,
  });

  final String value;
  final String name;

  /// The key drawn before the value; none without a colour.
  final Color? color;

  /// A dashed line for the key, for an estimate.
  final bool dashed;

  /// A square for the key, for a bar.
  final bool box;
}

class ChartTip {
  const ChartTip(this.title, this.rows);

  final String title;
  final List<TipRow> rows;
}

/// A key of a legend or tooltip: a square for bars, a line for curves.
class LegendKey extends StatelessWidget {
  const LegendKey(
    this.color, {
    super.key,
    this.line = false,
    this.dashed = false,
  });

  final Color color;
  final bool line;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    if (!line) {
      return Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      );
    }
    return CustomPaint(
      size: const Size(16, 2),
      painter: _KeyPainter(color, dashed),
    );
  }
}

class _KeyPainter extends CustomPainter {
  const _KeyPainter(this.color, this.dashed);

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    if (!dashed) {
      canvas.drawLine(Offset(0, 1), Offset(size.width, 1), paint);
      return;
    }
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(
        Offset(x, 1),
        Offset(math.min(x + 3, size.width), 1),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_KeyPainter old) =>
      old.color != color || old.dashed != dashed;
}

class TipBox extends StatelessWidget {
  const TipBox(this.tip, {super.key});

  final ChartTip tip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.line),
          borderRadius: BorderRadius.circular(context.metrics.radius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F14201C),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
            BoxShadow(
              color: Color(0x1A14201C),
              blurRadius: 28,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(
              tip.title,
              style: TextStyle(fontSize: 11, color: c.textTertiary),
            ),
            for (final row in tip.rows)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  if (row.color != null)
                    LegendKey(row.color!, line: !row.box, dashed: row.dashed),
                  Figure(
                    row.value,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                  if (row.name.isNotEmpty)
                    Flexible(
                      child: Text(
                        row.name,
                        style: TextStyle(fontSize: 12, color: c.textSecondary),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Places [child] at the fraction [f] of [span]:
/// from its left edge near the start, from its right edge near the end,
/// centred in between, so that it never runs out of the plot. [near] is how
/// far from an end is near.
Widget _anchored(
  double f,
  double span,
  double offset, {
  double near = 0.22,
  double? top,
  double? bottom,
  required Widget child,
}) {
  if (f < near) {
    return Positioned(
      left: offset + f * span,
      top: top,
      bottom: bottom,
      child: child,
    );
  }
  if (f > 1 - near) {
    return Positioned(
      right: (1 - f) * span,
      top: top,
      bottom: bottom,
      child: child,
    );
  }
  return Positioned(
    left: offset + f * span,
    top: top,
    bottom: bottom,
    child: FractionalTranslation(
      translation: const Offset(-0.5, 0),
      child: child,
    ),
  );
}

typedef LinePoint = (int, double);

/// A point picked out on a line, with an optional label above it.
typedef LineMark = ({int i, double v, String? text, Color? color});

/// What a line chart draws over [n] positions, valued from [min] to [max].
class LineSpec {
  const LineSpec({
    required this.n,
    required this.max,
    required this.semantics,
    this.min = 0,
    this.solid = const [],
    this.dashed = const [],
    this.other = const [],
    this.low = const [],
    this.high = const [],
    this.zero = false,
    this.reference,
    this.ticks = const [],
    this.xs = const [],
    this.marks = const [],
    this.tip,
  });

  final int n;
  final double min;
  final double max;
  final String semantics;

  /// What happened, as a full line.
  final List<LinePoint> solid;

  /// What is expected, dashed.
  final List<LinePoint> dashed;

  /// What [dashed] is compared with, dashed too, in the colour of the others.
  final List<LinePoint> other;

  /// The range around [dashed], from [low] to [high].
  final List<LinePoint> low;
  final List<LinePoint> high;

  /// Draws where zero is, for values on both sides of it.
  final bool zero;
  final ({double value, String label})? reference;

  /// Grid lines, with their labels in a gutter on the left.
  final List<(double, String)> ticks;
  final List<(int, String)> xs;
  final List<LineMark> marks;

  /// What a position reads when pointed at; without it, the chart is a
  /// picture and leaves taps to what holds it.
  final ChartTip Function(int i)? tip;
}

const _gutter = 50.0;

class LineChart extends StatefulWidget {
  const LineChart({
    super.key,
    required this.spec,
    required this.width,
    required this.height,
  });

  final LineSpec spec;
  final double width;
  final double height;

  @override
  State<LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<LineChart> {
  int? _picked;
  final _focus = FocusNode();
  var _focused = false;

  /// A finger covers the chart and leaves it: what it read goes with it. A
  /// mouse still points at it once its button is up.
  var _finger = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  LineSpec get _spec => widget.spec;

  int get _index {
    final picked = _picked;
    return picked == null ? -1 : math.min(picked, _spec.n - 1);
  }

  double get _gut => _spec.ticks.isEmpty ? 0 : _gutter;

  double get _plotWidth => math.max(1, widget.width - _gut);

  double _x(int i) => _spec.n > 1 ? i / (_spec.n - 1) : 0;

  double _y(double v) {
    final span = _spec.max - _spec.min;
    return ((v - _spec.min) / (span == 0 ? 1 : span)).clamp(0, 1).toDouble();
  }

  /// Whether the line goes up from [i], where it starts or stops falling.
  bool _rises(int i) => [_spec.solid, _spec.dashed].any((line) {
    final at = line.indexWhere((p) => p.$1 == i);
    if (at < 0 || at + 1 == line.length) return false;
    final (_, v) = line[at];
    return line[at + 1].$2 > v && (at == 0 || line[at - 1].$2 > v);
  });

  void _pick(double dx) {
    if (_spec.n < 1) return;
    final f = (dx / _plotWidth).clamp(0, 1);
    final i = (f * (_spec.n - 1)).round();
    if (i != _picked) setState(() => _picked = i);
  }

  void _lift() {
    if (_finger) _leave();
  }

  void _leave() {
    if (_picked != null) setState(() => _picked = null);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowLeft => -1,
      _ => 0,
    };
    if (step == 0) return KeyEventResult.ignored;
    setState(
      () => _picked = _index < 0
          ? (step > 0 ? 0 : _spec.n - 1)
          : (_index + step).clamp(0, _spec.n - 1),
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final spec = _spec;
    final h = widget.height;
    final w = _plotWidth;
    final gut = _gut;
    final color = c.accent;
    final index = _index;
    final tip = spec.tip != null && index >= 0 ? spec.tip!(index) : null;
    final x = _x(math.max(0, index)) * w;
    final tickStyle = TextStyle(fontSize: 10.5, color: c.textTertiary);

    final plot = Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (value, label) in spec.ticks)
          Positioned(
            left: 0,
            right: 0,
            bottom: _y(value) * h,
            child: _Tick(label: label, style: tickStyle),
          ),
        if (spec.reference case final ref?)
          Positioned(
            left: gut,
            right: 0,
            bottom: _y(ref.value) * h,
            child: _DashedRule(color: c.textSecondary, label: ref.label),
          ),
        if (spec.zero)
          Positioned(
            left: gut,
            right: 0,
            top: h - _y(0) * h,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 2,
              children: [
                Container(height: 1, color: c.textTertiary),
                Figure(formatEuros(0), style: tickStyle),
              ],
            ),
          ),
        Positioned(
          left: gut,
          top: 0,
          width: w,
          height: h,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 500),
            builder: (context, fade, child) =>
                Opacity(opacity: fade, child: child),
            child: CustomPaint(
              painter: _LinePainter(
                spec: spec,
                color: color,
                otherColor: c.chartOther,
                x: _x,
                y: _y,
              ),
            ),
          ),
        ),
        if (tip != null)
          Positioned(
            left: gut + x,
            top: 0,
            bottom: 0,
            child: Container(width: 1, color: c.textTertiary),
          ),
        for (final m in spec.marks) ...[
          Positioned(
            left: gut + _x(m.i) * w - 5,
            bottom: _y(m.v) * h - 5,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: m.color ?? color,
                shape: BoxShape.circle,
                border: Border.all(color: c.surface, width: 2),
              ),
            ),
          ),
          // The tooltip of the same point says it already, over it.
          if (m.text != null && !(tip != null && m.i == index))
            _anchored(
              _x(m.i),
              w,
              gut,
              // The line would cross the label of a point it rises from.
              bottom: _y(m.v) * h + (_rises(m.i) ? -24 : 10),
              child: Amount.text(
                m.text!,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
            ),
        ],
        if (tip != null)
          Positioned(
            top: 0,
            left: x / w > 0.55 ? null : gut + x + 8,
            right: x / w > 0.55 ? w - x + 8 : null,
            child: TipBox(tip),
          ),
        // What is drawn above comes and goes with the point picked: without a
        // key this area would be rebuilt then, and drop the drag under way.
        Positioned(
          key: const ValueKey('pick'),
          left: gut,
          top: 0,
          width: w,
          height: h,
          child: Semantics(
            label: spec.semantics,
            child: spec.tip == null
                ? null
                : Focus(
                    focusNode: _focus,
                    onKeyEvent: _key,
                    onFocusChange: (on) => setState(() => _focused = on),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.precise,
                      onHover: (e) => _pick(e.localPosition.dx),
                      onExit: (_) => _leave(),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          _finger = d.kind != PointerDeviceKind.mouse;
                          _focus.requestFocus();
                          _pick(d.localPosition.dx);
                        },
                        onTapUp: (_) => _lift(),
                        onTapCancel: _lift,
                        onHorizontalDragStart: (d) {
                          _finger = d.kind != PointerDeviceKind.mouse;
                          _pick(d.localPosition.dx);
                        },
                        onHorizontalDragUpdate: (d) =>
                            _pick(d.localPosition.dx),
                        onHorizontalDragEnd: (_) => _lift(),
                        onHorizontalDragCancel: _lift,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border:
                                _focused &&
                                    FocusManager.instance.highlightMode ==
                                        FocusHighlightMode.traditional
                                ? Border.all(color: c.accent, width: 2)
                                : null,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );

    return SizedBox(
      width: widget.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: h, child: plot),
          if (spec.xs.isNotEmpty)
            SizedBox(
              height: 22,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (i, label) in spec.xs)
                    _anchored(
                      _x(i),
                      w,
                      gut,
                      near: 0.04,
                      top: 6,
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(fontSize: 11, color: c.textTertiary),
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

/// A grid line with its value just above its left end.
class _Tick extends StatelessWidget {
  const _Tick({required this.label, required this.style});

  final String label;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Figure(label, style: style),
        ),
        Container(height: 1, color: context.colors.chartGrid),
      ],
    );
  }
}

/// A dashed horizontal rule with a label sitting on its left end.
class _DashedRule extends StatelessWidget {
  const _DashedRule({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 1.5,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: CustomPaint(painter: _RulePainter(color))),
          Positioned(
            left: 0,
            bottom: 4,
            child: Container(
              color: c.surface,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Amount.text(
                label,
                style: TextStyle(fontSize: 11, color: c.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RulePainter extends CustomPainter {
  const _RulePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(math.min(x + 3, size.width), size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RulePainter old) => old.color != color;
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.spec,
    required this.color,
    required this.otherColor,
    required this.x,
    required this.y,
  });

  final LineSpec spec;
  final Color color;
  final Color otherColor;
  final double Function(int) x;
  final double Function(double) y;

  Offset _at(LinePoint p, Size size) =>
      Offset(x(p.$1) * size.width, (1 - y(p.$2)) * size.height);

  Path _path(List<LinePoint> points, Size size) {
    final path = Path();
    for (final (k, p) in points.indexed) {
      final o = _at(p, size);
      k == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    return path;
  }

  Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..color = color
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    if (spec.low.isNotEmpty && spec.high.isNotEmpty) {
      final band = _path(spec.high, size);
      for (final p in spec.low.reversed) {
        final o = _at(p, size);
        band.lineTo(o.dx, o.dy);
      }
      band.close();
      canvas.drawPath(band, Paint()..color = color.withValues(alpha: 0.14));
    }
    if (spec.solid.length > 1) {
      canvas.drawPath(_path(spec.solid, size), _stroke(color, 2));
    }
    for (final (points, color) in [
      (spec.other, otherColor),
      (spec.dashed, color),
    ]) {
      if (points.length < 2) continue;
      final paint = _stroke(color, 2)..strokeCap = StrokeCap.butt;
      for (final metric in _path(points, size).computeMetrics()) {
        for (var d = 0.0; d < metric.length; d += 10) {
          canvas.drawPath(
            metric.extractPath(d, math.min(d + 6, metric.length)),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => true;
}

/// One slot of a column chart: one bar, or two side by side.
class ColumnItem {
  const ColumnItem({
    required this.label,
    required this.a,
    required this.colorA,
    required this.semantics,
    this.b,
    this.colorB,
    this.tip,
  });

  final String label;
  final double a;
  final Color colorA;
  final double? b;
  final Color? colorB;

  final String semantics;
  final ChartTip? tip;
}

class ColumnSpec {
  const ColumnSpec({
    required this.items,
    required this.max,
    this.ticks = const [],
    this.current,
    this.reference,
  });

  final List<ColumnItem> items;
  final double max;
  final List<(double, String)> ticks;

  /// The slot that stands out: the month in progress.
  final int? current;

  /// A value the columns are compared with, as a dashed line over them.
  final double? reference;
}

class ColumnChart extends StatefulWidget {
  const ColumnChart({
    super.key,
    required this.spec,
    required this.width,
    required this.height,
  });

  final ColumnSpec spec;
  final double width;
  final double height;

  @override
  State<ColumnChart> createState() => _ColumnChartState();
}

class _ColumnChartState extends State<ColumnChart> {
  int? _picked;

  void _pick(int? i) {
    if (_picked != i) setState(() => _picked = i);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final spec = widget.spec;
    final n = spec.items.length;
    final gut = spec.ticks.isEmpty ? 0.0 : _gutter;
    final w = math.max(1.0, widget.width - gut);
    final h = widget.height;
    final plotRoom = h - MediaQuery.textScalerOf(context).scale(22);
    final slot = w / math.max(1, n);
    final selected = _picked ?? -1;
    final strong = _picked ?? spec.current ?? -1;
    final live = spec.items.any((item) => item.tip != null);
    final room = live ? _tipRoom : 0.0;
    final gap = math.min(2.0, slot * 0.1);
    // As many labels as fit side by side, counted from the last one.
    final widest = spec.items
        .map(
          (item) => (TextPainter(
            text: TextSpan(
              text: item.label,
              style: DefaultTextStyle.of(context).style.merge(_strongLabel),
            ),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
          )..layout()).width,
        )
        .fold(0.0, math.max);
    final every = math.max(1, ((widest + 6) / slot).ceil());
    double y(double v) =>
        (math.max(0, v) / (spec.max == 0 ? 1 : spec.max)) * plotRoom;
    final tickStyle = TextStyle(fontSize: 10.5, color: c.textTertiary);

    Widget bar(double v, Color color, int i, double width, double grow) =>
        Container(
          width: width,
          height: y(v) * grow,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        );

    final tipItem = selected >= 0 && selected < n ? spec.items[selected] : null;
    final tipTop = tipItem == null
        ? 0.0
        : y(math.max(tipItem.a, tipItem.b ?? 0));

    final plot = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 400),
      curve: peculeCurve,
      builder: (context, grow, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (value, label) in spec.ticks.where((t) => t.$1 > 0))
            Positioned(
              left: 0,
              right: 0,
              bottom: y(value),
              child: _Tick(label: label, style: tickStyle),
            ),
          for (final (i, item) in spec.items.indexed)
            Positioned(
              left: gut + i * slot,
              width: slot,
              top: 0,
              bottom: 0,
              child: Semantics(
                button: live,
                selected: live ? i == selected : null,
                label: item.semantics,
                excludeSemantics: true,
                child: MouseRegion(
                  onEnter: live ? (_) => _pick(i) : null,
                  onExit: live ? (_) => _pick(null) : null,
                  child: GestureDetector(
                    behavior: live
                        ? HitTestBehavior.opaque
                        : HitTestBehavior.translucent,
                    onTap: live ? () => _pick(i) : null,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          spacing: gap,
                          children: [
                            bar(
                              item.a,
                              item.colorA,
                              i,
                              math.min(
                                24,
                                slot * (item.b == null ? 0.7 : 0.42),
                              ),
                              grow,
                            ),
                            if (item.b != null)
                              bar(
                                item.b!,
                                item.colorB!,
                                i,
                                math.min(24, slot * 0.42),
                                grow,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (spec.reference case final reference?)
            Positioned(
              left: gut,
              right: 0,
              bottom: y(reference),
              height: 1.5,
              child: IgnorePointer(
                child: CustomPaint(painter: _RulePainter(c.textSecondary)),
              ),
            ),
          if (tipItem?.tip case final tip?)
            Positioned(
              left: gut,
              right: 0,
              top: -room,
              bottom: 0,
              child: CustomSingleChildLayout(
                delegate: _TipLayout(
                  x: selected < n / 3
                      ? selected * slot
                      : selected >= n - n / 3
                      ? (selected + 1) * slot
                      : (selected + 0.5) * slot,
                  align: selected < n / 3
                      ? -1
                      : selected >= n - n / 3
                      ? 1
                      : 0,
                  above: tipTop + 8,
                ),
                child: TipBox(tip),
              ),
            ),
        ],
      ),
    );

    return SizedBox(
      width: widget.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: room),
          Container(
            height: h,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.chartGrid)),
            ),
            child: plot,
          ),
          Padding(
            padding: EdgeInsets.only(left: gut, top: 6),
            child: ExcludeSemantics(
              child: SizedBox(
                height: MediaQuery.textScalerOf(context).scale(18),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final (i, item) in spec.items.indexed)
                      if ((n - 1 - i) % every == 0)
                        Positioned(
                          left: (i + 0.5) * slot - widest / 2 - 4,
                          width: widest + 8,
                          child: Text(
                            item.label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            softWrap: false,
                            style: i == strong
                                ? _strongLabel.copyWith(color: c.text)
                                : TextStyle(
                                    fontSize: 11.5,
                                    color: c.textTertiary,
                                  ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _tipRoom = 12.0;

const _strongLabel = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600);

/// Puts a tooltip [above] the bottom of its box, at [x]: by its left edge
/// for [align] -1, its right edge for 1, its middle for 0. A tooltip taller
/// than the room left above stops at the top of the box instead of
/// running out of it.
class _TipLayout extends SingleChildLayoutDelegate {
  const _TipLayout({required this.x, required this.align, required this.above});

  final double x;
  final int align;
  final double above;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final left = switch (align) {
      -1 => x,
      1 => x - child.width,
      _ => x - child.width / 2,
    };
    return Offset(
      left.clamp(0, math.max(0, size.width - child.width)).toDouble(),
      math.max(0, size.height - above - child.height),
    );
  }

  @override
  bool shouldRelayout(_TipLayout old) =>
      old.x != x || old.align != align || old.above != above;
}

/// How a category went month after month, small enough for a table: the last
/// point stands out.
class Sparkline extends StatelessWidget {
  const Sparkline(this.values, {super.key});

  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size(double.infinity, 22),
        painter: _SparkPainter(values, line: c.chartOther, dot: c.accent),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.values, {required this.line, required this.dot});

  final List<int> values;
  final Color line;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const r = 3.5;
    final top = values.fold(1, math.max);
    Offset at(int i) => Offset(
      r +
          (size.width - 2 * r) *
              (values.length < 2 ? 1 : i / (values.length - 1)),
      size.height - r - (size.height - 2 * r) * math.max(0, values[i]) / top,
    );
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = line
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(at(values.length - 1), r, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => true;
}
