import 'package:pecule/budget/account_types.dart';
import 'package:pecule/data/budget_repository.dart';

/// Adds a loan of 8 420,00 at 3.9 % with an insurance, paid 245,00 on the 5th
/// of each month from July to December 2026. Returns its id.
Future<String> addLoan(BudgetRepository repo, {int payments = 6}) async {
  final id = await repo.createAccount(
    'Prêt auto',
    kind: 'tracking',
    type: loanType,
    balance: -842000,
    today: DateTime(2026, 7, 1),
    loan: (rate: 3900, insurance: 650, other: null),
  );
  for (var m = 7; m < 7 + payments; m++) {
    await repo.saveTransaction(
      TransactionInput(
        accountId: id,
        date: '2026-${'$m'.padLeft(2, '0')}-05',
        amount: 24500,
        payee: 'Mensualité',
        cleared: true,
      ),
    );
    await repo.enterLoanCharges(DateTime(2026, m, 28));
  }
  return id;
}
