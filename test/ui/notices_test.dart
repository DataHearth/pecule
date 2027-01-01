import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pecule/app/bank_sync.dart';
import 'package:pecule/app/notices.dart';
import 'package:pecule/app/providers.dart';
import 'package:pecule/data/budget_repository.dart';
import 'package:pecule/import/bank_api.dart';
import 'package:pecule/import/bank_sync.dart';
import 'package:pecule/import/classify.dart';
import 'package:pecule/import/statement.dart';
import 'package:pecule/l10n/l10n.dart';
import 'package:pecule/ui/shell.dart';

import '../bank_fake.dart';
import 'harness.dart';

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

Future<void> _connect(BudgetRepository repo) async {
  await testDevice.saveBankApp(testBankApp);
  final data = await repo.load();
  final courant = data.accounts.firstWhere((a) => a.name == 'Compte courant');
  await repo.connectBank(
    bank: const BankInfo(name: 'Banque Populaire', country: 'FR'),
    session: BankSession(
      id: 'session-0',
      validUntil: DateTime.utc(2027, 6, 18),
      accounts: testAccounts,
    ),
    plans: [
      BankLinkPlan(
        account: testAccounts.first,
        target: IntoAccount(courant.id),
        since: '2026-12-01',
      ),
    ],
    today: DateTime(2026, 12, 20),
  );
}

Future<void> _leave(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await settle(tester);
}

Future<void> _comeBack(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await settle(tester);
}

void main() {
  late BudgetRepository repo;
  late FakeBankApi api;

  setUp(() => api = FakeBankApi());

  /// As the system does. Not awaited: some of it goes by the fake clock.
  Future<void> look(WidgetTester tester) async {
    unawaited(notices.onLook!());
    await settle(tester);
  }

  /// As the exchange with another device does.
  Future<void> receive(WidgetTester tester, String label) async {
    await tester.runAsync(() async {
      final data = await repo.load();
      final account = data.accounts.firstWhere((a) => a.name == 'Livret A');
      await repo.importStatement(
        account,
        classifyLines(
          [StatementLine(date: '2026-12-20', amount: -777, label: label)],
          account.id,
          data.transactions,
        ),
        pending: true,
      );
    });
    await settle(tester);
  }

  testApp(
    'lines received in the background are told of until reviewed',
    _phone,
    (tester) async {
      // The one of the app, which hears of what it writes itself.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      repo = (await tester.runAsync(
        () => container.read(repositoryProvider.future),
      ))!;

      await receive(tester, 'EN VUE');
      expect(notices.shown, isEmpty);

      await _leave(tester);
      expect(notices.shown, isEmpty);
      await receive(tester, 'UNE');
      expect(notices.shown.single, (
        kind: NoticeKind.review,
        tag: '',
        title: '1 nouvelle opération à valider',
        text: 'Livret A',
      ));
      await receive(tester, 'DEUX');
      expect(notices.shown.last.title, '2 nouvelles opérations à valider');
      expect(notices.shown, hasLength(2));

      notices.withdrawn.clear();
      await tester.runAsync(() async {
        final data = await repo.load();
        await repo.deleteTransactions([
          for (final t in data.transactions)
            if (t.payee == 'UNE' || t.payee == 'DEUX') t,
        ]);
      });
      await settle(tester);
      expect(notices.withdrawn, [NoticeKind.review]);
      expect(notices.shown, hasLength(2));

      await receive(tester, 'TROIS');
      expect(notices.shown.last.title, '1 nouvelle opération à valider');
      notices.withdrawn.clear();
      await _comeBack(tester);
      expect(notices.withdrawn, [NoticeKind.review]);
    },
  );

  testApp(
    'the system has the app read its banks, which waits to bring them in',
    _phone,
    (tester) async {
      expect(notices.asked, 1);
      expect(notices.regular, [true]);

      // In front, the app reads them by itself.
      api.calls.clear();
      await look(tester);
      expect(api.calls, isEmpty);

      await _leave(tester);
      clock = DateTime(2026, 12, 20, 9);
      api.lines = {
        'uid-courant': [
          const StatementLine(date: '2026-12-20', amount: -950, label: 'PAIN'),
        ],
      };
      await look(tester);
      expect(notices.shown.single.title, '1 nouvelle opération à valider');
      expect(notices.shown.single.text, 'Compte courant');
      Future<int> held() async =>
          (await tester.runAsync(repo.load))!.transactions
              .where((t) => t.payee == 'PAIN')
              .length;
      expect(await held(), 0);

      api.calls.clear();
      await _comeBack(tester);
      expect(await held(), 1);
      expect(api.calls, isEmpty);
      expect(notices.asked, 1);

      notices.tap(NoticeKind.review);
      await settle(tester);
      expect(find.text('6 opérations en attente'), findsOneWidget);
      notices.tap(NoticeKind.bank);
      await settle(tester);
      expect(find.text('Banque Populaire'), findsWidgets);
    },
    prepare: (r) async {
      repo = r;
      await _connect(r);
    },
    overrides: [bankApiProvider.overrideWithValue((_) => api)],
  );

  testApp(
    'a window out of focus tells of what its own sync brings',
    _desktop,
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      api.lines = {
        'uid-courant': [
          const StatementLine(date: '2026-12-20', amount: -950, label: 'PAIN'),
        ],
      };
      clock = DateTime(2026, 12, 20, 9);
      await tester.pump(bankCheckEvery);
      await settle(tester);
      expect(notices.shown.single.title, '1 nouvelle opération à valider');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
    },
    platform: TargetPlatform.linux,
    prepare: (r) async {
      repo = r;
      await _connect(r);
    },
    overrides: [bankApiProvider.overrideWithValue((_) => api)],
  );

  testApp('the settings say when the system blocks them', _phone, (
    tester,
  ) async {
    // Without a bank, nothing gave a reason to ask.
    expect(notices.asked, 0);
    expect(notices.regular, [false]);
    notices
      ..granted = false
      ..answer = false;
    await tapOn(tester, find.text('Plus'));
    await tapOn(tester, find.text(l10n.noticesTitle));
    expect(find.text(l10n.noticesBlocked), findsOneWidget);
    await tapOn(tester, find.text(l10n.noticesAllow));
    expect((notices.asked, notices.settings), (1, 0));
    await tapOn(tester, find.text(l10n.noticesAllow));
    expect((notices.asked, notices.settings), (1, 1));

    notices.granted = true;
    await _leave(tester);
    await _comeBack(tester);
    expect(find.text(l10n.noticesBlocked), findsNothing);

    await tapOn(tester, find.text(l10n.noticesReviewDesc));
    expect(
      (await tester.runAsync(testDevice.preferences))!['notices_review'],
      'false',
    );
  });

  testApp(
    'the notification of the sync is hidden apart from the others',
    _phone,
    (tester) async {
      await tapOn(tester, find.text('Plus'));
      await tapOn(tester, find.text(l10n.noticesTitle));
      expect(find.text(l10n.noticesSyncDesc), findsOneWidget);
      await tapOn(tester, find.text(l10n.commonHide));
      expect((notices.syncSettings, notices.settings), (1, 0));

      notices.sync = false;
      await _leave(tester);
      await _comeBack(tester);
      expect(find.text(l10n.noticesSyncHidden), findsOneWidget);
      expect(find.text(l10n.commonShow), findsOneWidget);
    },
  );

  testApp(
    'nothing shows of the notification of the sync without one',
    _desktop,
    (tester) async {
      notices.sync = null;
      await tapOn(tester, find.text('Réglages'));
      await tapOn(tester, find.text(l10n.noticesTitle));
      expect(find.text(l10n.noticesReviewDesc), findsOneWidget);
      expect(find.text(l10n.syncBackgroundChannel), findsNothing);
    },
    platform: TargetPlatform.linux,
  );
}
