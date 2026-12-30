import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pecule/budget/account_types.dart';
import 'package:pecule/core/money.dart';
import 'package:pecule/core/month.dart';
import 'package:pecule/data/budget_repository.dart';
import 'package:pecule/l10n/l10n.dart';
import 'package:pecule/ui/accounts/loan_cards.dart';
import 'package:pecule/ui/accounts/loan_fields.dart';
import 'package:pecule/ui/labels.dart';
import 'package:pecule/ui/stats/stats_cards.dart';

import 'harness.dart';
import 'loan_history.dart';

const _phone = Size(390, 2000);

Future<void> _open(WidgetTester tester, [String name = 'Prêt auto']) async {
  await tapOn(tester, find.text('Comptes'));
  await tester.scrollUntilVisible(
    find.text(name),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tapOn(tester, find.text(name));
}

Future<void> _addBare(BudgetRepository repo) => repo.createAccount(
  'Prêt familial',
  kind: 'tracking',
  type: loanType,
  balance: -300000,
  today: DateTime(2026, 12, 1),
);

void main() {
  testApp(
    'a loan tells what is left, when it ends and where a payment goes',
    _phone,
    (tester) async {
      await _open(tester);
      expect(
        find.text(l10n.loanLeft(32, monthYear(const Month(2029, 8)))),
        findsOneWidget,
      );
      expect(find.text(l10n.loanSquares(6, percent0(15))), findsOneWidget);
      expect(
        find.text(l10n.loanNextOn(shortDate('2027-01-05'))),
        findsOneWidget,
      );
      expect(find.text(l10n.loanMissed), findsNothing);
      expect(find.text(formatCents(714286)), findsOneWidget);
      expect(find.text(formatCents(21459)), findsOneWidget);
      expect(find.text(formatCents(2391)), findsWidgets);
      expect(find.text(formatCents(650)), findsWidgets);
      expect(find.text(l10n.loanNoRate), findsNothing);
    },
    prepare: addLoan,
  );

  testApp('paying more is tried without writing anything', _phone, (
    tester,
  ) async {
    await _open(tester);
    expect(find.byType(AmountSlider), findsNothing);
    await tapOn(tester, find.text(l10n.loanWhatIf));
    expect(find.byType(AmountSlider), findsNWidgets(2));
    expect(find.text(loanTime(6)), findsOneWidget);
    final slider = find.byType(Slider).first;
    await tester.ensureVisible(slider);
    await tester.drag(slider, const Offset(-400, 0));
    await settle(tester);
    expect(find.text(loanTime(0)), findsOneWidget);
    await tester.drag(slider, const Offset(400, 0));
    await settle(tester);
    expect(find.text(loanTime(0)), findsNothing);
    expect(find.text(formatCents(714286)), findsOneWidget);
  }, prepare: addLoan);

  testApp('the steps unfold from the next one', _phone, (tester) async {
    await _open(tester);
    expect(find.text(l10n.loanSteps), findsNothing);
    await tapOn(
      tester,
      find.text(l10n.loanStepIn(percent0(25), monthYear(const Month(2027, 4)))),
    );
    expect(find.text(l10n.loanSteps), findsOneWidget);
    expect(find.text(l10n.loanStepPaid(6)), findsOneWidget);
    expect(find.text(percent0(15)), findsOneWidget);
    for (final month in const [
      Month(2027, 4),
      Month(2028, 2),
      Month(2028, 11),
      Month(2029, 8),
    ]) {
      expect(find.text(monthTitle(month)), findsOneWidget);
    }
    expect(find.text(l10n.loanStepLast(formatEuros(14037))), findsOneWidget);
  }, prepare: addLoan);

  testApp(
    'a loan paid off shows the steps it went through',
    _phone,
    (tester) async {
      await _open(tester);
      expect(find.text(l10n.loanOver), findsOneWidget);
      expect(find.text(l10n.loanSteps), findsOneWidget);
      expect(find.text(l10n.loanStepNothing), findsOneWidget);
      expect(find.text(l10n.commonToday), findsNothing);
    },
    prepare: (repo) async {
      final id = await addLoan(repo);
      await repo.saveTransaction(
        TransactionInput(
          accountId: id,
          date: '2026-12-10',
          amount: 714286,
          payee: 'Solde',
          cleared: true,
        ),
      );
    },
  );

  testApp('looking for a transaction leaves the list alone', _phone, (
    tester,
  ) async {
    await _open(tester);
    expect(find.byType(LoanCards), findsOneWidget);
    await tapOn(tester, find.text(l10n.registerFilterUncleared));
    expect(find.byType(LoanCards), findsNothing);
    await tapOn(tester, find.text(l10n.budgetFilterAll));
    expect(find.byType(LoanCards), findsOneWidget);
  }, prepare: addLoan);

  testApp('a loan never paid says what is missing to tell its end', _phone, (
    tester,
  ) async {
    await _open(tester, 'Prêt familial');
    expect(find.text(l10n.loanNoPayment), findsOneWidget);
    expect(find.text(l10n.loanWhatIf), findsNothing);
    expect(find.text(l10n.loanNoRate), findsOneWidget);
    await tapOn(tester, find.text(l10n.loanGiveRate));
    expect(find.byType(LoanFields), findsOneWidget);
  }, prepare: _addBare);

  testApp('the statistics tell when the loan ends', _phone, (tester) async {
    await tapOn(tester, find.text(l10n.navStatsShort));
    await tapOn(tester, find.text(l10n.statsAskWorth));
    expect(
      find.text(
        l10n.statsRepaidEnd(percent0(15), monthYear(const Month(2029, 8))),
      ),
      findsOneWidget,
    );
  }, prepare: addLoan);
}
