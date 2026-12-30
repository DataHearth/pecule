import 'dart:async';

import 'package:pecule/app/notices.dart';

/// Stands in for the notifications of the system, and records what it was
/// asked.
class FakeNotices implements Notices {
  /// What the system says, and what the user answers when asked.
  var granted = true;
  var answer = true;

  @override
  var looksWhenClosed = true;

  final shown = <Notice>[];
  final withdrawn = <NoticeKind>[];
  final regular = <bool>[];
  var asked = 0;
  var settings = 0;
  final _opened = StreamController<NoticeKind>.broadcast();

  void tap(NoticeKind kind) => _opened.add(kind);

  @override
  Future<void> Function()? onLook;

  @override
  Stream<NoticeKind> get opened => _opened.stream;

  @override
  Future<bool> allowed() async => granted;

  @override
  Future<bool> ask() async {
    asked++;
    return granted = granted || answer;
  }

  @override
  Future<void> openSettings() async => settings++;

  @override
  Future<void> show(Notice notice) async => shown.add(notice);

  @override
  Future<void> withdraw(NoticeKind kind) async => withdrawn.add(kind);

  @override
  Future<void> lookRegularly(bool on) async => regular.add(on);
}
