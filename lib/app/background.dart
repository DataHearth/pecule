import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/l10n.dart';
import 'notices.dart';

/// Answered by MainActivity.
const _channel = MethodChannel('io.github.datahearth.pecule/background');

/// Keeps the app running, and on the network, once it leaves the front, or no
/// longer. Returns whether the system does so: only Android can. iOS suspends
/// an app within seconds, whose open port would then take calls that nobody
/// answers. Overridden in tests.
final keepRunningProvider = Provider<Future<bool> Function(bool on)>(
  (ref) => _keepRunning,
);

Future<bool> _keepRunning(bool on) async {
  if (!Platform.isAndroid) return false;
  try {
    if (!on) {
      await _channel.invokeMethod<void>('stop');
      return false;
    }
    await AndroidNotices.declareChannels();
    return (await _channel.invokeMethod<bool>('start', {
      'title': l10n.syncBackgroundTitle,
    }))!;
  } on PlatformException catch (error) {
    debugPrint('Background: $error');
    return false;
  }
}
