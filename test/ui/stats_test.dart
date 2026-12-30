import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pecule/budget/account_types.dart';
import 'package:pecule/budget/period.dart';
import 'package:pecule/budget/settings.dart';
import 'package:pecule/core/money.dart';
import 'package:pecule/core/month.dart';
import 'package:pecule/l10n/l10n.dart';
import 'package:pecule/ui/labels.dart';
import 'package:pecule/ui/stats/charts.dart';
import 'package:pecule/ui/stats/stats_cards.dart';
import 'package:pecule/ui/stats/stats_export.dart';
import 'package:pecule/ui/stats/stats_period.dart';

import 'harness.dart';
import 'stats_history.dart';

const _phone = Size(390, 844);
const _tablet = Size(820, 1180);
const _desktop = Size(1280, 800);
const _december = Month(2026, 12);

Future<void> _openStats(WidgetTester tester, {bool desktop = false}) =>
    tapOn(tester, find.text(desktop ? 'Statistiques' : 'Stats').first);

Future<void> _ask(WidgetTester tester, String question) =>
    tapOn(tester, find.text(question));

/// Opens the « ⋯ » menu and takes [option].
Future<void> _option(WidgetTester tester, String option) async {
  await tapOn(tester, _label(l10n.statsOptions));
  await tapOn(tester, find.text(option));
}

/// Picks a period in the list the bar opens, by its name.
Future<void> _period(WidgetTester tester, String name) async {
  await tapOn(
    tester,
    find.descendant(of: find.byType(PeriodBar), matching: find.byType(Text)),
  );
  await tapOn(tester, find.text(name));
}

/// What the bar says of the months [from] to [to] of 2026.
String _months(int from, int to) =>
    Stats.range(MonthRange(Month(2026, from), Month(2026, to)));

Finder _label(String label) => find.bySemanticsLabel(label);

Finder _inCard(String text) =>
    find.descendant(of: find.byType(StatCardView), matching: find.text(text));

/// Scrolls the cards from top to bottom, so that every one is laid out.
Future<void> _scrollThrough(WidgetTester tester) async {
  final body = find.byWidgetPredicate(
    (w) => w is SingleChildScrollView && w.key is PageStorageKey<String>,
  );
  final position = tester
      .state<ScrollableState>(
        find.descendant(of: body, matching: find.byType(Scrollable)).first,
      )
      .position;
  position.jumpTo(0);
  await settle(tester);
  while (position.pixels < position.maxScrollExtent) {
    position.jumpTo(
      (position.pixels + position.viewportDimension / 2).clamp(
        0,
        position.maxScrollExtent,
      ),
    );
    await settle(tester);
  }
}

Future<TestGesture> _mouse(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  return mouse;
}

void main() {
  testApp('four questions, each answered from the journal', _phone, (
    tester,
  ) async {
    await _openStats(tester);
    expect(find.text(l10n.commonStatistics), findsOneWidget);
    expect(_inCard(l10n.statsAskHold), findsOneWidget);
    // Spent so far, the pace of the days gone by and the charges to come.
    expect(
      _inCard(l10n.statsHoldNo(formatEuros(25100), dayOfMonth(31))),
      findsOneWidget,
    );
    expect(_inCard(l10n.statsSpentTotal(formatEuros(158722))), findsOneWidget);
    await _scrollThrough(tester);
    expect(find.text(l10n.statsAskUnusual), findsOneWidget);
    expect(find.text(l10n.statsAskWorth), findsOneWidget);
  }, prepare: addHistory);

  testApp('a question opens, and back leads to the four of them', _phone, (
    tester,
  ) async {
    await _openStats(tester);
    await _ask(tester, l10n.statsWhere);
    expect(find.text(l10n.commonStatistics), findsNothing);
    expect(
      _inCard(l10n.statsCascadeLeft(formatEuros(136278), formatEuros(295000))),
      findsOneWidget,
    );
    await tapOn(tester, _label(l10n.commonBack));
    expect(find.text(l10n.commonStatistics), findsOneWidget);

    await _ask(tester, l10n.statsWhere);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text(l10n.commonStatistics), findsOneWidget);

    await _ask(tester, l10n.statsWhere);
    await _openStats(tester);
    expect(find.text(l10n.commonStatistics), findsOneWidget);
  }, prepare: addHistory);

  testApp('the period chosen holds for the whole page', _phone, (tester) async {
    await _openStats(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);

    await _period(tester, l10n.statsLastMonths(3));
    expect(find.text(_months(10, 12)), findsOneWidget);
    expect(_inCard(l10n.statsAskBudget), findsOneWidget);
    await _ask(tester, l10n.statsWhere);
    expect(find.text(_months(10, 12)), findsOneWidget);
    expect(
      _inCard(l10n.statsCascadeLeft(formatEuros(415407), formatEuros(885000))),
      findsOneWidget,
    );

    await tapOn(tester, _label(l10n.statsPreviousPeriod));
    expect(find.text(_months(7, 9)), findsOneWidget);
    await tapOn(tester, _label(l10n.statsNextPeriod));
    expect(find.text(_months(10, 12)), findsOneWidget);
    await _period(tester, l10n.commonThisMonth);
    expect(find.text('Décembre 2026'), findsOneWidget);
  }, prepare: addHistory);

  testApp('a period goes from one month to another', _phone, (tester) async {
    await _openStats(tester);
    await _period(tester, l10n.statsCustom);
    // No month from before the budget.
    await tester.tap(_label('Mars 2026'), warnIfMissed: false);
    await settle(tester);
    // The last month first: they are put back in order.
    await tapOn(tester, _label('Novembre 2026'));
    await tapOn(tester, _label('Août 2026'));
    await tapOn(tester, find.text(l10n.statsShowPeriod(_months(8, 11))));
    expect(find.text(_months(8, 11)), findsOneWidget);
    expect(_inCard(l10n.statsAskBudget), findsOneWidget);
  }, prepare: addHistory);

  testApp('a month gone by is told in the past, without estimates', _phone, (
    tester,
  ) async {
    await _openStats(tester);
    await tapOn(tester, _label(l10n.statsPreviousPeriod));
    expect(find.text('Novembre 2026'), findsOneWidget);
    await _ask(tester, l10n.statsAskHeld);
    await _scrollThrough(tester);
    expect(find.byType(Slider), findsNothing);
    expect(find.text(l10n.statsEstimate), findsNothing);
    expect(find.text(l10n.statsCash), findsNothing);
  }, prepare: addHistory);

  testApp('the view is kept when coming back to the screen', _phone, (
    tester,
  ) async {
    await _openStats(tester);
    await _period(tester, l10n.statsLastMonths(6));
    await _ask(tester, l10n.statsAskUnusual);
    await tapOn(tester, find.text('Budget'));
    await _openStats(tester);
    expect(find.text(l10n.statsAskUnusual), findsOneWidget);
    expect(find.text(_months(7, 12)), findsOneWidget);
  }, prepare: addHistory);

  testApp('a line of the spending shows its categories', _phone, (
    tester,
  ) async {
    await _openStats(tester);
    await _ask(tester, l10n.statsWhere);
    expect(_inCard('Restaurants'), findsNothing);
    await tapOn(tester, _inCard('Quotidien'));
    expect(_inCard('Restaurants'), findsOneWidget);
    expect(_inCard(formatEuros(22760)), findsOneWidget);
    await tapOn(tester, _inCard('Quotidien'));
    expect(_inCard('Restaurants'), findsNothing);
  }, prepare: addHistory);

  testApp('the spending of one account', _phone, (tester) async {
    await _openStats(tester);
    await _ask(tester, l10n.statsWhere);
    expect(_inCard('Propriétaire'), findsOneWidget);
    await _option(tester, l10n.commonAccount);
    await tapOn(tester, find.text('Visa Premier'));
    expect(_inCard('Propriétaire'), findsNothing);
    expect(find.textContaining('Visa Premier'), findsWidgets);
  }, prepare: addHistory);

  testApp('the charts give way to their tables', _tablet, (tester) async {
    await _openStats(tester);
    await _ask(tester, l10n.statsAskHold);
    expect(find.byType(LineChart), findsWidgets);
    await _option(tester, l10n.statsAsTables);
    expect(find.byType(LineChart), findsNothing);
    expect(find.byType(TableView), findsWidgets);
    await _option(tester, l10n.statsAsCharts);
    expect(find.byType(TableView), findsNothing);
  }, prepare: addHistory);

  testApp('spending less a day changes the end of the month', _phone, (
    tester,
  ) async {
    await _openStats(tester);
    await _ask(tester, l10n.statsAskHold);
    final no = l10n.statsHoldNo(formatEuros(25100), dayOfMonth(31));
    expect(_inCard(no), findsOneWidget);
    final slider = find.byType(Slider);
    await reveal(tester, slider);
    await tester.drag(slider, const Offset(-400, 0));
    await settle(tester);
    expect(_inCard(no), findsNothing);
    expect(find.textContaining('de marge'), findsOneWidget);
  }, prepare: addHistory);

  testApp(
    'the calendar starts its weeks on the day the budget says',
    _phone,
    (tester) async {
      await _openStats(tester);
      await _ask(tester, l10n.statsAskHold);
      double x(Finder f) => tester.getTopLeft(f).dx;
      // 1 December 2026 is a Tuesday: third column once weeks start on Sunday.
      final first = find.bySemanticsLabel(RegExp('^Mardi 1er'));
      final third = find.bySemanticsLabel(RegExp('^Mardi 8'));
      expect(x(first), closeTo(x(third), 1));
      final sunday = x(find.bySemanticsLabel(RegExp('^Dimanche 6')));
      final monday = x(find.bySemanticsLabel(RegExp('^Lundi 7')));
      expect(sunday, lessThan(monday));
      expect(x(first) - sunday, closeTo(2 * (monday - sunday), 1));
    },
    prepare: (repo) async {
      await addHistory(repo);
      await repo.setSetting(SettingKey.weekStart, 'sunday', label: 'Semaine');
    },
  );

  testApp('a day of the month is read from the calendar', _phone, (
    tester,
  ) async {
    await _openStats(tester);
    await _ask(tester, l10n.statsAskHold);
    final fifth = DateTime(2026, 12, 5);
    expect(
      find.text(Stats.heatRead(DateTime(2026, 12, 20), formatCents(0), 0)),
      findsOneWidget,
    );
    await tapOn(tester, _label(Stats.heatAria(fifth, formatCents(77800))));
    expect(
      find.text(Stats.heatRead(fifth, formatCents(77800), 2)),
      findsOneWidget,
    );
  }, prepare: addHistory);

  testApp(
    'a net worth that went below zero is drawn on both sides',
    _phone,
    (tester) async {
      await _openStats(tester);
      await _ask(tester, l10n.statsAskWorth);
      final spec = tester.widget<LineChart>(find.byType(LineChart).first).spec;
      expect(spec.solid.first.$2, lessThan(0));
      expect(spec.min, lessThan(spec.solid.first.$2));
      expect(spec.zero, isTrue);
    },
    prepare: (repo) async {
      await addHistory(repo);
      await repo.createAccount(
        'Prêt auto',
        kind: 'tracking',
        type: loanType,
        balance: -842000,
        today: DateTime(2026, 7, 1),
        loan: (rate: 3900, insurance: 650, other: null),
      );
    },
  );

  final saved = <(String, String)>[];
  testApp(
    'a question is exported as a CSV file',
    _phone,
    (tester) async {
      saved.clear();
      await _openStats(tester);
      await _ask(tester, l10n.statsWhere);
      await _option(tester, l10n.statsExport);

      final name = l10n.statsFile('depenses', _december.key);
      expect(saved.single.$1, name);
      expect(find.text(l10n.statsFileSaved(name)), findsOneWidget);
      final csv = saved.single.$2;
      expect(csv, startsWith('\uFEFF'));
      expect(csv, contains('\r\nLoyer;720,00;720,00\r\n'));
      expect(csv, contains('\r\n${l10n.statsWho}\r\n'));

      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.text(l10n.statsFileSaved(name)), findsNothing);
    },
    prepare: addHistory,
    overrides: [
      fileSaverProvider.overrideWithValue((name, content) async {
        saved.add((name, content));
        return name;
      }),
    ],
  );

  testApp(
    'a cancelled export says nothing',
    _phone,
    (tester) async {
      await _openStats(tester);
      await _option(tester, l10n.statsExport);
      expect(find.textContaining('enregistré'), findsNothing);
      expect(find.text(l10n.commonExportFailed), findsNothing);
    },
    overrides: [
      fileSaverProvider.overrideWithValue((name, content) async => null),
    ],
  );

  testApp(
    'a failed export says so',
    _phone,
    (tester) async {
      await _openStats(tester);
      await _option(tester, l10n.statsExport);
      expect(find.text(l10n.commonExportFailed), findsOneWidget);
    },
    overrides: [
      fileSaverProvider.overrideWithValue(
        (name, content) async => throw const FileSystemException('denied'),
      ),
    ],
  );

  testApp(
    'an empty budget says what is missing instead of drawing',
    _phone,
    (tester) async {
      Future<void> says(List<String> texts) async {
        await _scrollThrough(tester);
        for (final text in texts) {
          expect(find.text(text), findsWidgets, reason: text);
        }
        expect(find.byType(LineChart), findsNothing);
        expect(find.byType(ColumnChart), findsNothing);
        await scrollToTop(tester);
      }

      await _openStats(tester);
      await says([l10n.statsNoSpending, l10n.statsNoWorth]);
      for (final (question, texts) in [
        (l10n.statsAskHold, [l10n.statsNoCash]),
        (l10n.statsWhere, [l10n.statsNoFixed]),
        (l10n.statsAskUnusual, [l10n.statsNoHistory, l10n.statsNoIncome]),
        (l10n.statsAskWorth, [l10n.statsNoGoals, l10n.statsNoBuffer]),
      ]) {
        await _ask(tester, question);
        await says(texts);
        await tapOn(tester, _label(l10n.commonBack));
      }
    },
    seed: false,
    prepare: (repo) => repo.finishSetup(['Courant']),
  );

  testApp('every question fits a 320 px wide phone', const Size(320, 640), (
    tester,
  ) async {
    await _openStats(tester);
    for (final kind in [l10n.commonThisMonth, l10n.statsLastMonths(6)]) {
      await _period(tester, kind);
      await _scrollThrough(tester);
      await scrollToTop(tester);
      for (final question in [
        kind == l10n.commonThisMonth ? l10n.statsAskHold : l10n.statsAskBudget,
        l10n.statsWhere,
        l10n.statsAskUnusual,
        l10n.statsAskWorth,
      ]) {
        await _ask(tester, question);
        await _scrollThrough(tester);
        await _option(tester, l10n.statsAsTables);
        await _scrollThrough(tester);
        // Names may end in an ellipsis; a figure or a heading is never cut.
        final cells = tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(TableView),
            matching: find.byType(RichText),
          ),
        );
        for (final cell in cells) {
          if (cell.overflow == TextOverflow.ellipsis) continue;
          expect(
            cell.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(cell.size.width + 0.5),
            reason: cell.text.toPlainText(),
          );
        }
        await _option(tester, l10n.statsAsCharts);
        await tapOn(tester, _label(l10n.commonBack));
      }
    }
  }, prepare: addHistory);

  testApp(
    'a line chart follows the pointer and the arrow keys',
    _desktop,
    (tester) async {
      await _openStats(tester, desktop: true);
      await _ask(tester, l10n.statsAskHold);
      expect(find.byType(TipBox), findsNothing);

      final chart = tester.getRect(find.byType(LineChart).first);
      final start = Offset(chart.left + 1, chart.top + 60);
      final mouse = await _mouse(tester);
      await mouse.moveTo(start);
      await settle(tester);
      expect(find.text(l10n.statsAtDay(dayOfMonth(1))), findsOneWidget);

      await mouse.down(start);
      await mouse.up();
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      expect(find.text(l10n.statsAtDay(dayOfMonth(3))), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await settle(tester);
      expect(find.text(l10n.statsAtDay(dayOfMonth(2))), findsOneWidget);
    },
    platform: TargetPlatform.linux,
    prepare: addHistory,
  );

  testApp('a finger dragged along a chart reads it', _phone, (tester) async {
    await _openStats(tester);
    await _ask(tester, l10n.statsAskHold);
    await tester.ensureVisible(find.byType(LineChart).first);
    await settle(tester);
    expect(find.byType(TipBox), findsNothing);

    final chart = tester.getRect(find.byType(LineChart).first);
    final start = Offset(chart.left + 2, chart.top + 60);
    final finger = await tester.startGesture(start);
    await finger.moveBy(Offset(chart.width / 2 - 2, 0));
    await settle(tester);
    // Halfway through a 31-day month.
    expect(find.text(l10n.statsAtDay(dayOfMonth(16))), findsOneWidget);
    await finger.up();
    await settle(tester);
    expect(find.byType(TipBox), findsNothing);

    final still = await tester.startGesture(start);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(l10n.statsAtDay(dayOfMonth(1))), findsOneWidget);
    await still.up();
    await settle(tester);
    expect(find.byType(TipBox), findsNothing);
  }, prepare: addHistory);

  testApp('a finger held on a chart goes past today and back', _phone, (
    tester,
  ) async {
    await _openStats(tester);
    await _ask(tester, l10n.statsAskHold);
    await tester.ensureVisible(find.byType(LineChart).first);
    await settle(tester);

    final chart = tester.getRect(find.byType(LineChart).first);
    Offset at(int day) =>
        Offset(chart.left + chart.width * (day - 1) / 30, chart.top + 60);
    final finger = await tester.startGesture(at(4));
    // Far enough to be taken for a drag, which the first move only starts.
    await finger.moveTo(at(10));
    for (final day in [12, 15, 20, 24, 20, 8]) {
      await finger.moveTo(at(day));
      await settle(tester);
      expect(
        find.text(
          day > 20
              ? l10n.statsEstimateAt(day)
              : l10n.statsAtDay(dayOfMonth(day)),
        ),
        findsOneWidget,
        reason: '$day',
      );
    }
    await finger.up();
  }, prepare: addHistory);

  testApp(
    'a column and a day of the calendar are read under the mouse',
    _desktop,
    (tester) async {
      await _openStats(tester, desktop: true);
      await _ask(tester, l10n.statsAskHold);
      final mouse = await _mouse(tester);
      final fifth = DateTime(2026, 12, 5);
      await mouse.moveTo(
        tester.getCenter(_label(Stats.heatAria(fifth, formatCents(77800)))),
      );
      await settle(tester);
      expect(
        find.text(Stats.heatRead(fifth, formatCents(77800), 2)),
        findsOneWidget,
      );

      await tapOn(tester, _label(l10n.commonBack));
      await _ask(tester, l10n.statsAskUnusual);
      await reveal(tester, find.byType(ColumnChart));
      await settle(tester);
      expect(find.byType(TipBox), findsNothing);
      final columns = tester.getRect(find.byType(ColumnChart));
      await mouse.moveTo(Offset(columns.right - 20, columns.bottom - 50));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byType(TipBox),
          matching: find.text('Décembre 2026'),
        ),
        findsOneWidget,
      );
    },
    platform: TargetPlatform.linux,
    prepare: addHistory,
  );

  testApp('the charts of the home open their question', _phone, (tester) async {
    await _openStats(tester);
    await tapOn(tester, find.byType(LineChart).first);
    expect(find.text(l10n.commonStatistics), findsNothing);
    expect(find.byType(Slider), findsOneWidget);
  }, prepare: addHistory);
}
