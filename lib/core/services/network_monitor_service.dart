import 'dart:async';
import 'package:flutter/services.dart';
import 'mqtt_logger.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/platform_channel_retry.dart';

/// Validated internet connectivity from the OS.
///
/// Android: `NET_CAPABILITY_VALIDATED` (captive portal check passed).
/// iOS: `NWPathMonitor` with `.satisfied`. Assumes "connected" on platforms
/// without the channel (debug desktop).
class NetworkMonitorService {
  static const _methodChannel = MethodChannel('ovms_connect/network');
  static const _eventChannel = EventChannel('ovms_connect/network_events');

  bool _hasConnectivity = true; // optimistic until proven otherwise
  StreamSubscription<dynamic>? _subscription;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  /// Changes of [hasConnectivity].
  Stream<bool> get connectivityStream => _controller.stream;

  bool get hasConnectivity => _hasConnectivity;

  /// Returns at once with an optimistic state, corrected asynchronously.
  void initializeSync() {
    appLog('NetworkMonitorService: Initializing...');
    _hasConnectivity = true;
    _initializeAsync();
  }

  Future<void> _initializeAsync() async {
    try {
      final result = await invokeWithChannelRetry(
        () => _methodChannel.invokeMethod<bool>('hasValidatedInternet'),
        label: 'NetworkMonitorService',
      );
      final hasInternet = result ?? true;
      if (_hasConnectivity != hasInternet) {
        _hasConnectivity = hasInternet;
        _controller.add(_hasConnectivity);
      }
      appLog('NetworkMonitorService: Initial connectivity: $_hasConnectivity');
      OvmsMqttLogger.log('OS-NET: Initial validated internet: $_hasConnectivity');
    } on MissingPluginException {
      // The retry has waited out the startup race, so the platform has no such
      // channel: a desktop debug run or a background isolate.
      appLog('NetworkMonitorService: Method channel not available, assuming connected');
      OvmsMqttLogger.log('OS-NET: Method channel unavailable on this platform');
    } catch (e) {
      appLog('NetworkMonitorService: Initial check failed: $e');
      OvmsMqttLogger.log('OS-NET: Initial check failed: $e');
    }

    // Only after the call above, which proves the handlers are registered: a
    // failing `listen` reports through FlutterError, not the stream, and
    // cannot be caught and retried here.
    try {
      _subscription = _eventChannel.receiveBroadcastStream().listen(
        (dynamic data) {
          final hasInternet = (data as bool?) ?? true;
          if (_hasConnectivity != hasInternet) {
            _hasConnectivity = hasInternet;
            appLog('NetworkMonitorService: Connectivity changed → $_hasConnectivity');
            OvmsMqttLogger.log('OS-NET: Validated internet changed → $_hasConnectivity');
            _controller.add(_hasConnectivity);
          }
        },
        onError: (Object e) {
          appLog('NetworkMonitorService: Stream error: $e');
          OvmsMqttLogger.log('OS-NET: Event stream error: $e');
        },
      );
    } on MissingPluginException {
      appLog('NetworkMonitorService: Event channel not available (non-mobile), assuming connected');
      OvmsMqttLogger.log('OS-NET: Event channel unavailable (non-mobile)');
    } catch (e) {
      appLog('NetworkMonitorService: Failed to start event stream: $e');
      OvmsMqttLogger.log('OS-NET: Failed to start event stream: $e');
    }
  }

  void dispose() {
    appLog('NetworkMonitorService: Disposing...');
    _subscription?.cancel();
    _controller.close();
  }
}
