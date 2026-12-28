/// What the user picks for an account, and the family the budget puts it
/// in. The type is stored on the account as written here.
const checkingType = 'Compte courant';
const savingsType = 'Épargne';
const cashType = 'Espèces';
const creditCardType = 'Carte de crédit';
const investmentType = 'Placement';
const loanType = 'Prêt';

const accountTypes = <(String type, String kind)>[
  (checkingType, 'cash'),
  (savingsType, 'cash'),
  (cashType, 'cash'),
  (creditCardType, 'credit'),
  (investmentType, 'tracking'),
  (loanType, 'tracking'),
];

/// Whether the transactions of an account of [type] clear as they are entered:
/// no bank will ever list them.
bool clearsAtOnce(String? type) => type == cashType;

/// The family of [type]; an unknown type is a plain account of the budget.
String kindOfType(String type) =>
    accountTypes.where((t) => t.$1 == type).firstOrNull?.$2 ?? 'cash';
