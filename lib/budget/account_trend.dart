import 'dart:math' as math;

import '../core/month.dart';
import '../data/database.dart';
import 'account_types.dart';
import 'budget_math.dart';
import 'stats.dart';

/// How many days the daily curve of an account goes back, and looks ahead.
const trendDays = 30;

/// Over how many days the pace of an account is measured: long enough that
/// one large purchase does not pass for a habit.
const _paceDays = 90;

/// What came in and went out of an account over some days.
typedef Flow = ({int inflow, int outflow});

/// The last trend worked out, kept while nothing it depends on changes: it
/// reads the whole budget, and most of what redraws a screen changes nothing
/// of it.
class AccountTrendCache {
  ({BudgetData data, String account, DateTime day, AccountTrend? trend})? _held;

  AccountTrend? of(BudgetData data, AccountRow account, DateTime now) {
    final day = DateTime(now.year, now.month, now.day);
    if (_held case final held?
        when identical(held.data, data) &&
            held.account == account.id &&
            held.day == day) {
      return held.trend;
    }
    final trend = AccountTrend.of(data, account, now);
    _held = (data: data, account: account.id, day: day, trend: trend);
    return trend;
  }
}

/// Where an account comes from, and where it goes.
class AccountTrend {
  const AccountTrend({
    required this.account,
    required this.today,
    required this.past,
    required this.month,
    required this.before,
    this.ends = const [],
    this.put = 0,
    this.outlook,
    this.setAside,
  });

  final AccountRow account;
  final DateTime today;

  /// The balance at the end of each day, through today: [trendDays] back, or
  /// from its first transaction when it is younger.
  final List<int> past;

  /// The month so far, and the one before through the same day, transfers
  /// included.
  final Flow month;
  final Flow before;

  /// For money put away, which moves by the month: the balance at the end of
  /// each of the last twelve, the running one as it is today. Empty for the
  /// other accounts, and until there are two.
  final List<(Month, int)> ends;

  /// What was transferred to the account since the first of [ends].
  final int put;

  /// Null when nothing tells what comes next.
  final Outlook? outlook;

  /// For a card, what its category holds to pay it back.
  final int? setAside;

  int get balance => past.last;

  /// What changed over [ends], or over [past] without them.
  int get change =>
      ends.isEmpty ? balance - past.first : ends.last.$2 - ends.first.$2;

  /// The last day of the month before that [before] counts.
  DateTime get beforeDay => _sameDayBefore(today);

  /// Null for a loan, which has its own page, and for an account without any
  /// transaction yet.
  static AccountTrend? of(BudgetData data, AccountRow account, DateTime now) {
    if (account.type == loanType) return null;
    final today = DateTime(now.year, now.month, now.day);
    final key = dayKey(today);
    final lines = [
      for (final t in data.transactions)
        if (!t.deleted &&
            t.accountId == account.id &&
            t.date != null &&
            t.date!.compareTo(key) <= 0)
          t,
    ];
    if (lines.isEmpty) return null;
    final first = parseDay(
      lines.map((t) => t.date!).reduce((a, b) => a.compareTo(b) < 0 ? a : b),
    );
    final age = daysBetween(first, today);

    final days = math.min(trendDays, age);
    final changes = List.filled(days + 1, 0);
    for (final t in lines) {
      final i = days - daysBetween(parseDay(t.date!), today);
      changes[math.max(0, i)] += t.amount;
    }
    var running = 0;
    final past = [for (final change in changes) running += change];

    final kept = account.type == savingsType || account.kind == 'tracking';
    final ends = kept ? _monthEnds(lines, first, today) : <(Month, int)>[];
    final since = ends.isEmpty ? null : dayKey(lastDay(ends.first.$1));

    final previous = _sameDayBefore(today);
    return AccountTrend(
      account: account,
      today: today,
      past: past,
      month: _flow(lines, firstDay(Month.of(today)), today),
      before: _flow(lines, firstDay(Month.of(previous)), previous),
      ends: ends,
      put: since == null
          ? 0
          : lines
                .where(
                  (t) => t.transferId != null && t.date!.compareTo(since) > 0,
                )
                .fold(0, (sum, t) => sum + t.amount),
      // Cash is topped up when it runs out, and money put away has no pace.
      outlook: account.kind == 'cash' && !kept && account.type != cashType
          ? Outlook._of(data, account.id, today, math.min(age + 1, _paceDays))
          : null,
      setAside: account.kind == 'credit'
          ? _setAside(data, account.id, today)
          : null,
    );
  }
}

/// What the scheduled transactions and the usual pace make of an account
/// over the next [trendDays] days.
class Outlook {
  const Outlook({required this.balance, required this.events});

  /// Day by day; today is 0.
  final List<int> balance;
  final List<List<CashEvent>> events;

  static Outlook? _of(BudgetData data, String id, DateTime today, int over) {
    final from = DateTime(today.year, today.month, today.day - over + 1);
    final spent = spentBetween(
      spendingLines(data).where((l) => l.accountId == id && !l.fixed),
      from,
      today,
    );
    final ahead = cashForecast(
      data,
      id,
      today,
      pace: math.max(0, (spent / over).round()),
      days: trendDays,
    );
    final known = spent > 0 || ahead.events.any((day) => day.isNotEmpty);
    return known ? Outlook(balance: ahead.balance, events: ahead.events) : null;
  }

  /// The day it is lowest, the first one of them.
  int get lowAt => balance.indexOf(balance.reduce(math.min));

  int get low => balance[lowAt];

  /// The first day it is below zero, or null.
  int? get underAt => _where((v) => v < 0);

  /// For an account below zero today, the day it no longer is.
  int? get backAt => _where((v) => v >= 0);

  int? _where(bool Function(int) test) {
    final i = balance.indexWhere(test);
    return i < 0 ? null : i;
  }

  /// The next time money comes in, and from whom.
  ({int day, String payee})? get income {
    for (final (i, day) in events.indexed) {
      for (final e in day) {
        if (e.amount > 0) return (day: i, payee: e.payee);
      }
    }
    return null;
  }
}

/// The same day a month earlier, or the last one of a shorter month.
DateTime _sameDayBefore(DateTime today) {
  final previous = Month.of(today).previous;
  return DateTime(
    previous.year,
    previous.month,
    math.min(today.day, daysIn(previous)),
  );
}

/// The app writes the opening balance and the adjustments itself: no money
/// moves with them.
Flow _flow(List<TransactionRow> lines, DateTime from, DateTime through) {
  final (first, last) = (dayKey(from), dayKey(through));
  final counted = lines.where(
    (t) =>
        t.date!.compareTo(first) >= 0 &&
        t.date!.compareTo(last) <= 0 &&
        t.payee != openingPayee &&
        t.payee != adjustmentPayee,
  );
  return (
    inflow: counted
        .where((t) => t.amount > 0)
        .fold(0, (sum, t) => sum + t.amount),
    outflow: counted
        .where((t) => t.amount < 0)
        .fold(0, (sum, t) => sum - t.amount),
  );
}

List<(Month, int)> _monthEnds(
  List<TransactionRow> lines,
  DateTime first,
  DateTime today,
) {
  final months = [
    for (final m in monthsUpTo(Month.of(today), 13))
      if (!lastDay(m).isBefore(first)) m,
  ];
  if (months.length < 2) return const [];
  final keys = [for (final m in months) dayKey(lastDay(m))];
  final totals = List.filled(months.length, 0);
  for (final t in lines) {
    // The first month whose end counts it; what is older counts in all.
    totals[keys.indexWhere((end) => t.date!.compareTo(end) <= 0)] += t.amount;
  }
  var running = 0;
  return [for (final (i, m) in months.indexed) (m, running += totals[i])];
}

int? _setAside(BudgetData data, String accountId, DateTime today) =>
    computeBudget(data, budgetMonthOf(today, monthStartDay(data))).categories
        .where((l) => l.category.accountId == accountId)
        .firstOrNull
        ?.available;
