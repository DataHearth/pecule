import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pecule/core/money.dart';
import 'package:pecule/data/budget_repository.dart';
import 'package:pecule/l10n/l10n.dart';
import 'package:pecule/ui/accounts/transaction_detail.dart';
import 'package:pecule/ui/labels.dart';
import 'package:pecule/ui/stats/charts.dart';

import 'harness.dart';
import 'stats_history.dart';

const _phone = Size(390, 844);
const _tall = Size(390, 2400);
const _desktop = Size(1280, 824);

Finder get _options => find.bySemanticsLabel('Options de la catégorie');

void main() {
  testApp(
    'the detail ends on what is available, the chart on six months',
    _phone,
    (tester) async {
      await openCategory(tester, 'Courses');
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text(formatCents(17793)), findsNWidgets(2));
      expect(find.text(formatCents(38000, plus: true)), findsOneWidget);

      await tester.scrollUntilVisible(find.text('déc.'), 100);
      for (final month in ['juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.']) {
        expect(find.text(month), findsOneWidget);
      }
      expect(
        find.text(l10n.categorySteady(formatEuros(36352))),
        findsOneWidget,
      );
      expect(
        find.text(
          l10n.categoryRange(formatEuros(33430), formatEuros(39300), 5),
        ),
        findsOneWidget,
      );
      expect(
        find.text(l10n.categoryAssignedIn('décembre', formatEuros(38000))),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Novembre 2026 : Dépensé : ${formatCents(39300)}, '
          'Attribué : ${formatCents(39300)}',
        ),
        findsOneWidget,
      );
    },
    prepare: addHistory,
  );

  testApp('a category spent every day tells what is left for each', _tall, (
    tester,
  ) async {
    await openCategory(tester, 'Courses');
    // 177,93 over the eleven days after the 20th.
    expect(
      find.text(l10n.categoryPerDay(formatEuros(1618), '31 décembre')),
      findsOneWidget,
    );
    expect(find.text(percent0(65)), findsOneWidget);
    expect(find.text(percent0(53)), findsOneWidget);
    expect(find.text(l10n.categoryWhere), findsOneWidget);
    // Nothing came before: there are no months to compare.
    expect(find.byType(ColumnChart), findsNothing);
    await tapOn(tester, find.bySemanticsLabel(l10n.commonBackToBudget));

    await openCategory(tester, 'Restaurants');
    expect(find.text(l10n.categoryOver(11)), findsOneWidget);
    await tapOn(tester, find.bySemanticsLabel(l10n.commonBackToBudget));

    // A bill is not spread over the days of the month.
    await openCategory(tester, 'Électricité');
    expect(find.text(l10n.categoryMonthGone), findsNothing);
  });

  testApp('savings are told by what piled up', _tall, (tester) async {
    await openCategory(tester, 'Vacances');
    expect(
      find.text(l10n.accountUp(formatEuros(124000), l10n.accountMonths(5))),
      findsOneWidget,
    );
    expect(
      find.text(l10n.commonLabelValue(l10n.commonGoal, formatEuros(150000))),
      findsOneWidget,
    );
    expect(find.text(l10n.categoryMonthGone), findsNothing);
  }, prepare: addHistory);

  testApp('the activity opens its transactions and adds one', _phone, (
    tester,
  ) async {
    await openCategory(tester, 'Courses');
    await tester.scrollUntilVisible(
      find.text('En attente de validation · Compte courant'),
      200,
    );
    // Named among the payees, then among the transactions.
    await tapOn(tester, find.text('Lidl').last);
    expect(find.byType(TransactionDetail), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tapOn(tester, find.text('Ajouter'));
    expect(find.text('Nouvelle opération'), findsOneWidget);
    expect(find.text('Courses'), findsWidgets);
    expect(find.text('Sans catégorie'), findsNothing);
  });

  testApp('a category without transactions says so', _phone, (tester) async {
    await tester.scrollUntilVisible(
      find.text('Vacances'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await openCategory(tester, 'Vacances');
    await tester.scrollUntilVisible(find.text('ACTIVITÉ DU MOIS'), 200);
    expect(
      find.text('Aucune dépense dans cette catégorie ce mois-ci.'),
      findsOneWidget,
    );
  });

  testApp(
    'a month expects its own scheduled transactions, not the next ones',
    _phone,
    (tester) async {
      await openCategory(tester, 'Loyer');
      expect(find.text(l10n.budgetAvailableAfter), findsNothing);
      expect(find.text('À VENIR'), findsNothing);
      await tapOn(tester, find.bySemanticsLabel(l10n.commonBackToBudget));

      await tapOn(tester, find.text('Décembre 2026'));
      await tapOn(tester, find.text('Janvier 2027'));
      await openCategory(tester, 'Loyer');
      expect(find.text('À venir en janvier'), findsOneWidget);
      expect(find.text(l10n.budgetAvailableAfter), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Propriétaire'), 200);
      expect(find.text('5 janv.'), findsOneWidget);
      await tapOn(tester, find.text('Propriétaire'));
      expect(find.text(l10n.scheduledFormTitle), findsOneWidget);
    },
  );

  testApp('a note is kept with its category', _phone, (tester) async {
    await openCategory(tester, 'Courses');
    await tester.scrollUntilVisible(find.text('NOTE'), 200);
    await tester.enterText(
      find.widgetWithText(TextField, 'À quoi sert cet argent, rappels…'),
      'Marché le samedi',
    );
    expect(find.bySemanticsLabel(RegExp('^Note')), findsWidgets);
    await settle(tester);
    await tapOn(tester, find.bySemanticsLabel('Retour au budget'));

    await openCategory(tester, 'Courses');
    await tester.scrollUntilVisible(find.text('NOTE'), 200);
    expect(find.text('Marché le samedi'), findsOneWidget);
  });

  testApp('a category is renamed and moved to another group', _phone, (
    tester,
  ) async {
    await openCategory(tester, 'Courses');
    await tapOn(tester, _options);
    expect(find.text('Actuellement dans Quotidien'), findsOneWidget);
    await tapOn(tester, find.text('Renommer'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Courses'),
      'Épicerie',
    );
    await tapOn(tester, find.text('Enregistrer'));
    expect(find.text('Épicerie'), findsOneWidget);

    await tapOn(tester, _options);
    await tapOn(tester, find.text('Déplacer vers un autre groupe'));
    expect(find.text('Déplacer vers un groupe'), findsOneWidget);
    await tapOn(tester, find.text('Loisirs'));
    await tapOn(tester, _options);
    expect(find.text('Actuellement dans Loisirs'), findsOneWidget);
  });

  testApp('a hidden category leaves the budget', _phone, (tester) async {
    await openCategory(tester, 'Courses');
    await tapOn(tester, _options);
    await tapOn(tester, find.text('Masquer la catégorie'));
    await scrollToTop(tester);
    expect(find.text('RESTE À ATTRIBUER'), findsOneWidget);
    expect(find.text('Courses'), findsNothing);
  });

  testApp('deleting a category says what it does first', _phone, (
    tester,
  ) async {
    await openCategory(tester, 'Courses');
    await tapOn(tester, _options);
    await tapOn(tester, find.text('Supprimer la catégorie'));
    expect(find.text('Supprimer « Courses » ?'), findsOneWidget);
    expect(
      find.text(
        'Les ${formatCents(17793)} disponibles retournent dans « Reste à '
        'attribuer ». Ses 5 opérations de ce mois devront changer de '
        'catégorie. L’objectif et la note sont supprimés.',
      ),
      findsOneWidget,
    );
    await tapOn(tester, find.text('Annuler'));
    expect(find.text('Renommer'), findsOneWidget);
    await tapOn(tester, find.text('Supprimer la catégorie'));
    await tapOn(tester, find.text('Supprimer'));
    await scrollToTop(tester);
    expect(find.text('RESTE À ATTRIBUER'), findsOneWidget);
    expect(find.text('Courses'), findsNothing);
    expect(find.text(formatCents(18400 + 17793)), findsOneWidget);
  });

  testApp(
    'the wide layout puts the transactions in a table beside the summary',
    _desktop,
    platform: TargetPlatform.linux,
    (tester) async {
      await tapOn(tester, find.text('Courses'));
      await tapOn(tester, find.text('Tout voir'));
      for (final column in ['Date', 'Tiers', 'Compte', 'Note', 'Montant']) {
        expect(find.text(column), findsOneWidget);
      }
      expect(find.text('Quotidien'), findsOneWidget);
      expect(find.text('À valider'), findsNWidgets(2));
      expect(
        find.text('5 opérations · ${formatCents(-20207)}'),
        findsOneWidget,
      );
      expect(find.text('Primeur'), findsNothing);
      await tapOn(tester, find.text('3 mois'));
      expect(find.text('Primeur'), findsNothing);
      await tapOn(tester, find.text('12 mois'));
      expect(find.text('Primeur'), findsOneWidget);
      expect(find.text('Marché'), findsOneWidget);
      expect(
        find.text('6 opérations · ${formatCents(-20207 - 1500)}'),
        findsOneWidget,
      );

      await tapOn(
        tester,
        find.bySemanticsLabel('Catégorie suivante : Restaurants'),
      );
      expect(find.text('La Table du Canal'), findsNWidgets(2));
      await tapOn(
        tester,
        find.bySemanticsLabel('Catégorie précédente : Courses'),
      );
      expect(find.text('Biocoop'), findsWidgets);

      await tester.enterText(
        find.bySemanticsLabel('Nom de la catégorie'),
        'Épicerie',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await tapOn(tester, find.bySemanticsLabel(RegExp('^Retour au budget')));
      expect(find.text('Épicerie'), findsWidgets);
      expect(find.text('Courses'), findsNothing);
    },
    prepare: (repo) async {
      final data = await repo.load();
      await repo.saveTransaction(
        TransactionInput(
          accountId: data.accounts.first.id,
          date: '2026-08-14',
          amount: -1500,
          payee: 'Primeur',
          memo: 'Marché',
          categoryId: data.categories.firstWhere((c) => c.name == 'Courses').id,
        ),
      );
    },
  );

  testApp(
    'a period without transactions offers to add one',
    _desktop,
    platform: TargetPlatform.linux,
    (tester) async {
      await tapOn(tester, find.text('Vacances'));
      await tapOn(tester, find.text('Tout voir'));
      expect(
        find.text('Aucune opération dans cette catégorie sur cette période.'),
        findsOneWidget,
      );
      await tapOn(tester, find.text('Ajouter une opération').last);
      // The form's title, beside the sidebar's button.
      expect(find.text('Nouvelle opération'), findsNWidgets(2));
    },
  );

  testApp('a target can repeat, and a goal can pause for the month', _phone, (
    tester,
  ) async {
    await tester.scrollUntilVisible(
      find.text('Passe-temps'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await openCategory(tester, 'Passe-temps');
    await tapOn(tester, find.text('Ajouter un objectif'));
    expect(find.text('Recommencer une fois atteint'), findsNothing);
    await tapOn(tester, find.text('Montant à une date'));
    expect(find.text('Recommencer une fois atteint'), findsOneWidget);
    await tapOn(tester, find.text('Chaque mois'));
    await typeCentsOn(tester, '7500');
    expect(
      find.text('Ne plus rien demander avant janvier 2027'),
      findsOneWidget,
    );
    await tapOn(tester, find.text('Mettre en pause ce mois-ci'));
    expect(
      find.text('En pause : rien n’est demandé ce mois-ci.'),
      findsOneWidget,
    );
    await tapOn(tester, find.text('Enregistrer'));

    await scrollToTop(tester);
    expect(find.text('À compléter'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Modifier'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tapOn(tester, find.text('Modifier'));
    expect(
      find.bySemanticsLabel(RegExp('Mettre en pause ce mois-ci')),
      findsOneWidget,
    );
    expect(
      find.text('En pause : rien n’est demandé ce mois-ci.'),
      findsOneWidget,
    );
  });

  testApp('a goal comes back every two years and counts what is left', _phone, (
    tester,
  ) async {
    await tester.scrollUntilVisible(
      find.text('Passe-temps'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await openCategory(tester, 'Passe-temps');
    await tapOn(tester, find.text('Ajouter un objectif'));
    await typeCentsOn(tester, '24000');
    await tapOn(tester, find.text('Compter ce qui reste'));
    expect(
      find.text('Revenir à ${formatCents(24000)} chaque mois'),
      findsOneWidget,
    );
    await tapOn(tester, find.text('Échéance régulière'));
    await tapOn(tester, find.text('tous les 2 ans'));
    final text =
        '${formatCents(24000)} tous les 2 ans · '
        'prochaine échéance décembre 2028';
    expect(find.text(text), findsOneWidget);
    await tapOn(tester, find.text('Enregistrer'));
    await tester.scrollUntilVisible(find.text('Modifier'), 100);
    expect(find.text(text), findsOneWidget);

    await tapOn(tester, find.text('Modifier'));
    expect(
      tester.getSemantics(
        find.bySemanticsLabel(RegExp('Compter ce qui reste')),
      ),
      isSemantics(isToggled: true),
    );
  });

  testApp('a card is paid from a category of its own', _phone, (tester) async {
    await tester.scrollUntilVisible(
      find.text('PAIEMENTS CARTE'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.scrollUntilVisible(
      find.text('Visa Premier'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Réservé au prochain prélèvement de la carte'),
      findsOneWidget,
    );
  });

  testApp(
    'a credit account without its payment category gets it back',
    _phone,
    (tester) async {
      await tester.scrollUntilVisible(
        find.text('PAIEMENTS CARTE'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Visa Premier'), findsOneWidget);
    },
    prepare: (repo) async {
      final card = (await repo.load()).categories.firstWhere(
        (c) => c.accountId != null,
      );
      await repo.deleteCategory(card);
    },
  );
}
