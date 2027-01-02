import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/calc.dart';
import '../core/money.dart';
import '../theme/pecule_theme.dart';
import 'budget/keypad.dart';
import 'panel.dart';
import 'widgets.dart';

/// An amount under its label. On a touch screen it is typed from its cents, on
/// a keypad that unfolds under the field.
class AmountField extends StatefulWidget {
  const AmountField({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.hint,
    this.error,
    this.signed = false,
    this.autofocus = false,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final String? hint;
  final String? error;

  /// Whether it may be below zero.
  final bool signed;
  final bool autofocus;
  final VoidCallback? onSubmitted;

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LabeledField(
        label: widget.label,
        controller: widget.controller,
        focusNode: _focus,
        hint: widget.hint,
        amount: true,
        keypad: context.metrics.touch,
        autofocus: widget.autofocus,
        error: widget.error,
        onChanged: (_) => widget.onChanged(),
        onSubmitted: (_) => widget.onSubmitted?.call(),
      ),
      FieldKeypad(
        fields: {_focus: widget.controller},
        signed: widget.signed,
        onChanged: widget.onChanged,
      ),
    ],
  );
}

/// The keypad of the one of [fields] that has the focus, folded when none has.
/// Nothing at all without a touch screen. The fields have to be read-only
/// there, or the keyboard of the system would come up too.
class FieldKeypad extends StatefulWidget {
  const FieldKeypad({
    super.key,
    required this.fields,
    required this.onChanged,
    this.signed = false,
    this.padding = const EdgeInsets.only(top: 10),
  });

  final Map<FocusNode, TextEditingController> fields;
  final VoidCallback onChanged;
  final bool signed;
  final EdgeInsets padding;

  @override
  State<FieldKeypad> createState() => _FieldKeypadState();
}

class _FieldKeypadState extends State<FieldKeypad> {
  /// The field typed into, the text it had when it got the focus, which the
  /// cross puts back, and what was typed since.
  FocusNode? _field;
  var _kept = '';
  var _tape = const AmountTape(0);

  Timer? _reveal;

  FocusNode? get _focused =>
      widget.fields.keys.where((f) => f.hasFocus).firstOrNull;

  @override
  void initState() {
    super.initState();
    _listen(widget.fields.keys);
  }

  @override
  void didUpdateWidget(FieldKeypad old) {
    super.didUpdateWidget(old);
    for (final focus in old.fields.keys) {
      focus.removeListener(_onFocus);
    }
    _listen(widget.fields.keys);
  }

  @override
  void dispose() {
    for (final focus in widget.fields.keys) {
      focus.removeListener(_onFocus);
    }
    _reveal?.cancel();
    super.dispose();
  }

  void _listen(Iterable<FocusNode> fields) {
    for (final focus in fields) {
      focus.addListener(_onFocus);
    }
  }

  /// Scrolls to the whole keypad once it has unfolded.
  void _onFocus() {
    final focus = _focused;
    setState(() {
      if (focus != _field && focus != null) {
        _kept = widget.fields[focus]!.text;
        _tape = AmountTape(_cents(_kept));
      }
      _field = focus;
    });
    _reveal?.cancel();
    if (!context.metrics.touch || focus == null) return;
    _reveal = Timer(
      foldDuration,
      () => Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 200),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
  }

  static int _cents(String text) => parseSignedCents(text) ?? 0;

  int get _total => widget.signed ? _tape.total : math.max(0, _tape.total);

  void _press(FocusNode focus, String key) {
    final field = widget.fields[focus]!;
    if (key == AmountKeypad.done || key == AmountKeypad.cancel) {
      if (key == AmountKeypad.cancel) {
        field.text = _kept;
        widget.onChanged();
      }
      focus.unfocus();
      return;
    }
    // Something else may have written in the field, as what is left to split.
    if (_cents(field.text) != _total) _tape = AmountTape(_cents(field.text));
    final digit = int.tryParse(key) != null;
    setState(() => _tape = _tape.press(key));
    if (_total == 0 && !digit) {
      // Erased to nothing: the next amount does not keep its sign.
      if (_tape.lines.length < 2) _tape = const AmountTape(0);
      field.text = '';
    } else {
      field.text = '${_total < 0 ? '-' : ''}${entryCents(_total.abs())}';
    }
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    if (!context.metrics.touch) return const SizedBox();
    final focus = _focused;
    return Fold(
      open: focus != null,
      // A mouse on it would otherwise take the focus from the field.
      child: TextFieldTapRegion(
        child: Padding(
          padding: widget.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TapeLines(_tape),
              AmountKeypad(
                operator: _tape.operator,
                onKey: (key) {
                  if (focus != null) _press(focus, key);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
