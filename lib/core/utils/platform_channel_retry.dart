import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Runs [invoke], retrying while its platform channel has no handler.
///
/// At startup Dart can call before `MainActivity.configureFlutterEngine` or
/// `AppDelegate` has registered the app's MethodChannels, which throws
/// [MissingPluginException] although the handler appears a few hundred
/// milliseconds later. Retrying waits only as long as needed, unlike a fixed delay.
///
/// Off Android and iOS the first attempt is the last. A background isolate never
/// has a handler, so its retries are wasted: keep the total wait short.
Future<T> invokeWithChannelRetry<T>(
  Future<T> Function() invoke, {
  required String label,
  int attempts = 5,
  Duration initialDelay = const Duration(milliseconds: 100),
  @visibleForTesting bool? channelExistsOnPlatform,
}) async {
  // Resolved here, not as a default, so tests can override it: on the test host
  // both checks are false and the retry would never run.
  final canRetry =
      channelExistsOnPlatform ?? (Platform.isAndroid || Platform.isIOS);
  if (!canRetry) return invoke();

  var delay = initialDelay;
  for (var attempt = 1;; attempt++) {
    try {
      return await invoke();
    } on MissingPluginException {
      if (attempt >= attempts) rethrow;
      appLog('$label: channel not registered yet, retrying in '
          '${delay.inMilliseconds} ms ($attempt/${attempts - 1})');
      await Future<void>.delayed(delay);
      delay *= 2;
    }
  }
}
