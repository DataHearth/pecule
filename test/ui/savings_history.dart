import 'package:pecule/budget/account_types.dart';
import 'package:pecule/budget/budget_math.dart';
import 'package:pecule/data/budget_repository.dart';

/// Adds money put away since July 2026: 'Livret bleu', given 200,00 a month,
/// and 'Assurance vie', given 100,00 a month, whose value is put right in
/// October and in December.
Future<void> addSavings(BudgetRepository repo) async {
  final accounts = (await repo.watch().first).accounts;
  final bank = accounts.firstWhere((a) => a.name == 'Compte courant').id;
  final opened = DateTime(2026, 7, 2);
  final savings = await repo.createAccount(
    'Livret bleu',
    kind: 'cash',
    type: savingsType,
    balance: 150000,
    today: opened,
  );
  final invested = await repo.createAccount(
    'Assurance vie',
    kind: 'tracking',
    type: investmentType,
    balance: 300000,
    today: opened,
  );
  for (var m = 8; m <= 12; m++) {
    final month = '2026-${'$m'.padLeft(2, '0')}';
    for (final (id, amount) in [(savings, 20000), (invested, 10000)]) {
      await repo.saveTransaction(
        TransactionInput(
          accountId: bank,
          transferAccountId: id,
          date: '$month-06',
          amount: -amount,
        ),
      );
    }
  }
  for (final (date, amount) in [('2026-10-31', -4200), ('2026-12-15', 9700)]) {
    await repo.saveTransaction(
      TransactionInput(
        accountId: invested,
        date: date,
        amount: amount,
        payee: adjustmentPayee,
      ),
    );
  }
}
