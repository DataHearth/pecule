import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../budget/budget_math.dart';
import '../data/budget_files.dart';
import '../data/budget_repository.dart';
import '../data/database.dart';
import '../data/device_database.dart';
import '../data/journal.dart';
import '../import/bank_sync.dart';
import '../l10n/l10n.dart';
import 'bank_sync.dart';
import 'notices.dart';
import 'preferences.dart';
import 'providers.dart';

/// Tells the user, through the notifications of the system, what happens while
/// the app is not in front of them: bank lines to review, whether this device
/// read them or another one sent them, and banks whose access runs out.
class News with WidgetsBindingObserver {
  News(this._ref);

  final Ref _ref;

  /// While the app is in front, the screens say it all.
  var _away = false;

  /// The lines that already waited for a review when the app left the front.
  /// Null until the budget is read.
  Set<String>? _seen;

  /// Those told of since.
  var _told = const <String>{};
  var _shown = false;

  /// What the system was last asked, see [_settle].
  bool? _regular;
  Future<void> _turn = Future.value();

  Notices? get _notices => _ref.read(noticesProvider);
  Preferences get _prefs => _ref.read(prefsProvider);

  /// Follows the app from now on. Only for one with screens.
  void start() {
    final notices = _notices;
    if (notices == null) return;
    WidgetsBinding.instance.addObserver(this);
    notices.onLook = look;
    // Through the container: a provider that no widget listens to would hear
    // of nothing.
    final heard = [
      _ref.container.listen(budgetDataProvider, (_, _) => unawaited(_tell())),
      _ref.container.listen(
        _readsBanksProvider,
        (_, _) => unawaited(_settle()),
        fireImmediately: true,
      ),
    ];
    _ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      for (final subscription in heard) {
        subscription.close();
      }
      if (notices.onLook == look) notices.onLook = null;
    });
    unawaited(_quietly(() => notices.withdraw(NoticeKind.review)));
    unawaited(_quietly(notices.declare));
  }

  // A window that lost the focus may be out of sight, on another workspace. A
  // phone also turns inactive under its own dialogs.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final desktop = switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => false,
      _ => true,
    };
    switch (state) {
      case AppLifecycleState.resumed:
        _away = false;
        _seen = null;
        _told = const {};
        if (_shown) {
          _shown = false;
          unawaited(_quietly(() => _notices!.withdraw(NoticeKind.review)));
        }
        // The system may allow them only since.
        unawaited(_settle());
      case AppLifecycleState.paused:
        leave();
      case AppLifecycleState.inactive || AppLifecycleState.hidden when desktop:
        leave();
      default:
        break;
    }
  }

  /// The app is no longer in front of the user.
  void leave() {
    if (_away) return;
    _away = true;
    final data = _ref.read(budgetDataProvider).value;
    if (data != null) _seen = _waiting(data);
  }

  static Set<String> _waiting(BudgetData data) => {
    for (final line in awaitingReview(data)) line.id,
  };

  Future<void> _quietly(Future<void> Function() work) async {
    try {
      await work();
    } catch (error) {
      debugPrint('News: $error');
    }
  }

  /// Has the system wake the app up to read the banks, while there is a point.
  Future<void> _settle() => _quietly(() async {
    final notices = _notices!;
    final reads = _ref.read(_readsBanksProvider);
    if (reads == null) return;
    final regular = reads && await notices.allowed();
    if (!_ref.mounted || regular == _regular) return;
    _regular = regular;
    await notices.lookRegularly(regular);
  });

  /// Asks the user to allow the notifications. Returns whether they are.
  Future<bool> ask() async {
    var allowed = false;
    await _quietly(() async {
      await _ref
          .read(preferencesProvider.notifier)
          .set('notices_asked', 'true');
      allowed = await _notices!.ask();
    });
    await _settle();
    return allowed;
  }

  /// Reads the banks that are due and tells what comes out of it, unless the
  /// app is in front: it then does so by itself.
  Future<void> look() => _quietly(() async {
    if (!_away || !await _notices!.allowed()) return;
    if (_prefs.noticesReview) {
      final brought = await _ref.read(bankSyncProvider).readAhead();
      if (_ref.mounted) await _tell(brought: brought);
    }
    if (_ref.mounted) await tellBanks();
  });

  /// Tells of the lines that arrived since the app left the front, when there
  /// are some it did not tell of yet: a notification that the user swiped away
  /// only comes back for more. [brought] says that there are, among those the
  /// budget does not hold yet.
  Future<void> _tell({bool brought = false}) =>
      _turn = _turn.then((_) => _quietly(() => _tellNow(brought)));

  Future<void> _tellNow(bool brought) async {
    if (!_ref.mounted || !_prefs.noticesReview) return;
    final data = _ref.read(budgetDataProvider).value;
    if (!_away || data == null) return;
    final seen = _seen ??= _waiting(data);
    final arrived = [
      for (final line in awaitingReview(data))
        if (!seen.contains(line.id)) line,
    ];
    final fresh = arrived.any((line) => !_told.contains(line.id));
    if (!fresh && !brought && !_shown) return;
    final held = await _ref.read(bankSyncProvider).held();
    if (!_ref.mounted || !_away) return;
    final count = arrived.length + held.length;
    if (count == 0) {
      // Reviewed on another device meanwhile.
      if (_shown) await _notices!.withdraw(NoticeKind.review);
      _shown = false;
      return;
    }
    if (!fresh && !brought) return;
    _told = {for (final line in arrived) line.id};
    final into = {for (final line in arrived) line.accountId, ...held};
    _shown = true;
    await _notices!.show((
      kind: NoticeKind.review,
      tag: '',
      title: l10n.noticesReviewTitle(count),
      text: [
        for (final account in data.accounts)
          if (into.contains(account.id)) account.name,
      ].join(', '),
    ));
  }

  /// Tells once that the access to a bank ends soon, and once that it ended,
  /// unless the app is in front.
  Future<void> tellBanks() => _quietly(() async {
    final notices = _notices;
    if (notices == null || !_away || !_prefs.noticesBanks) return;
    if (!await notices.allowed()) return;
    // Without the application, there is nothing to renew from here.
    if (!(await _ref.read(deviceDatabaseProvider).bankApp()).complete) return;
    final repo = await _ref.read(repositoryProvider.future);
    final now = _ref.read(clockProvider)();
    for (final connection in (await repo.load()).bankConnections) {
      final days = consentDaysLeft(connection, now);
      if (connection.deleted ||
          connection.sessionId == null ||
          days == null ||
          days > bankRenewNotice) {
        continue;
      }
      final what = '${connection.validUntil}|${days == 0 ? 'over' : 'soon'}';
      if (await repo.wasTold(connection.id, what)) continue;
      await notices.show((
        kind: NoticeKind.bank,
        tag: connection.id,
        title: l10n.noticesBankTitle(connection.bank),
        text: days == 0 ? l10n.noticesBankOver : l10n.noticesBankSoon(days),
      ));
      await repo.setTold(connection.id, what);
    }
  });
}

/// Started by the shell.
final newsProvider = Provider<News>(News.new);

/// Whether this device has banks to read in the background, and something to
/// tell of them. Null until all of it is read.
final _readsBanksProvider = Provider<bool?>((ref) {
  final wanted = ref.watch(
    preferencesProvider.select(
      (p) => switch (p.value) {
        final prefs? => prefs.noticesReview || prefs.noticesBanks,
        null => null,
      },
    ),
  );
  final app = ref.watch(bankAppProvider.select((a) => a.value?.complete));
  final banks = ref.watch(
    budgetDataProvider.select(
      (data) => data.value?.bankConnections.any(
        (c) =>
            !c.deleted &&
            c.sessionId != null &&
            frequencyOf(c.frequency) != BankFrequency.manual,
      ),
    ),
  );
  if (wanted == null || app == null || banks == null) return null;
  return wanted && app && banks;
});

/// What the system starts when it wakes the app up without its screens: reads
/// the banks of the budget the app opens on, and tells of what they answer. It
/// leaves the budget as it is, see [BankSync.readAhead].
Future<void> lookAtBanks(
  DeviceDatabase device,
  BudgetFiles files, {
  required void Function(Preferences prefs) onPreferences,
  List<Override> overrides = const [],
}) async {
  final home = await device.home();
  final ready = (await device.budgets()).any(
    (b) => b.id == home && b.state == BudgetState.ready,
  );
  // Opening a file that is gone would create an empty budget in its place.
  if (!ready || !await files.exists(home!)) return;
  final db = AppDatabase(files.open(home));
  try {
    // Not the one of the app, which may repair what earlier versions wrote.
    final repo = BudgetRepository(db, await Journal.open(db));
    final container = ProviderContainer(
      overrides: [
        deviceDatabaseProvider.overrideWithValue(device),
        databaseProvider.overrideWithValue(db),
        repositoryProvider.overrideWith((ref) => repo),
        ...overrides,
      ],
      retry: (_, _) => null,
    );
    try {
      onPreferences(await container.read(preferencesProvider.future));
      // Without anything that listens to it, it would not even be read.
      await container.listen(budgetDataProvider.future, (_, _) {}).read();
      final news = container.read(newsProvider)..leave();
      await news.look();
    } finally {
      container.dispose();
    }
  } finally {
    await db.closeWhenIdle();
  }
}
