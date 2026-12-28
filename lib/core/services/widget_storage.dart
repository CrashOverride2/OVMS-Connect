import 'dart:io';

import 'package:flutter/services.dart';
import 'package:ovms_connect/core/utils/platform_channel_retry.dart';

/// Where the native widgets read their data from: SharedPreferences on Android
/// (with the preferences plugin's `flutter.` prefix), the App Group defaults
/// on iOS.
abstract interface class WidgetStorage {
  /// The storage of the current platform, or null where there are no widgets.
  static WidgetStorage? forPlatform() {
    if (Platform.isAndroid) return const _PlatformWidgetStorage(typed: false);
    if (Platform.isIOS) return const _PlatformWidgetStorage(typed: true);
    return null;
  }

  /// One write in one platform call: removes [remove] (missing keys are no
  /// error), then stores [values] in their order. The timestamp must be last:
  /// it vouches for everything written before it.
  Future<void> apply({
    List<String> remove = const [],
    Map<String, Object> values = const {},
  });

  /// A string value written by [apply], or null.
  Future<String?> readString(String key);
}

/// Both platforms, through `ovms_connect/widget_storage`
/// (`WidgetStorageChannel.kt`, `WidgetStorageCoordinator` in
/// `AppDelegate.swift`).
///
/// One call for all keys (some forty per write). Android commits them as one
/// editor, so a widget sees all or none; iOS writes in the order given. The
/// keys go as a list beside the values because the codec hands a map over
/// unordered.
class _PlatformWidgetStorage implements WidgetStorage {
  const _PlatformWidgetStorage({required this.typed});

  static const MethodChannel _channel =
      MethodChannel('ovms_connect/widget_storage');

  /// iOS stores typed values: the extension reads NSNumbers, and a number
  /// stored as a string reads as absent. Android's renderer reads everything
  /// with `getString`, so there they are written as text.
  final bool typed;

  @override
  Future<void> apply({
    List<String> remove = const [],
    Map<String, Object> values = const {},
  }) async {
    if (remove.isEmpty && values.isEmpty) return;
    await invokeWithChannelRetry(
      () => _channel.invokeMethod<void>('apply', {
        'remove': remove,
        'keys': values.keys.toList(),
        'values': [
          for (final value in values.values)
            typed && (value is num || value is bool) ? value : '$value',
        ],
      }),
      label: 'WidgetStorage',
    );
  }

  /// Native, because [apply] and `WidgetUpdateWorker` write past the
  /// preferences plugin's cache.
  @override
  Future<String?> readString(String key) async {
    final value = await invokeWithChannelRetry(
      () => _channel.invokeMethod<Object>('read', {'key': key}),
      label: 'WidgetStorage',
    );
    return value is String ? value : null;
  }
}
