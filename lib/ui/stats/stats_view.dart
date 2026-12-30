import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../budget/period.dart';

/// The four questions the statistics answer, each with a page of its own.
enum Question { month, spending, unusual, worth }

const _keep = Object();

/// What the statistics show: kept for the session, so that leaving the
/// screen and coming back finds it as it was.
@immutable
class StatsView {
  const StatsView({
    this.question,
    this.period = const StatsPeriod(PeriodKind.month),
    this.account,
    this.tables = false,
    this.opened,
    this.day,
    this.allCharges = false,
    this.allTrends = false,
    this.perDay,
    this.alert = 50000,
    this.gainShift = 0,
    this.repayShift = 0,
  });

  /// The question opened; null for the four of them.
  final Question? question;
  final StatsPeriod period;

  /// The account the spending is narrowed to; null for all.
  final String? account;

  /// Shows the figures of the charts in their place.
  final bool tables;

  /// The line of the cascade opened on what it holds.
  final String? opened;

  /// The day read in the calendar of the month.
  final int? day;

  final bool allCharges;
  final bool allTrends;

  /// What is spent each day until the end of the month, when tried out; null
  /// for the pace so far.
  final int? perDay;

  /// The balance the cash forecast warns under.
  final int alert;

  /// Adjustments to what is saved and paid back each month.
  final int gainShift;
  final int repayShift;

  StatsView copyWith({
    Object? question = _keep,
    StatsPeriod? period,
    Object? account = _keep,
    bool? tables,
    Object? opened = _keep,
    Object? day = _keep,
    bool? allCharges,
    bool? allTrends,
    Object? perDay = _keep,
    int? alert,
    int? gainShift,
    int? repayShift,
  }) => StatsView(
    question: question == _keep ? this.question : question as Question?,
    period: period ?? this.period,
    account: account == _keep ? this.account : account as String?,
    tables: tables ?? this.tables,
    opened: opened == _keep ? this.opened : opened as String?,
    day: day == _keep ? this.day : day as int?,
    allCharges: allCharges ?? this.allCharges,
    allTrends: allTrends ?? this.allTrends,
    perDay: perDay == _keep ? this.perDay : perDay as int?,
    alert: alert ?? this.alert,
    gainShift: gainShift ?? this.gainShift,
    repayShift: repayShift ?? this.repayShift,
  );
}

class StatsViewNotifier extends Notifier<StatsView> {
  @override
  StatsView build() => const StatsView();

  /// What was tried on a page does not stay on it: its answer would no longer
  /// be the one the home gives.
  void open(Question? question) => state = state.copyWith(
    question: question,
    opened: null,
    day: null,
    perDay: null,
  );

  void period(StatsPeriod period) => state = state.copyWith(
    period: period,
    opened: null,
    day: null,
    perDay: null,
  );

  void change(StatsView Function(StatsView view) edit) => state = edit(state);
}

final statsViewProvider = NotifierProvider<StatsViewNotifier, StatsView>(
  StatsViewNotifier.new,
);
