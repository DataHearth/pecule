import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/l10n.dart';

/// What a notification is about, which is also where a tap on it leads.
enum NoticeKind {
  /// Bank lines wait for a review.
  review,

  /// The access to a bank runs out.
  bank,
}

/// A notification. It takes the place of the one of the same [kind] and [tag].
typedef Notice = ({NoticeKind kind, String tag, String title, String text});

/// The notifications of the system.
abstract interface class Notices {
  /// Whether the system shows those of the app.
  Future<bool> allowed();

  /// Asks the user to allow them, where the system wants it and still lets the
  /// app ask. Returns [allowed].
  Future<bool> ask();

  /// Leads to the place where the system allows them.
  Future<void> openSettings();

  /// Tells the system every kind there is, for the user to set each apart there
  /// without waiting for a first one.
  Future<void> declare();

  /// Whether the system shows the one that stays while the other devices can
  /// sync with this one. Null where there is none, or where it only goes with
  /// all the others.
  Future<bool?> syncAllowed();

  /// Leads to the place where the system shows or hides that one: Android
  /// leaves it to the user alone.
  Future<void> openSyncSettings();

  Future<void> show(Notice notice);

  /// Takes back those of [kind] still on display.
  Future<void> withdraw(NoticeKind kind);

  /// Has the system call [onLook], or start `lookInBackground` when the app is
  /// gone, now and then. Does nothing where only an open app runs.
  Future<void> lookRegularly(bool on);

  /// Whether [lookRegularly] does anything.
  bool get looksWhenClosed;

  abstract Future<void> Function()? onLook;

  /// The notifications tapped, from the one that opened the app on.
  Stream<NoticeKind> get opened;
}

/// Null where the app shows none. Overridden in tests.
final noticesProvider = Provider<Notices?>(
  (ref) => switch (defaultTargetPlatform) {
    TargetPlatform.android => AndroidNotices(),
    TargetPlatform.linux => LinuxNotices(),
    _ => null,
  },
);

/// Answered by Notices.kt.
class AndroidNotices implements Notices {
  AndroidNotices() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'look':
          await onLook?.call();
        case 'opened':
          await _take();
        default:
          throw MissingPluginException();
      }
    });
  }

  static const _channel = MethodChannel('io.github.datahearth.pecule/notices');

  late final _opened = StreamController<NoticeKind>.broadcast(onListen: _take);

  @override
  Future<void> Function()? onLook;

  @override
  bool get looksWhenClosed => true;

  @override
  Stream<NoticeKind> get opened => _opened.stream;

  /// Kept by the activity until someone listens: the app may still be starting
  /// when it is told.
  Future<void> _take() async {
    if (!_opened.hasListener) return;
    final name = await _channel.invokeMethod<String>('takeOpened');
    final kind = NoticeKind.values.where((k) => k.name == name).firstOrNull;
    if (kind != null) _opened.add(kind);
  }

  @override
  Future<bool> allowed() async =>
      (await _channel.invokeMethod<bool>('allowed'))!;

  @override
  Future<bool> ask() async => (await _channel.invokeMethod<bool>('ask'))!;

  @override
  Future<void> openSettings() async {
    await declare();
    await _channel.invokeMethod<void>('openSettings');
  }

  @override
  Future<void> declare() => declareChannels();

  /// Creates the channels of the notifications, or renames them in the language
  /// of the moment. One has to exist before a notification goes through it.
  static Future<void> declareChannels() => _channel.invokeMethod('declare', [
    for (final kind in NoticeKind.values)
      {
        'id': kind.name,
        'name': switch (kind) {
          NoticeKind.review => l10n.commonToReview,
          NoticeKind.bank => l10n.noticesBanks,
        },
        'description': switch (kind) {
          NoticeKind.review => l10n.noticesReviewDesc,
          NoticeKind.bank => l10n.noticesBanksDesc,
        },
      },
    {
      'id': 'background_sync',
      'name': l10n.syncBackgroundChannel,
      'description': l10n.noticesSyncDesc,
    },
  ]);

  @override
  Future<bool?> syncAllowed() => _channel.invokeMethod('syncAllowed');

  @override
  Future<void> openSyncSettings() async {
    await declare();
    await _channel.invokeMethod<void>('openSyncSettings');
  }

  @override
  Future<void> show(Notice notice) async {
    await declare();
    await _channel.invokeMethod<void>('show', {
      'kind': notice.kind.name,
      'tag': notice.tag,
      'title': notice.title,
      'text': notice.text,
    });
  }

  @override
  Future<void> withdraw(NoticeKind kind) =>
      _channel.invokeMethod('withdraw', kind.name);

  @override
  Future<void> lookRegularly(bool on) =>
      _channel.invokeMethod('lookRegularly', on);

  /// Lets go of the engine that `lookInBackground` runs in.
  static Future<void> looked() => _channel.invokeMethod('looked');
}

/// Goes through the notification server of the desktop, over D-Bus.
class LinuxNotices implements Notices {
  /// Answered by my_application.cc.
  static const _window = MethodChannel('io.github.datahearth.pecule/window');
  static const _name = 'org.freedesktop.Notifications';

  late final _server = DBusRemoteObject(
    DBusClient.session(),
    name: _name,
    path: DBusObjectPath('/org/freedesktop/Notifications'),
  );
  final _opened = StreamController<NoticeKind>.broadcast();

  /// What the server calls those shown.
  final _shown = <(NoticeKind, String), int>{};

  /// What lets the window take the focus, by notification.
  final _tokens = <int, String>{};
  var _listening = false;

  @override
  Future<void> Function()? onLook;

  @override
  bool get looksWhenClosed => false;

  @override
  Stream<NoticeKind> get opened => _opened.stream;

  @override
  Future<bool> allowed() async => true;

  @override
  Future<bool> ask() async => true;

  @override
  Future<void> openSettings() async {}

  @override
  Future<void> declare() async {}

  @override
  Future<bool?> syncAllowed() async => null;

  @override
  Future<void> openSyncSettings() async {}

  @override
  Future<void> lookRegularly(bool on) async {}

  void _listen() {
    if (_listening) return;
    _listening = true;
    void on(String signal, void Function(int id, List<DBusValue> values) then) {
      DBusRemoteObjectSignalStream(
        object: _server,
        interface: _name,
        name: signal,
      ).listen((s) => then(s.values.first.asUint32(), s.values));
    }

    // Comes right before the action, from the servers that know of it.
    on('ActivationToken', (id, values) {
      if (_shown.containsValue(id)) _tokens[id] = values[1].asString();
    });
    on('ActionInvoked', (id, _) => unawaited(_open(id)));
    on('NotificationClosed', (id, _) {
      _shown.removeWhere((_, shown) => shown == id);
    });
  }

  Future<void> _open(int id) async {
    final kind = _shown.entries.where((e) => e.value == id).firstOrNull?.key.$1;
    // Every application hears of every notification.
    if (kind == null) return;
    _opened.add(kind);
    try {
      await _window.invokeMethod<void>('present', _tokens.remove(id));
    } on PlatformException catch (error) {
      debugPrint('Notices: $error');
    }
  }

  /// Runs [call], which fails on a desktop without a notification server.
  Future<T?> _try<T>(Future<T> Function() call) async {
    try {
      return await call();
    } catch (error) {
      debugPrint('Notices: $error');
      return null;
    }
  }

  @override
  Future<void> show(Notice notice) => _try(() async {
    _listen();
    final key = (notice.kind, notice.tag);
    final answer = await _server.callMethod(_name, 'Notify', [
      const DBusString('Pécule'),
      DBusUint32(_shown[key] ?? 0),
      const DBusString('io.github.datahearth.pecule'),
      DBusString(notice.title),
      // Read as markup by most servers.
      DBusString(
        notice.text
            .replaceAll('&', '&amp;')
            .replaceAll('<', '&lt;')
            .replaceAll('>', '&gt;'),
      ),
      DBusArray.string(['default', l10n.settingsOpenLink]),
      DBusDict.stringVariant({
        'desktop-entry': const DBusString('io.github.datahearth.pecule'),
      }),
      const DBusInt32(-1),
    ], replySignature: DBusSignature('u'));
    _shown[key] = answer.returnValues.first.asUint32();
  });

  @override
  Future<void> withdraw(NoticeKind kind) async {
    for (final key in [..._shown.keys.where((k) => k.$1 == kind)]) {
      final id = _shown.remove(key)!;
      await _try(
        () => _server.callMethod(_name, 'CloseNotification', [
          DBusUint32(id),
        ], replySignature: DBusSignature('')),
      );
    }
  }
}
