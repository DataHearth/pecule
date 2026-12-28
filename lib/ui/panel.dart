import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/search.dart';
import '../l10n/l10n.dart';
import '../theme/pecule_theme.dart';
import 'icons.dart';
import 'widgets.dart';

/// Opens a panel as a bottom sheet on a phone and as a dialog on wider
/// layouts, over the view it was opened from.
Future<T?> showPanel<T>(BuildContext context, WidgetBuilder builder) {
  final c = context.colors;
  final radius = context.metrics.radiusLarge;
  if (MediaQuery.sizeOf(context).width < 600) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: c.surface,
      barrierColor: c.scrim,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius + 4)),
      ),
      // useSafeArea leaves the bottom out: the gesture bar is cleared here,
      // and the keyboard, when up, takes its place.
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(top: false, child: Builder(builder: builder)),
      ),
    );
  }
  return showDialog<T>(
    context: context,
    barrierColor: c.scrim,
    builder: (context) => Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: builder(context),
      ),
    ),
  );
}

class PanelHeader extends StatelessWidget {
  const PanelHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.detail,
  });

  final String title;
  final String? subtitle;

  /// In place of [subtitle], for one that holds amounts to hide with them.
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.colors.textSecondary,
                    ),
                  ),
                if (detail != null)
                  DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.colors.textSecondary,
                    ),
                    child: detail!,
                  ),
              ],
            ),
          ),
          IconAction(
            icon: const PcIcon(PcIcons.x),
            label: l10n.commonClose,
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
    this.onRefused,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onTap;

  /// Destroys something: filled with the alert colour.
  final bool danger;

  /// Pressed while it cannot be: to point at what holds it back.
  final VoidCallback? onRefused;

  /// Doing what it was pressed for: it keeps its colour and turns a
  /// spinner, but cannot be pressed again.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = context.metrics;
    final enabled = onTap != null && !busy;
    final lit = enabled || busy;
    final text = Amount.text(
      label,
      style: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        color: !lit
            ? c.textTertiary
            : danger
            ? c.surface
            : c.onAccent,
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        color: !lit
            ? c.surfaceMuted
            : danger
            ? c.bad
            : c.accent,
        borderRadius: BorderRadius.circular(m.radius),
        child: InkWell(
          onTap: enabled
              ? onTap
              : busy
              ? null
              : onRefused,
          borderRadius: BorderRadius.circular(m.radius),
          child: Container(
            constraints: BoxConstraints(minHeight: m.controlHeight + 4),
            alignment: Alignment.center,
            child: busy
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      SyncSpinner(color: c.onAccent),
                      Flexible(child: text),
                    ],
                  )
                : text,
          ),
        ),
      ),
    );
  }
}

/// The sync arrows, turning while something is under way.
class SyncSpinner extends StatefulWidget {
  const SyncSpinner({super.key, this.color});

  final Color? color;

  @override
  State<SyncSpinner> createState() => _SyncSpinnerState();
}

class _SyncSpinnerState extends State<SyncSpinner>
    with SingleTickerProviderStateMixin {
  late final _turns = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _turns,
      child: PcIcon(PcIcons.sync, size: 16, color: widget.color),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onTap;

  /// Destroys something: written in the alert colour.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = context.metrics;
    return Tappable(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: m.controlHeight + 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: c.line),
          borderRadius: BorderRadius.circular(m.radius),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: danger ? c.bad : null,
          ),
        ),
      ),
    );
  }
}

InputDecoration fieldDecoration(BuildContext context, {String? hint}) {
  final c = context.colors;
  final radius = BorderRadius.circular(context.metrics.radius);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: c.textTertiary),
    isDense: true,
    filled: true,
    fillColor: c.surface,
    border: border(c.line),
    enabledBorder: border(c.line),
    focusedBorder: border(c.accent, 2),
    errorBorder: border(c.bad),
    focusedErrorBorder: border(c.bad, 2),
  );
}

/// A text field under its label, as the forms of the design lay them out.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.amount = false,
    this.keypad = false,
    this.keyboard,
    this.autofocus = false,
    this.focusNode,
    this.error,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;

  /// Right-aligned, in the amount face, with a numeric keyboard.
  final bool amount;

  /// Typed on a keypad of the app's own: the keyboard of the system stays down.
  final bool keypad;

  /// For what is copied character by character, an address or a code: in the
  /// amount face, and left as typed.
  final TextInputType? keyboard;
  final bool autofocus;
  final FocusNode? focusNode;
  final String? error;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 15);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.colors.textSecondary,
            ),
          ),
        ),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            readOnly: keypad,
            showCursor: true,
            autofocus: autofocus,
            focusNode: focusNode,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            textAlign: amount ? TextAlign.right : TextAlign.start,
            keyboardType: amount
                ? const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  )
                : keyboard ?? TextInputType.text,
            autocorrect: keyboard == null,
            enableSuggestions: keyboard == null,
            textCapitalization: amount || keyboard != null
                ? TextCapitalization.none
                : TextCapitalization.sentences,
            inputFormatters: [
              LengthLimitingTextInputFormatter(amount ? 14 : 60),
            ],
            style: amount || keyboard != null ? style.amount : style,
            decoration: fieldDecoration(
              context,
              hint: hint,
            ).copyWith(errorText: error, errorMaxLines: 3),
          ),
        ),
      ],
    );
  }
}

/// Asks before something is deleted. Completes with true on « Supprimer ».
/// [keep] names the way out; with [danger], « Supprimer » is filled with the
/// alert colour.
Future<bool> confirmPanel(
  BuildContext context, {
  required String title,
  required String text,
  String? keep,
  bool danger = false,
}) async {
  var confirmed = false;
  await showPanel(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(title: title),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: context.colors.textSecondary,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: SecondaryButton(
                  label: keep ?? l10n.commonKeep,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              Expanded(
                child: PrimaryButton(
                  label: l10n.commonDelete,
                  danger: danger,
                  onTap: () {
                    confirmed = true;
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  return confirmed;
}

/// One choice among a few, shown as a pill.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// How many things the choice holds, after its label.
  final int? count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: selected ? c.accentText : c.text,
    );
    return Tappable(
      onTap: onTap,
      radius: 999,
      selected: selected,
      semanticLabel: count == null ? null : '$label, $count',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: BoxConstraints(minHeight: context.metrics.controlHeight),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? c.accentSoft : null,
          border: Border.all(
            color: selected ? c.accent : c.line,
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          widthFactor: 1,
          child: ExcludeSemantics(
            excluding: count != null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Text(label, style: style),
                if (count case final n?)
                  Text('$n', style: style.copyWith(fontSize: 12).amount),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One line of a [showPicker] list.
class PickOption<T> {
  const PickOption(
    this.value,
    this.title, {
    this.header,
    this.subtitle,
    this.amount,
  });

  final T value;
  final String title;

  /// Shown above this line, to open a group of options.
  final String? header;
  final String? subtitle;
  final int? amount;
}

/// A list of categories under the field that searches them.
class CategorySearch extends StatefulWidget {
  const CategorySearch({
    super.key,
    required this.builder,
    required this.onSubmitted,
    this.autofocus,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 8),
  });

  /// The list for what is typed, empty at first, or null when nothing
  /// matches.
  final Widget? Function(String query) builder;

  /// Called with what is typed, never empty, on Enter.
  final ValueChanged<String> onSubmitted;

  /// By default only with a real keyboard: the one of a touch screen would
  /// cover the list.
  final bool? autofocus;
  final EdgeInsets padding;

  @override
  State<CategorySearch> createState() => _CategorySearchState();
}

class _CategorySearchState extends State<CategorySearch> {
  final _text = TextEditingController();
  final _list = GlobalKey();
  var _query = '';

  /// The height of the whole list, kept during a search so that the panel
  /// does not move under the field at each letter.
  double? _height;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _search(String text) {
    final query = text.trim();
    if (query == _query) return;
    setState(() {
      if (_query.isEmpty) _height = _list.currentContext?.size?.height;
      if (query.isEmpty) _height = null;
      _query = query;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: widget.padding,
          child: Semantics(
            label: l10n.commonSearchCategory,
            child: TextField(
              controller: _text,
              autofocus: widget.autofocus ?? !context.metrics.touch,
              onChanged: _search,
              onSubmitted: (_) {
                if (_query.isNotEmpty) widget.onSubmitted(_query);
              },
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 15),
              decoration:
                  fieldDecoration(
                    context,
                    hint: l10n.commonSearchCategory,
                  ).copyWith(
                    fillColor: c.background,
                    prefixIcon: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: PcIcon(
                        PcIcons.search,
                        size: 18,
                        color: c.textTertiary,
                      ),
                    ),
                    prefixIconConstraints: const BoxConstraints(),
                  ),
            ),
          ),
        ),
        Flexible(
          child: SizedBox(
            key: _list,
            height: _height,
            // Another search starts again from the top of its results.
            child: KeyedSubtree(
              key: ValueKey(_query),
              child:
                  widget.builder(_query) ??
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Text(
                      l10n.commonNoCategoryMatch,
                      style: TextStyle(fontSize: 13.5, color: c.textTertiary),
                    ),
                  ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The header above each of [shown], some of [options]: the one of its group,
/// above the first shown of that group.
Map<PickOption<T>, String> _headersOf<T>(
  List<PickOption<T>> options,
  List<PickOption<T>> shown,
) {
  final headers = <PickOption<T>, String>{};
  final kept = shown.toSet();
  String? header;
  for (final option in options) {
    header = option.header ?? header;
    if (header == null || !kept.contains(option)) continue;
    headers[option] = header;
    header = null;
  }
  return headers;
}

/// Lets the user pick one of [options] in a panel, then calls [onPick].
/// [subtitle] goes under the title. [leading] is built above the options and
/// scrolls with them; [footer] stays under the list. Both get the context of
/// the panel, to close it. When the options are [categories], a field above
/// them searches them.
Future<void> showPicker<T>(
  BuildContext context, {
  required String title,
  Widget? subtitle,
  required List<PickOption<T>> options,
  required T selected,
  required ValueChanged<T> onPick,
  WidgetBuilder? leading,
  WidgetBuilder? footer,
  bool categories = false,
}) {
  return showPanel(context, (context) {
    final c = context.colors;
    void pick(PickOption<T> option) {
      onPick(option.value);
      Navigator.of(context).pop();
    }

    List<PickOption<T>> matching(String query) => [
      for (final option in options)
        if (matchesSearch(option.title, query)) option,
    ];

    Widget list(String query) {
      final shown = matching(query);
      final headers = _headersOf(options, shown);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(8, 0, 8, footer == null ? 16 : 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (query.isEmpty) ?leading?.call(context),
            for (final option in shown) ...[
              if (headers[option] case final header?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: CapsLabel(header),
                ),
              Tappable(
                selected: option.value == selected,
                onTap: () => pick(option),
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              option.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: option.value == selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                            if (option.subtitle != null)
                              Text(
                                option.subtitle!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: c.textTertiary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (option.amount != null)
                        Amount(
                          option.amount!,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: option.amount! < 0 ? c.bad : c.textSecondary,
                          ),
                        ),
                      if (option.value == selected)
                        PcIcon(PcIcons.check, size: 18, color: c.accentText),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(title: title, detail: subtitle),
        Flexible(
          child: categories
              ? CategorySearch(
                  builder: (query) =>
                      matching(query).isEmpty ? null : list(query),
                  onSubmitted: (query) {
                    final found = matching(query).firstOrNull;
                    if (found != null) pick(found);
                  },
                )
              : list(''),
        ),
        ?footer?.call(context),
      ],
    );
  });
}
