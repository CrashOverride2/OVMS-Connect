import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Removes entries from the iOS widgets' App Group defaults, through
/// `WidgetDefaultsCoordinator` in `AppDelegate.swift`.
///
/// Never remove with `HomeWidget.saveWidgetData(key, null)`: on iOS the plugin
/// passes `NSNull` to `UserDefaults.setValue`, which throws an
/// `NSInvalidArgumentException` no Dart `catch` sees and kills the app.
///
/// Android keeps its widget data in SharedPreferences and does not need this.
abstract final class WidgetDefaults {
  static const MethodChannel _channel =
      MethodChannel('ovms_connect/widget_defaults');

  /// The platform check, replaceable for tests.
  @visibleForTesting
  static bool Function() isIOS = () => Platform.isIOS;

  /// Removes [keys] from the App Group defaults. No-op off iOS; best effort: a
  /// failure costs a stale widget entry.
  static Future<void> remove(List<String> keys) async {
    if (!isIOS() || keys.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('remove', {'keys': keys});
    } catch (e) {
      appLog('WidgetDefaults: could not remove ${keys.length} entries: $e');
    }
  }
}
