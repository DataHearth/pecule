import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../budget/budget_math.dart';
import '../../core/calc.dart';
import '../../core/money.dart';
import '../../core/month.dart';
import '../../l10n/l10n.dart';
import '../../theme/pecule_theme.dart';
import '../icons.dart';
import '../transactions/form_parts.dart';
import '../widgets.dart';
import 'assign_sheet.dart';
import 'move_sheet.dart';

/// Types what a category is assigned, on a keypad under the budget. Leaving
/// for another category or another month keeps what was typed; the cross, the
/// system back and leaving the budget drop it.
///
/// Under the list, the row of the category shows the amount: the pad only has
/// the keys and what can be done with the category. On its own, it shows the
/// amount too.
class AssignPad extends ConsumerStatefulWidget {
  const AssignPad({
    super.key,
    required this.budget,
    required this.line,
    required this.onClose,
    this.onOpenDetails,
    this.onTyped,
  });

  final BudgetMonth budget;
  final CategoryBudget line;
  final VoidCallback onClose;

  /// Null where the category is already on screen, with its own actions.
  final VoidCallback? onOpenDetails;

  /// Told what is typed at every key, and what it comes to once saved.
  final ValueChanged<AmountTape>? onTyped;

  @override
  ConsumerState<AssignPad> createState() => AssignPadState();
}

class AssignPadState extends ConsumerState<AssignPad> {
  late var _tape = AmountTape(widget.line.assigned);

  /// The amounts offered stand in for the actions.
  bool _filling = false;

  @override
  void didUpdateWidget(AssignPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    final moved =
        oldWidget.line.category.id != widget.line.category.id ||
        oldWidget.budget.month != widget.budget.month;
    if (moved) _write(oldWidget.line, oldWidget.budget.month);
    if (moved) _filling = false;
    // Once saved, the total stands until the budget has caught up with it.
    final changed = oldWidget.line.assigned != widget.line.assigned;
    if (moved || (changed && !_tape.touched)) {
      _tape = AmountTape(widget.line.assigned);
    }
  }

  void _type(AmountTape tape) {
    setState(() {
      _tape = tape;
      _filling = false;
    });
    widget.onTyped?.call(tape);
  }

  Future<void> _write(CategoryBudget line, Month month) async {
    final total = _tape.total;
    if (!_tape.touched || total == line.assigned) return;
    final repo = await ref.read(repositoryProvider.future);
    await repo.assign(line.category, month, total);
  }

  /// Keeps what was typed, and stays open on the result.
  Future<void> save() async {
    await _write(widget.line, widget.budget.month);
    if (mounted) _type(AmountTape(_tape.total));
  }

  Future<void> _done() async {
    await save();
    if (mounted) widget.onClose();
  }

  void _press(String key) {
    if (key == FormKeypad.done) {
      _done();
    } else if (key == FormKeypad.cancel) {
      widget.onClose();
    } else {
      _type(_tape.press(key));
    }
  }

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = switch (event.logicalKey) {
      LogicalKeyboardKey.backspace => CalcKey.erase,
      LogicalKeyboardKey.enter ||
      LogicalKeyboardKey.numpadEnter => FormKeypad.done,
      _ => switch (event.character) {
        '+' => CalcKey.plus,
        '-' || '−' => CalcKey.minus,
        '=' => CalcKey.equals,
        final typed? when RegExp(r'^\d$').hasMatch(typed) => typed,
        _ => null,
      },
    };
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (key == null) return KeyEventResult.ignored;
    _press(key);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final budget = widget.budget;
    final id = line.category.id;
    final delta = _tape.total - line.assigned;
    final data = ref.watch(budgetDataProvider).value;
    final past = data == null
        ? const <BudgetMonth>[]
        : pastBudgets(data, budget.month);
    final last = past.isEmpty ? null : lineOf(past.first, id)?.assigned ?? 0;
    final average = averageSpent(past, id);
    final offers = [
      (l10n.budgetFillGoal, l10n.commonGoal, line.missing),
      if (last != null)
        (
          l10n.budgetLikeLastMonth,
          l10n.budgetFillLastMonth,
          last - line.assigned,
        ),
      if (average != null)
        (
          l10n.budgetAverageSpent,
          l10n.budgetFillAverage,
          average - line.assigned,
        ),
    ].where((o) => o.$3 > 0).toList();
    void fill(int amount) => _type(AmountTape(line.assigned).add(amount));
    final details = widget.onOpenDetails;
    // Not for a goal already reached: a first digit is always short of it.
    final missing = line.missing == 0 ? 0 : math.max(0, line.missing - delta);

    return Focus(
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (details == null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Semantics(
                header: true,
                child: Text(
                  l10n.budgetAssignTo(line.category.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _Tape(_tape),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: _After(
                      label: l10n.commonAvailable,
                      cents: line.available + delta,
                    ),
                  ),
                  Expanded(
                    child: _After(
                      label: l10n.commonLeftToAssign,
                      cents: budget.toAssignAfter(delta),
                      end: true,
                    ),
                  ),
                ],
              ),
            ),
            if (offers.isNotEmpty)
              _Offers([
                for (final (label, _, amount) in offers)
                  QuickAmount(
                    label: label,
                    amount: amount,
                    small: true,
                    onTap: () => fill(amount),
                  ),
              ]),
          ] else ...[
            const SizedBox(height: 10),
            if (_filling)
              _FillRow(
                offers: [
                  for (final (_, label, cents) in offers) (label, cents),
                ],
                onPick: fill,
                onBack: () => setState(() => _filling = false),
              )
            else
              _ActionRow([
                _PadAction(
                  icon: PcIcons.bolt,
                  label: l10n.budgetFill,
                  onTap: offers.isEmpty
                      ? null
                      : () => setState(() => _filling = true),
                ),
                if (line.available < 0)
                  _PadAction(
                    icon: PcIcons.shield,
                    label: l10n.budgetCover,
                    alert: true,
                    onTap: () async {
                      await save();
                      if (context.mounted) {
                        await showCover(context, categoryId: id);
                      }
                    },
                  )
                else
                  _PadAction(
                    icon: PcIcons.swap,
                    label: l10n.budgetMove,
                    onTap: () async {
                      await save();
                      if (context.mounted) {
                        await showMove(context, categoryId: id);
                      }
                    },
                  ),
                _PadAction(
                  icon: PcIcons.more,
                  label: l10n.budgetDetails,
                  onTap: () async {
                    await save();
                    details();
                  },
                ),
              ]),
            if (missing > 0 && !_filling)
              _GoalOffer(
                amount: missing,
                onTap: () => _type(_tape.add(missing)),
              ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: FormKeypad(
              onKey: _press,
              operator: _tape.operator,
              tall: false,
              cancels: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// The shortcuts over the keys, on one line: they hold in the width of the
/// screen, shrunk if they must, as a row that slides by a few pixels looks
/// broken.
class _Offers extends StatelessWidget {
  const _Offers(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: children,
      ),
    ),
  );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow(this.actions);

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      spacing: 8,
      children: [for (final action in actions) Expanded(child: action)],
    ),
  );
}

/// Something to do with the category typed on: an icon over its name.
class _PadAction extends StatelessWidget {
  const _PadAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.alert = false,
  });

  final String icon;
  final String label;

  /// Null while there is nothing to do.
  final VoidCallback? onTap;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Tappable(
        onTap: onTap,
        radius: _tileRadius,
        child: Column(
          spacing: 4,
          children: [
            Container(
              height: 36,
              width: double.infinity,
              decoration: BoxDecoration(
                color: alert ? c.badBackground : c.surfaceMuted,
                borderRadius: BorderRadius.circular(_tileRadius),
              ),
              child: Center(
                child: PcIcon(
                  icon,
                  stroke: icon == PcIcons.more ? 2.6 : 1.8,
                  color: alert ? c.bad : c.textSecondary,
                ),
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: alert ? c.bad : c.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _tileRadius = 18.0;

/// The amounts to fill a category with, in place of the actions.
class _FillRow extends StatelessWidget {
  const _FillRow({
    required this.offers,
    required this.onPick,
    required this.onBack,
  });

  final List<(String, int)> offers;
  final ValueChanged<int> onPick;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 16),
      child: Row(
        spacing: 8,
        children: [
          IconAction(
            icon: const PcIcon(PcIcons.chevL, size: 22),
            label: l10n.commonBack,
            onTap: onBack,
          ),
          for (final (label, amount) in offers)
            Expanded(
              child: Tappable(
                onTap: () => onPick(amount),
                radius: _tileRadius,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    borderRadius: BorderRadius.circular(_tileRadius),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.accentText,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Amount(
                          amount,
                          plus: true,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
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

/// Assigns in one tap what the goal still lacks.
class _GoalOffer extends StatelessWidget {
  const _GoalOffer({required this.amount, required this.onTap});

  final int amount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Tappable(
        onTap: onTap,
        radius: 999,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: c.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Amount.text(
                l10n.budgetFillToGoal(formatCents(amount)),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.accentText,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The lines typed, one under the other, over what they come to.
class _Tape extends StatelessWidget {
  const _Tape(this.tape);

  final AmountTape tape;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        TapeLines(tape),
        Row(
          spacing: 12,
          children: [
            Text(
              l10n.budgetAssigned,
              style: TextStyle(fontSize: 13, color: c.textSecondary),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Semantics(
                  liveRegion: true,
                  child: Amount(
                    tape.total,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                      color: tape.total < 0
                          ? c.bad
                          : tape.touched
                          ? c.text
                          : c.textTertiary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// What an amount becomes with what is typed.
class _After extends StatelessWidget {
  const _After({required this.label, required this.cents, this.end = false});

  final String label;
  final int cents;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: c.textTertiary),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Amount(
            cents,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: cents < 0 ? c.bad : c.text,
            ),
          ),
        ),
      ],
    );
  }
}
