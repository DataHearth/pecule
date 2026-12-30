import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pecule/app/bank_sync.dart';
import 'package:pecule/app/budgets.dart';
import 'package:pecule/app/news.dart';
import 'package:pecule/app/notices.dart';
import 'package:pecule/app/providers.dart';
import 'package:pecule/budget/budget_math.dart';
import 'package:pecule/data/budget_repository.dart';
import 'package:pecule/data/database.dart';
import 'package:pecule/data/device_database.dart';
import 'package:pecule/data/journal.dart';
import 'package:pecule/import/bank_api.dart';
import 'package:pecule/import/bank_sync.dart';
import 'package:pecule/import/statement.dart';

import '../bank_fake.dart';
import '../notices_fake.dart';
import 'budget_files.dart';

StatementLine _line(String date, int amount, String label) =>
    StatementLine(date: date, amount: amount, label: label);

void main() {
  late MemoryBudgetFiles files;
  late DeviceDatabase device;
  late FakeNotices notices;
  late FakeBankApi api;
  late AppDatabase db;
  late BudgetRepository repo;
  late String connection;
  late DateTime now;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    files = MemoryBudgetFiles();
    device = DeviceDatabase(NativeDatabase.memory());
    notices = FakeNotices();
    api = FakeBankApi();
    now = DateTime(2026, 12, 20, 8);
    db = AppDatabase(files.open(firstBudget));
    repo = BudgetRepository(db, await Journal.open(db));
    final courant = await repo.createAccount('Compte courant', kind: 'cash');
    connection = await repo.connectBank(
      bank: const BankInfo(name: 'Banque Populaire', country: 'FR'),
      session: BankSession(
        id: 's1',
        validUntil: DateTime.utc(2027, 6, 18),
        accounts: testAccounts,
      ),
      plans: [
        BankLinkPlan(
          account: testAccounts[0],
          target: IntoAccount(courant),
          since: '2026-12-01',
        ),
      ],
      today: now,
    );
    await device.saveBankApp(testBankApp);
    await device.addBudget(firstBudget, BudgetState.ready);
    await device.setHome(firstBudget);
    api.lines = {
      'uid-courant': [
        _line('2026-12-18', -1845, 'CB CARREFOUR'),
        _line('2026-12-19', -950, 'CB BOULANGERIE'),
      ],
    };
  });
  tearDown(() async {
    await db.close();
    await device.close();
  });

  /// What the system does while the app is closed.
  Future<void> look() => lookAtBanks(
    device,
    files,
    onPreferences: (_) {},
    overrides: [
      noticesProvider.overrideWithValue(notices),
      bankApiProvider.overrideWithValue((_) => api),
      clockProvider.overrideWithValue(() => now),
    ],
  );

  /// The app itself, back in front.
  Future<int> sync() async {
    final container = ProviderContainer(
      overrides: [
        deviceDatabaseProvider.overrideWithValue(device),
        databaseProvider.overrideWithValue(db),
        repositoryProvider.overrideWith((ref) => repo),
        bankApiProvider.overrideWithValue((_) => api),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    return container.read(bankSyncProvider).ifDue();
  }

  Future<int> asked() async =>
      api.calls.where((c) => c.startsWith('transactions')).length;

  test('a closed app tells of the lines without touching the budget', () async {
    final ops = (await db.select(db.ops).get()).length;
    await look();
    expect(notices.shown.single, (
      kind: NoticeKind.review,
      tag: '',
      title: '2 nouvelles opérations à valider',
      text: 'Compte courant',
    ));
    expect(await db.select(db.ops).get(), hasLength(ops));
    expect(awaitingReview(await repo.load()), isEmpty);
    expect((await repo.bankTimes(connection)).success, isNull);
  });

  test('it keeps to the frequency of the bank, and tells once', () async {
    await look();
    now = now.add(const Duration(hours: 1));
    await look();
    expect(await asked(), 1);

    // Nothing new: a notification swiped away stays so.
    now = now.add(const Duration(hours: 5));
    await look();
    expect(await asked(), 2);
    expect(notices.shown, hasLength(1));

    api.lines['uid-courant']!.add(_line('2026-12-20', -500, 'CB PRESSE'));
    now = now.add(const Duration(hours: 6));
    await look();
    expect(notices.shown.last.title, '3 nouvelles opérations à valider');
  });

  test('the app brings in what was read, rather than ask again', () async {
    await look();
    final read = now;
    now = now.add(const Duration(hours: 2));
    expect(await sync(), 0);
    expect(await asked(), 1);
    expect(awaitingReview(await repo.load()), hasLength(2));
    final entry = (await repo.bankLog()).single;
    expect((entry.at, entry.added, entry.problem), (read, 2, null));
    final times = await repo.bankTimes(connection);
    expect(times.success, read);
    expect(times.links.values.single.success, read);
    expect(await repo.bankHold(connection), isNull);

    // Only once.
    await sync();
    expect(awaitingReview(await repo.load()), hasLength(2));
    expect(await repo.bankLog(), hasLength(1));
  });

  test('a line the budget got meanwhile is not brought in twice', () async {
    await look();
    final data = await repo.load();
    await repo.saveTransaction(
      TransactionInput(
        accountId: data.accounts.single.id,
        date: '2026-12-19',
        amount: -950,
        payee: 'Boulangerie',
      ),
    );
    await sync();
    final after = await repo.load();
    expect(awaitingReview(after).single.payee, 'CB CARREFOUR');
  });

  test('a read cut by the network leaves no trace', () async {
    api.fail = BankProblem.unreachable;
    await look();
    expect(notices.shown, isEmpty);
    expect(await repo.bankLog(), isEmpty);
    expect((await repo.bankTimes(connection)).attempt, isNull);

    api.fail = BankProblem.refused;
    await look();
    expect((await repo.bankLog()).single.problem, BankProblem.refused);
  });

  test('the end of a consent is told once before, and once after', () async {
    api.lines = {};
    now = DateTime(2027, 6, 3, 12);
    await look();
    expect(notices.shown, isEmpty);
    now = DateTime(2027, 6, 5, 12);
    await look();
    now = DateTime(2027, 6, 6, 12);
    await look();
    expect(notices.shown.single, (
      kind: NoticeKind.bank,
      tag: connection,
      title: 'Banque Populaire\u00A0: accès à renouveler',
      text:
          'Il se termine dans 13 jours. '
          'Ses opérations n’arriveront plus ensuite.',
    ));
    now = DateTime(2027, 6, 19, 12);
    await look();
    await look();
    expect(notices.shown, hasLength(2));
    expect(
      notices.shown.last.text,
      'Il est terminé\u00A0: ses opérations n’arrivent plus.',
    );
  });

  test('nothing is read for notifications the user does not get', () async {
    notices.granted = false;
    await look();
    expect(await asked(), 0);
    notices.granted = true;
    await device.setPreference('notices_review', 'false');
    await look();
    expect(await asked(), 0);
    expect(notices.shown, isEmpty);
  });

  test('a budget being set up, or gone, is left alone', () async {
    await device.updateBudget(
      firstBudget,
      const DeviceBudgetsCompanion(state: Value(BudgetState.draft)),
    );
    await look();
    await device.updateBudget(
      firstBudget,
      const DeviceBudgetsCompanion(state: Value(BudgetState.ready)),
    );
    final file = files.held.remove(firstBudget)!;
    await look();
    expect(files.held, isEmpty);
    files.held[firstBudget] = file;
    expect(await asked(), 0);
  });
}
