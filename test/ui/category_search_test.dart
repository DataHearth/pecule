import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pecule/l10n/l10n.dart';
import 'package:pecule/ui/panel.dart';
import 'package:pecule/ui/review/review_pane.dart';
import 'package:pecule/ui/transactions/pickers.dart';
import 'package:pecule/ui/widgets.dart';

import 'harness.dart';

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

final _search = find.descendant(
  of: find.byType(CategorySearch),
  matching: find.byType(TextField),
);

Finder _found(String name) =>
    find.descendant(of: find.byType(CategorySearch), matching: find.text(name));

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_search, text);
  await settle(tester);
}

bool _focused(WidgetTester tester) => tester
    .state<EditableTextState>(
      find.descendant(of: _search, matching: find.byType(EditableText)),
    )
    .widget
    .focusNode
    .hasFocus;

void main() {
  testApp('a phone searches the categories of a transaction', _phone, (
    tester,
  ) async {
    await tapOn(tester, find.bySemanticsLabel('Nouvelle opération').first);
    await openField(tester, 'Catégorie');
    // The keyboard would cover the list: it waits for a tap on the field.
    expect(_focused(tester), isFalse);
    final field = tester.getTopLeft(_search);

    await _type(tester, 'epargne');
    expect(_found('Épargne de précaution'), findsOneWidget);
    expect(_found('Courses'), findsNothing);
    expect(_found(l10n.transactionSplitOption), findsNothing);
    expect(tester.getTopLeft(_search), field);

    await _type(tester, 'zzz');
    expect(find.text(l10n.commonNoCategoryMatch), findsOneWidget);
    expect(find.byType(OptionRow), findsNothing);

    await _type(tester, '');
    expect(_found(l10n.transactionSplitOption), findsOneWidget);
    expect(tester.getTopLeft(_search), field);

    await _type(tester, 'épar');
    await tapOn(tester, _found('Épargne de précaution'));
    expect(find.byType(CategorySearch), findsNothing);
    expect(find.text('Épargne de précaution'), findsOneWidget);
  });

  testApp(
    'on a desktop the category is typed, and Enter takes the first',
    _desktop,
    platform: TargetPlatform.linux,
    (tester) async {
      await tapOn(tester, find.text('Nouvelle opération').first);
      await tapOn(tester, find.bySemanticsLabel('Catégorie'));
      expect(_focused(tester), isTrue);
      await _type(tester, 'sante');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(find.byType(CategorySearch), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Catégorie')),
        isSemantics(value: 'Santé'),
      );

      // Nothing to take: the list stays.
      await tapOn(tester, find.bySemanticsLabel('Catégorie'));
      await _type(tester, 'zzz');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(find.text(l10n.commonNoCategoryMatch), findsOneWidget);
    },
  );

  testApp('a found category keeps the header of its group', _phone, (
    tester,
  ) async {
    await tapOn(tester, find.text('Loyer'));
    await tapOn(tester, find.text('Déplacer'));
    await tapOn(tester, find.bySemanticsLabel(RegExp('^De : ')));
    expect(_found(l10n.commonLeftToAssign), findsOneWidget);
    // Neither the first of its group nor in the first group.
    await _type(tester, 'maison');
    expect(_found(l10n.commonLeftToAssign), findsNothing);
    expect(_found('Maison'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CategorySearch),
        matching: find.byType(CapsLabel),
      ),
      findsOneWidget,
    );
    await tapOn(tester, _found('Maison'));
    expect(find.byType(CategorySearch), findsNothing);
    expect(find.text('Maison'), findsWidgets);
  });

  testApp(
    'the pane of a line to review searches its categories',
    _desktop,
    platform: TargetPlatform.linux,
    (tester) async {
      await tapOn(tester, find.bySemanticsLabel(RegExp('^À valider')));
      expect(find.byType(ReviewPane), findsOneWidget);
      expect(_focused(tester), isFalse);
      await tester.ensureVisible(_search);
      await _type(tester, 'sante');
      expect(_found('Santé'), findsOneWidget);
      expect(_found('Courses'), findsNothing);
      await tapOn(tester, _found('Santé'));
      expect(
        tester.getSemantics(_found('Santé')),
        isSemantics(isSelected: true),
      );
    },
  );
}
