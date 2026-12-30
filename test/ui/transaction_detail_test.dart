import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pecule/budget/budget_math.dart';
import 'package:pecule/budget/transaction_facts.dart';
import 'package:pecule/core/money.dart';
import 'package:pecule/l10n/l10n.dart';
import 'package:pecule/ui/accounts/register_rows.dart';
import 'package:pecule/ui/accounts/transaction_detail.dart';
import 'package:pecule/ui/labels.dart';

import 'harness.dart';
import 'stats_history.dart';

const _phone = Size(390, 2400);

Future<void> _open(WidgetTester tester, String payee) async {
  await tapOn(tester, find.text(l10n.commonAccounts));
  await tapOn(tester, find.text('Visa Premier'));
  await tapOn(tester, find.text(payee).first);
}

void main() {
  testApp('a transaction is compared with the usual and its category', _phone, (
    tester,
  ) async {
    await _open(tester, 'Le Petit Bistrot');
    final detail = find.byType(TransactionDetail);
    expect(detail, findsOneWidget);
    expect(find.text(formatCents(-4850)), findsOneWidget);
    expect(find.text(l10n.detailHabit(Habit.less.name)), findsOneWidget);
    expect(find.text(l10n.detailUsual(5, formatEuros(5528))), findsOneWidget);
    expect(find.text(l10n.detailYear(6, formatEuros(32490))), findsOneWidget);
    expect(find.textContaining('Restaurants en décembre'), findsOneWidget);
    expect(find.text(statusLabel(CategoryStatus.over)), findsOneWidget);
    await tapOn(tester, find.bySemanticsLabel(l10n.commonBack));
    expect(detail, findsNothing);
  }, prepare: addHistory);

  testApp('it is filed, changed and deleted from its detail', _phone, (
    tester,
  ) async {
    await _open(tester, 'Le Petit Bistrot');
    await tapOn(tester, find.text('Restaurants'));
    await tapOn(tester, find.text('Courses').last);
    expect(
      find.text(l10n.registerCategoryFor('Le Petit Bistrot')),
      findsNothing,
    );
    expect(find.text('Courses'), findsOneWidget);
    expect(find.text('Restaurants'), findsNothing);

    await tapOn(tester, find.bySemanticsLabel(l10n.commonEdit));
    expect(find.text(l10n.transactionEditTitle), findsOneWidget);
    await typeAmount(tester, '5');
    await tapOn(tester, find.text(l10n.commonSave));
    expect(find.byType(TransactionDetail), findsOneWidget);
    expect(find.text(formatCents(-500)), findsOneWidget);

    await tapOn(
      tester,
      find.bySemanticsLabel(l10n.registerActions('Le Petit Bistrot')).last,
    );
    expect(find.text(l10n.registerSelect), findsNothing);
    await tapOn(tester, find.text(l10n.commonDelete));
    expect(find.byType(TransactionDetail), findsNothing);
    expect(find.text('Le Petit Bistrot'), findsNothing);
  });

  testApp('a payee met once has nothing to compare with', _phone, (
    tester,
  ) async {
    await _open(tester, 'Chez Fonfon');
    expect(find.text(l10n.detailFirst), findsOneWidget);
    expect(find.text(l10n.detailAddNote), findsOneWidget);
  });

  testApp(
    'on a desktop the line being edited leads to its detail',
    const Size(1280, 900),
    (tester) async {
      await tapOn(tester, find.text('Visa Premier').first);
      await tapOn(tester, find.text('Le Petit Bistrot').first);
      expect(find.byType(TransactionDetail), findsNothing);
      await tapOn(tester, find.text(l10n.detailOpen));
      expect(find.byType(TransactionDetail), findsOneWidget);
      expect(find.text(l10n.detailHabit(Habit.less.name)), findsOneWidget);
      await tapOn(
        tester,
        find.descendant(
          of: find.byType(TransactionDetail),
          matching: find.text('Restaurants'),
        ),
      );
      await tapOn(tester, find.text('Courses').last);
      await tapOn(tester, find.bySemanticsLabel(l10n.commonClose));
      expect(
        find.descendant(
          of: find.byType(InlineEditor),
          matching: find.text('Courses'),
        ),
        findsOneWidget,
        reason: 'the line being edited follows',
      );
      expect(find.byType(TransactionDetail), findsNothing);
    },
    prepare: addHistory,
    platform: TargetPlatform.linux,
  );
}
