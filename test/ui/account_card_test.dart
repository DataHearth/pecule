import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pecule/budget/account_trend.dart';
import 'package:pecule/core/money.dart';
import 'package:pecule/data/budget_repository.dart';
import 'package:pecule/l10n/l10n.dart';
import 'package:pecule/ui/accounts/account_card.dart';
import 'package:pecule/ui/stats/charts.dart';

import 'harness.dart';
import 'savings_history.dart';
import 'stats_history.dart';

const _phone = Size(390, 1800);

Future<void> _open(WidgetTester tester, String account) async {
  await tapOn(tester, find.text(l10n.commonAccounts));
  await tapOn(tester, find.text(account));
}

/// Spends all that the current account holds, and more.
Future<void> _overdraw(BudgetRepository repo, int amount) async {
  final accounts = (await repo.watch().first).accounts;
  await repo.saveTransaction(
    TransactionInput(
      accountId: accounts.firstWhere((a) => a.name == 'Compte courant').id,
      date: '2026-12-20',
      amount: -amount,
      payee: 'Garage',
    ),
  );
}

void main() {
  testApp('an account tells whether it lasts until money comes in', _phone, (
    tester,
  ) async {
    await _open(tester, 'Compte courant');
    expect(find.text(l10n.accountUntilIncome), findsOneWidget);
    expect(
      find.textContaining(l10n.accountIncome('ACME SAS', '28 décembre')),
      findsOneWidget,
    );
    expect(find.text(l10n.accountIn('décembre')), findsOneWidget);
    expect(find.text(formatEuros(295000)), findsOneWidget);
    expect(find.text(l10n.accountSameAs('20 nov.')), findsOneWidget);

    // Looking for a transaction, one wants the list alone.
    await tapOn(tester, find.text(l10n.registerFilterUncleared));
    expect(find.byType(AccountCard), findsNothing);
  }, prepare: addHistory);

  testApp('the card folds, on every account', _phone, (tester) async {
    await _open(tester, 'Compte courant');
    final chart = find.byType(LineChart);
    expect(chart, findsOneWidget);
    await tapOn(tester, find.text(l10n.accountUntilIncome));
    expect(chart, findsNothing);
    expect(find.text(l10n.accountUntilIncome), findsOneWidget);
    await tapOn(tester, find.bySemanticsLabel(l10n.commonBackToAccounts));
    await tapOn(tester, find.text('Visa Premier'));
    expect(find.byType(AccountCard), findsOneWidget);
    expect(chart, findsNothing);
  });

  testApp('an account that runs out says when', _phone, (tester) async {
    await _open(tester, 'Compte courant');
    expect(find.textContaining('Sous zéro vers le'), findsOneWidget);
  }, prepare: (repo) => _overdraw(repo, 645000));

  testApp('an overdrawn account says when it is back', _phone, (tester) async {
    await _open(tester, 'Compte courant');
    expect(
      find.text(l10n.accountOverdrawn(formatCents(50214))),
      findsOneWidget,
    );
    expect(find.text(l10n.accountBack('28 décembre')), findsOneWidget);
  }, prepare: (repo) => _overdraw(repo, 700000));

  testApp('a card tells what is missing to pay it back', _phone, (
    tester,
  ) async {
    await _open(tester, 'Visa Premier');
    // The train ticket has no category yet: nothing was set aside for it.
    expect(find.text(l10n.accountCardShort(formatCents(6400))), findsOneWidget);
    expect(find.text(l10n.accountSpent('décembre')), findsOneWidget);
  });

  testApp('money put away is told by the month', _phone, (tester) async {
    await _open(tester, 'Livret bleu');
    final months = l10n.accountMonths(5);
    expect(
      find.text(l10n.accountUp(formatEuros(100000), months)),
      findsOneWidget,
    );
    expect(find.text(l10n.accountPerMonth(formatEuros(20000))), findsOneWidget);
    await tapOn(tester, find.bySemanticsLabel(l10n.commonBackToAccounts));
    await tapOn(tester, find.text('Assurance vie'));
    expect(
      find.text(l10n.accountUp(formatEuros(55500), months)),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.accountPut('+${formatEuros(50000)}', '+${formatEuros(5500)}'),
      ),
      findsOneWidget,
    );
  }, prepare: addSavings);

  testApp(
    'a table comes first on a desktop, the card unfolds over it',
    const Size(1280, 900),
    (tester) async {
      await tapOn(tester, find.text('Compte courant').first);
      expect(find.text(l10n.accountUntilIncome), findsOneWidget);
      expect(find.byType(LineChart), findsNothing);
      await tapOn(tester, find.text(l10n.accountUntilIncome));
      final spec = tester.widget<LineChart>(find.byType(LineChart)).spec;
      expect(spec.dashed, hasLength(trendDays + 1));
    },
    platform: TargetPlatform.linux,
  );
}
