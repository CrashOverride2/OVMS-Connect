import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:ovms_connect/core/utils/app_log.dart';

/// Ends the app process, relaunching it ([restart]) or for good ([quit]).
///
/// Needed after a config restore or factory reset: statics (palette bridge,
/// seeded server profile, widget caches) never re-read their preferences.
///
/// Not a bare `exit(0)`, because recent writes may not be on disk yet: the
/// native handler first runs `CFPreferencesAppSynchronize` on iOS
/// (`AppDelegate.swift`) and waits for the secure storage's deferred `apply()`
/// on Android (`MainActivity`). A plain exit is only the fallback.
abstract final class AppRestart {
  static const MethodChannel _channel =
      MethodChannel('com.crashoverride.ovms/lifecycle');

  /// Whether [restart] relaunches the app. iOS allows no relaunch, so callers
  /// must tell the user to reopen it.
  static bool get supportsRelaunch => !kIsWeb && Platform.isAndroid;

  static bool get _hasNativeHandler =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Ends the process, relaunching first where the platform allows it.
  /// Does not return on success; [exitProcess] is a seam for tests.
  static Future<void> restart({void Function() exitProcess = _exit}) =>
      _end('restart', exitProcess);

  /// Ends the process without a relaunch (factory reset).
  /// Does not return on success; [exitProcess] is a seam for tests.
  static Future<void> quit({void Function() exitProcess = _exit}) =>
      _end('quit', exitProcess);

  static Future<void> _end(
      String method, void Function() exitProcess) async {
    if (_hasNativeHandler) {
      try {
        await _channel.invokeMethod<void>(method);
        // The native side exits the process itself; if it has not by now,
        // fall through to the plain exit.
      } catch (e) {
        appLog('AppRestart: native $method failed, exiting instead: $e');
      }
    }
    exitProcess();
  }

  static void _exit() {
    if (!kIsWeb) exit(0);
  }
}
