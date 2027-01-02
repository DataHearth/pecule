import 'package:material_ui/material_ui.dart';

import '../../core/calc.dart';
import '../../core/money.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../widgets.dart';

/// The keypad every amount is typed on, from its cents: digits, erase, plus,
/// minus and equals to calculate, a cross that drops what was typed and a tick
/// that keeps it. See [AmountTape].
class AmountKeypad extends StatelessWidget {
  const AmountKeypad({
    super.key,
    required this.onKey,
    required this.operator,
    this.tall = false,
  });

  /// Told a digit, a [CalcKey], [done] or [cancel].
  final ValueChanged<String> onKey;

  /// The operator of the calculation under way, highlighted.
  final String? operator;

  /// Taller keys, for the tablet's dialog, whose background is muted.
  final bool tall;

  static const done = 'done';
  static const cancel = 'cancel';

  static const _columns = [
    ['1', '4', '7', cancel],
    ['2', '5', '8', '0'],
    ['3', '6', '9', CalcKey.erase],
    [CalcKey.plus, CalcKey.minus, CalcKey.equals, done],
  ];

  @override
  Widget build(BuildContext context) {
    final gap = tall ? 10.0 : 6.0;
    return Row(
      spacing: gap,
      children: [
        for (final column in _columns)
          Expanded(
            child: Column(
              spacing: gap,
              children: [for (final k in column) _key(context, k)],
            ),
          ),
      ],
    );
  }

  /// Only the last column stands on keys of its own, to weigh less.
  Widget _key(BuildContext context, String k) {
    final c = context.colors;
    final radius = BorderRadius.circular(context.metrics.radiusLarge);
    final isDone = k == done;
    final foreground = isDone ? c.onAccent : c.text;
    final icon = switch (k) {
      CalcKey.erase => PcIcons.backspace,
      done => PcIcons.check,
      cancel => PcIcons.x,
      _ => null,
    };
    return Semantics(
      button: true,
      selected: k == CalcKey.plus || k == CalcKey.minus ? k == operator : null,
      label: switch (k) {
        CalcKey.erase => l10n.commonEraseDigit,
        done => l10n.commonDone,
        cancel => l10n.commonDropAmount,
        CalcKey.plus => l10n.commonAdd,
        CalcKey.minus => l10n.transactionKeypadMinus,
        CalcKey.equals => l10n.commonEquals,
        _ => k,
      },
      excludeSemantics: true,
      child: Material(
        color: isDone
            ? c.accent
            : !_columns.last.contains(k)
            ? Colors.transparent
            : tall
            ? c.surface
            : c.surfaceMuted,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: k == operator
              ? BorderSide(color: c.accent, width: 2)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: () => onKey(k),
          borderRadius: radius,
          child: SizedBox(
            height: tall ? 72 : 48,
            child: Center(
              child: icon != null
                  ? PcIcon(icon, size: 24, color: foreground)
                  : Text(
                      k == CalcKey.minus ? '−' : k,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w500,
                        color: foreground,
                      ).amount,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The lines of a calculation, one under the other, over what it comes to.
/// Nothing for an amount typed at once.
class TapeLines extends StatelessWidget {
  const TapeLines(this.tape, {super.key});

  final AmountTape tape;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (tape.lines.length < 2) return const SizedBox();
    return ConstrainedBox(
      // Three lines; the latest stay in sight.
      constraints: const BoxConstraints(maxHeight: 66),
      child: SingleChildScrollView(
        reverse: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, line) in tape.lines.indexed)
              SizedBox(
                height: 22,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Amount.text(
                    i == 0
                        ? formatCents(line.minus ? -line.cents : line.cents)
                        : '${line.minus ? '−' : '+'} ${formatCents(line.cents)}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: i == tape.lines.length - 1
                          ? c.accentText
                          : c.textSecondary,
                    ).amount,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The amount being typed on the keypad, large and centred.
class AmountDisplay extends StatelessWidget {
  const AmountDisplay(this.cents, {super.key, required this.tape});

  final int cents;

  /// The calculation [cents] comes from, shown over it.
  final AmountTape tape;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      children: [
        TapeLines(tape),
        Container(
          constraints: const BoxConstraints(minHeight: 64),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Semantics(
              liveRegion: true,
              child: Amount(
                cents,
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                  color: cents == 0 ? c.textTertiary : c.text,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
