import 'dart:ui' as ui show Image, PictureRecorder;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show PaintingContextCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../budget/budget_math.dart';
import '../core/money.dart';
import '../l10n/l10n.dart';
import '../theme/pecule_theme.dart';
import 'icons.dart';

const peculeCurve = Cubic(0.2, 0.8, 0.2, 1);

/// How the keypad of the budget comes up or goes down, and the navigation the
/// other way: the two share the bottom of the screen, so they move as one.
const dockDuration = Duration(milliseconds: 320);
const dockCurve = Curves.fastOutSlowIn;

/// How a [Fold] opens and closes. [peculeCurve] would not do: it covers most of
/// the height in the first frames, the very ones a phone drops as it builds
/// what unfolds, which then seems to appear at once.
const foldDuration = Duration(milliseconds: 300);
const foldCurve = Curves.fastOutSlowIn;

/// An amount of money: mono, tabular, and blurred while amounts are hidden.
class Amount extends ConsumerWidget {
  const Amount(this.cents, {super.key, this.style, this.plus = false})
    : text = null,
      wrap = false;

  /// A sentence that contains amounts: hidden with them, but set in the
  /// surrounding font. On one line unless it may [wrap].
  const Amount.text(
    String this.text, {
    super.key,
    this.style,
    this.wrap = false,
  }) : cents = 0,
       plus = false;

  final int cents;
  final String? text;
  final TextStyle? style;
  final bool plus;
  final bool wrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final base = DefaultTextStyle.of(context).style.merge(style);
    final label = Text.rich(
      amountSpan(text ?? formatCents(cents, plus: plus)),
      style: text == null ? base.amount : base,
      maxLines: wrap ? null : 1,
      softWrap: wrap,
    );
    return _Blur(
      on: hidden,
      child: ExcludeSemantics(excluding: hidden, child: label),
    );
  }
}

/// Its child, blurred while [on]. Between both it fades from one picture to the
/// other, each drawn once: a screen holds dozens of amounts, and a phone drops
/// frames when it blurs them all again for each one.
class _Blur extends StatefulWidget {
  const _Blur({required this.on, required this.child});

  static const sigma = 7.0;

  final bool on;
  final Widget child;

  @override
  State<_Blur> createState() => _BlurState();
}

class _BlurState extends State<_Blur> with SingleTickerProviderStateMixin {
  final _snapshot = SnapshotController();
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: widget.on ? 1 : 0,
  )..addStatusListener(_onStatus);
  late final _painter = _BlurPainter(_fade);

  void _onStatus(AnimationStatus status) {
    if (status.isAnimating) return;
    setState(() => _snapshot.allowSnapshotting = false);
  }

  @override
  void didUpdateWidget(_Blur old) {
    super.didUpdateWidget(old);
    if (widget.on != old.on) {
      _snapshot.allowSnapshotting = true;
      widget.on ? _fade.forward() : _fade.reverse();
    } else if (_snapshot.allowSnapshotting) {
      _snapshot.clear();
    }
  }

  @override
  void dispose() {
    _painter.dispose();
    _fade.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _snapshot,
    painter: _painter,
    child: ImageFiltered(
      enabled: widget.on && !_snapshot.allowSnapshotting,
      imageFilter: ImageFilter.blur(sigmaX: _Blur.sigma, sigmaY: _Blur.sigma),
      child: widget.child,
    ),
  );
}

class _BlurPainter extends SnapshotPainter {
  _BlurPainter(this.fade) {
    fade.addListener(notifyListeners);
  }

  final Animation<double> fade;

  /// How far the blur reaches out of what it covers.
  static const _reach = _Blur.sigma * 3;

  ui.Image? _sharp;
  ui.Image? _blurred;

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    if (!identical(image, _sharp)) {
      _blurred?.dispose();
      _blurred = _blur(image, size);
      _sharp = image;
    }
    final blur = foldCurve.transform(fade.value);
    final area = offset & size;
    final spread = area.inflate(_reach);
    _draw(context.canvas, image, _whole(image), area, 1 - blur);
    _draw(context.canvas, _blurred!, Offset.zero & spread.size, spread, blur);
  }

  /// One pixel a point is enough for what is blurred.
  static ui.Image _blur(ui.Image image, Size size) {
    final recorder = ui.PictureRecorder();
    // Blurred as a layer: on its own, the image would smear its edge pixels.
    Canvas(recorder)
      ..saveLayer(
        null,
        Paint()
          ..imageFilter = ImageFilter.blur(
            sigmaX: _Blur.sigma,
            sigmaY: _Blur.sigma,
          ),
      )
      ..drawImageRect(
        image,
        _whole(image),
        const Offset(_reach, _reach) & size,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
    final picture = recorder.endRecording();
    final blurred = picture.toImageSync(
      (size.width + 2 * _reach).ceil(),
      (size.height + 2 * _reach).ceil(),
    );
    picture.dispose();
    return blurred;
  }

  static Rect _whole(ui.Image image) =>
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble());

  static void _draw(
    Canvas canvas,
    ui.Image image,
    Rect from,
    Rect to,
    double opacity,
  ) => canvas.drawImageRect(
    image,
    from,
    to,
    Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, opacity),
  );

  @override
  bool shouldRepaint(_BlurPainter old) => old.fade != fade;

  @override
  void dispose() {
    fade.removeListener(notifyListeners);
    _blurred?.dispose();
    super.dispose();
  }
}

/// The label of a line as the bank wrote it, in the mono face.
class BankLabelText extends StatelessWidget {
  const BankLabelText(this.text, {super.key, required this.size});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontFamily: peculeMonoFontFamily,
      fontSize: size,
      color: context.colors.textTertiary,
    ),
  );
}

/// Whether the bank's [label] says more than [payee]: a line keeps its label
/// as its payee until the user renames it, and the label would then repeat it.
bool labelBeside(String label, String payee) =>
    label.trim().isNotEmpty && label.trim() != payee;

final _moneySpaces = RegExp('[\u00A0\u202F]+');

/// [text], an amount or a sentence holding amounts, with its money spaces
/// (the narrow one between thousands, the one before the currency) in the
/// text font. Every glyph of the monospace font of amounts is as wide as a
/// digit, so they would open a gap a digit wide; set in the text font, they
/// keep the width they have everywhere else. Elsewhere, a no-op.
InlineSpan amountSpan(String text, {TextStyle? style}) {
  if (!text.contains(_moneySpaces)) return TextSpan(text: text, style: style);
  const spaces = TextStyle(fontFamily: peculeFontFamily);
  final children = <InlineSpan>[];
  var at = 0;
  for (final m in _moneySpaces.allMatches(text)) {
    if (m.start > at) children.add(TextSpan(text: text.substring(at, m.start)));
    children.add(TextSpan(text: m[0], style: spaces));
    at = m.end;
  }
  if (at < text.length) children.add(TextSpan(text: text.substring(at)));
  return TextSpan(style: style, children: children);
}

/// Foreground and background of a category status.
(Color, Color) statusColors(PeculeColors c, CategoryStatus status) {
  return switch (status) {
    CategoryStatus.over => (c.bad, c.badBackground),
    CategoryStatus.under => (c.warn, c.warnBackground),
    CategoryStatus.onTrack ||
    CategoryStatus.funded ||
    CategoryStatus.paused ||
    CategoryStatus.available => (c.ok, c.okBackground),
    CategoryStatus.spent ||
    CategoryStatus.empty => (c.textTertiary, c.surfaceMuted),
    CategoryStatus.card => (c.info, c.infoBackground),
  };
}

Color meterColor(PeculeColors c, CategoryStatus status) {
  return switch (status) {
    CategoryStatus.under => c.warn,
    CategoryStatus.card => c.info,
    _ => c.accent,
  };
}

Color hintColor(PeculeColors c, CategoryStatus status) {
  return switch (status) {
    CategoryStatus.over => c.bad,
    CategoryStatus.under => c.warn,
    _ => c.textTertiary,
  };
}

/// The available amount of a category, on the colour of its state. Nothing
/// left, with nothing to do about it, gets no background.
class AvailableTag extends StatelessWidget {
  const AvailableTag(
    this.line, {
    super.key,
    this.fontSize = 15,
    this.height = 28,
  });

  /// On each side of the amount.
  static const padding = 8.0;

  final CategoryBudget line;
  final double fontSize;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final status = line.status;
    final (fg, bg) = statusColors(c, status);
    final filled =
        line.available > 0 ||
        status == CategoryStatus.over ||
        status == CategoryStatus.under ||
        status == CategoryStatus.card;
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: padding),
      decoration: BoxDecoration(
        color: filled ? bg : null,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Center(
        widthFactor: 1,
        child: Amount(
          line.available,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: filled ? fg : c.textTertiary,
          ),
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, this.status, {super.key});

  final String label;
  final CategoryStatus status;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = statusColors(context.colors, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}

/// How much of its goal a category was given: what was spent of it, striped,
/// then what is left or, in red, what went beyond. It is cut in as many parts as
/// goals it was given.
class CategoryMeter extends StatelessWidget {
  const CategoryMeter(this.line, {super.key, this.height = 6});

  final CategoryBudget line;
  final double height;

  @override
  Widget build(BuildContext context) => Meter(
    percent: line.percent,
    spent: line.spentPercent,
    cuts: line.goalCuts,
    color: meterColor(context.colors, line.status),
    rest: line.status == CategoryStatus.over ? context.colors.bad : null,
    height: height,
  );
}

class Meter extends StatelessWidget {
  const Meter({
    super.key,
    required this.percent,
    required this.color,
    this.spent = 0,
    this.cuts = const [],
    this.rest,
    this.height = 4,
  });

  final int percent;

  /// The part of [percent] drawn in stripes, from the start.
  final int spent;

  /// Where it is cut in parts, 0 to 100.
  final List<int> cuts;
  final Color color;

  /// For what follows [spent], [color] when null.
  final Color? rest;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: ColoredBox(
        color: context.colors.surfaceMuted,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            children: [
              _grown(
                percent,
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: rest ?? color,
                    borderRadius: BorderRadius.circular(height / 2),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
              if (spent > 0)
                _grown(
                  spent,
                  CustomPaint(
                    // Square where it meets what is left.
                    painter: _Stripes(
                      color,
                      // Close to the surface, for the stripes to stand out.
                      Color.lerp(color, context.colors.surface, 0.75)!,
                      rounded: spent == percent,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              if (cuts.isNotEmpty)
                CustomPaint(
                  painter: _Cuts(cuts, context.colors.surface),
                  child: const SizedBox.expand(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grown(int percent, Widget child) => TweenAnimationBuilder<double>(
    tween: Tween(end: percent / 100),
    duration: const Duration(milliseconds: 450),
    curve: peculeCurve,
    builder: (context, fill, child) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: fill.clamp(0, 1),
      child: child,
    ),
    child: child,
  );
}

/// Cuts a [Meter] at [percents], down to the [surface] it lies on.
class _Cuts extends CustomPainter {
  const _Cuts(this.percents, this.surface);

  final List<int> percents;
  final Color surface;

  /// Wider than the space between two stripes, or it would pass for one.
  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    for (final percent in percents) {
      canvas.drawRect(
        Rect.fromLTWH(
          size.width * percent / 100 - _gap / 2,
          0,
          _gap,
          size.height,
        ),
        Paint()..color = surface,
      );
    }
  }

  @override
  bool shouldRepaint(_Cuts old) =>
      !listEquals(old.percents, percents) || old.surface != surface;
}

/// Slanted stripes of [color] over [under].
class _Stripes extends CustomPainter {
  const _Stripes(this.color, this.under, {required this.rounded});

  final Color color;
  final Color under;

  /// Whether the end is as round as the one of a [Meter].
  final bool rounded;

  /// From one stripe to the next.
  static const _step = 8.0;

  /// Of a stripe, along the bar.
  static const _width = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = Offset.zero & size;
    final end = Radius.circular(rounded ? size.height / 2 : 0);
    final stripes = Path();
    for (var x = -size.height; x < size.width; x += _step) {
      stripes.addPolygon([
        Offset(x, size.height),
        Offset(x + size.height, 0),
        Offset(x + size.height + _width, 0),
        Offset(x + _width, size.height),
      ], true);
    }
    canvas
      ..clipRRect(
        RRect.fromRectAndCorners(bar, topRight: end, bottomRight: end),
      )
      ..drawRect(bar, Paint()..color = under)
      ..drawPath(stripes, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Stripes old) =>
      old.color != color || old.under != under || old.rounded != rounded;
}

/// Small caps label above a block.
class CapsLabel extends StatelessWidget {
  const CapsLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.77,
        color: color ?? context.colors.textTertiary,
      ),
    );
  }
}

/// A tappable area with the design's hover and focus feedback.
class Tappable extends StatelessWidget {
  const Tappable({
    super.key,
    required this.onTap,
    required this.child,
    this.onLongPress,
    this.radius,
    this.semanticLabel,
    this.selected,
    this.hover = true,
  });

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;
  final double? radius;
  final String? semanticLabel;
  final bool? selected;

  /// Lights up under a mouse.
  final bool hover;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: semanticLabel,
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(radius ?? context.metrics.radius),
          hoverColor: hover
              ? c.surfaceMuted.withValues(alpha: 0.6)
              : Colors.transparent,
          splashColor: c.surfaceMuted,
          highlightColor: mouseDriven
              ? null
              : c.surfaceMuted.withValues(alpha: 0.6),
          focusColor: c.accentSoft,
          child: child,
        ),
      ),
    );
  }
}

class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 44,
    this.selected,
  });

  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Tappable(
        onTap: onTap,
        semanticLabel: label,
        selected: selected,
        child: SizedBox.square(
          dimension: size,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: context.colors.textSecondary),
            child: Center(child: icon),
          ),
        ),
      ),
    );
  }
}

/// Shows its child folded or unfolded, animating the height between both.
class Fold extends StatelessWidget {
  const Fold({super.key, required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: open ? 1 : 0),
      duration: foldDuration,
      curve: foldCurve,
      builder: (context, factor, child) => factor == 0
          ? const SizedBox(width: double.infinity)
          : ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: factor,
                child: child,
              ),
            ),
      // A folded body must be out of reach of the keyboard and of screen
      // readers, not just invisible.
      child: ExcludeFocus(
        excluding: !open,
        child: ExcludeSemantics(excluding: !open, child: child),
      ),
    );
  }
}

/// How many things wait behind a navigation entry. [soft] sits in a row;
/// otherwise it is drawn solid, to stand out over the corner of an icon.
class CountBadge extends StatelessWidget {
  const CountBadge(
    this.count, {
    super.key,
    this.soft = false,
    this.semanticLabel,
  });

  final int count;
  final bool soft;

  /// Read in place of the bare number. Without it the badge is silent, for
  /// when the entry it sits on already says the count.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = soft ? 20.0 : 18.0;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        height: size,
        constraints: BoxConstraints(minWidth: size),
        padding: EdgeInsets.symmetric(horizontal: soft ? 6 : 5),
        decoration: BoxDecoration(
          color: soft ? c.warnBackground : c.warn,
          borderRadius: BorderRadius.circular(size / 2),
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            '$count',
            style: TextStyle(
              fontSize: soft ? 11.5 : 11,
              height: 1,
              fontWeight: soft ? FontWeight.w600 : FontWeight.w700,
              color: soft ? c.warn : c.surface,
            ),
          ),
        ),
      ),
    );
  }
}

class PendingScreen extends StatelessWidget {
  const PendingScreen(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(
              l10n.commonNotYet,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short confirmation over the bottom of a screen: what was just done.
class ToastPill extends StatelessWidget {
  const ToastPill(this.text, {super.key, this.ok = true});

  final String text;

  /// A check; otherwise a warning.
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: c.text,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33142019),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            PcIcon(
              ok ? PcIcons.check : PcIcons.warn,
              size: 16,
              color: c.background,
            ),
            Flexible(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: c.background,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
