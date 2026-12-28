import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

import 'mqtt_logger.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

enum WifiConnectResult { connected, failed, unsupported }

/// Outcome of [WifiConnectService.connect]. [detail] carries the platform's
/// reason for a failure, e.g. a rejected passphrase or a timed-out OS dialog.
class WifiJoinOutcome {
  final WifiConnectResult result;
  final String? detail;

  const WifiJoinOutcome(this.result, {this.detail});

  bool get isConnected => result == WifiConnectResult.connected;
}

/// Joins the OVMS module's WiFi AP.
///
/// Android (10+): `WifiNetworkSpecifier`, with an OS dialog. The AP stays
/// app-scoped and is not the default network, so the phone keeps its internet;
/// module traffic goes through a loopback TCP relay whose sockets are bound to
/// the AP network (see [relayEndpointFor]).
/// iOS: `NEHotspotConfiguration` (joinOnce), needs the Hotspot Configuration
/// entitlement. iOS asks the user and routes per destination, so no relay.
class WifiConnectService {
  static const MethodChannel _channel = MethodChannel('ovms_connect/wifi');

  static bool get isPlatformSupported => Platform.isAndroid || Platform.isIOS;

  /// The header every request through the loopback relay has to carry.
  ///
  /// Every app on the phone can reach the relay on 127.0.0.1, and through it a
  /// factory module whose `/api/execute` takes no password. Each relay session
  /// therefore has a random secret (`startRelay` returns it with the port); the
  /// relay closes a connection whose first request head lacks it, and strips
  /// the header before the module.
  static const String relaySecretHeader = 'X-OVMS-Relay';

  /// The relay in use (`127.0.0.1:<port>`) and its secret, or null. One at a
  /// time: the platform side stops the previous relay when it starts one.
  static String? _relayEndpoint;
  static String? _relaySecret;

  /// The headers a request to [host] has to carry: the relay secret when
  /// [host] is the relay in use, nothing otherwise, so no other host sees it.
  static Map<String, String> relayHeadersFor(String host) {
    final secret = _relaySecret;
    if (secret == null || host != _relayEndpoint) return const {};
    return {relaySecretHeader: secret};
  }

  /// Sets (or, with nulls, clears) the relay the headers are for. Tests only.
  @visibleForTesting
  static void debugSetRelay(String? endpoint, String? secret) {
    _relayEndpoint = endpoint;
    _relaySecret = secret;
  }

  static void _forgetRelay() {
    _relayEndpoint = null;
    _relaySecret = null;
  }

  static Future<WifiJoinOutcome> connect({
    required String ssid,
    required String password,
  }) async {
    if (!isPlatformSupported) {
      return const WifiJoinOutcome(WifiConnectResult.unsupported);
    }
    try {
      // Only a backstop against a lost reply: the platform side answers within
      // its own 45 s window (OS dialog + association).
      final ok = await _channel.invokeMethod<bool>('connectToWifi', {
        'ssid': ssid,
        'password': password,
      }).timeout(const Duration(seconds: 60));
      if (ok == true) {
        OvmsMqttLogger.log('DIRECT: joined AP "$ssid"');
        return const WifiJoinOutcome(WifiConnectResult.connected);
      }
      OvmsMqttLogger.log('DIRECT: AP "$ssid" not joined (declined or timed out)');
      return const WifiJoinOutcome(WifiConnectResult.failed);
    } on PlatformException catch (e) {
      appLog('WifiConnectService: connect failed: ${e.code} ${e.message}');
      OvmsMqttLogger.log('DIRECT: AP join failed: ${e.code} ${e.message}');
      // Only a platform that cannot do this at all is "unsupported"; a rejected
      // passphrase or a failed request is a plain failure.
      return WifiJoinOutcome(
        e.code == 'UNSUPPORTED'
            ? WifiConnectResult.unsupported
            : WifiConnectResult.failed,
        detail: e.message,
      );
    } on MissingPluginException {
      appLog('WifiConnectService: connect: no platform implementation');
      return const WifiJoinOutcome(WifiConnectResult.unsupported);
    } on TimeoutException {
      appLog('WifiConnectService: connect timed out waiting for the platform');
      OvmsMqttLogger.log('DIRECT: AP join timed out (no platform reply)');
      return const WifiJoinOutcome(WifiConnectResult.failed);
    }
  }

  /// Asks for Android 17's local-network permission. From API 37 on, packets to
  /// local addresses are silently dropped without it, so the module looks dead
  /// (connect timeout) although the link is fine.
  ///
  /// Returns false only for a real denial; a platform that does not know the
  /// call (iOS, older Android) reports true.
  static Future<bool> ensureLocalNetworkAccess() async {
    if (!Platform.isAndroid) return true;
    try {
      final granted = await _channel
          .invokeMethod<bool>('ensureLocalNetworkAccess')
          .timeout(const Duration(seconds: 120));
      if (granted != true) {
        OvmsMqttLogger.log('DIRECT: local network permission denied');
      }
      return granted == true;
    } on MissingPluginException {
      return true;
    } catch (e) {
      appLog('WifiConnectService: local network permission check failed: $e');
      OvmsMqttLogger.log('DIRECT: local network permission check failed: $e');
      // An unanswered dialog must not block a connection that may work: the
      // permission is only enforced from Android 17 on.
      return true;
    }
  }

  /// The host (`127.0.0.1:<port>`) to reach the module at
  /// [targetHost]:[targetPort] after a successful [connect]. Every request to
  /// it must carry [relayHeadersFor].
  ///
  /// Android: starts the loopback relay, so only module traffic uses the AP. If
  /// it cannot start, the whole process is bound to the AP and [targetHost]
  /// returned unchanged. Other platforms: [targetHost] unchanged.
  static Future<String> relayEndpointFor(String targetHost,
      {int targetPort = 80}) async {
    if (!Platform.isAndroid) return targetHost;
    // The platform side stops the previous relay first, whether or not the new
    // one starts.
    _forgetRelay();
    try {
      final relay = await _channel.invokeMapMethod<String, dynamic>('startRelay', {
        'targetHost': targetHost,
        'targetPort': targetPort,
      }).timeout(const Duration(seconds: 10));
      final port = relay?['port'];
      final secret = relay?['secret'];
      if (port is int && port > 0 && secret is String && secret.isNotEmpty) {
        final endpoint = '127.0.0.1:$port';
        _relayEndpoint = endpoint;
        _relaySecret = secret;
        // The secret is never logged.
        OvmsMqttLogger.log(
            'DIRECT: relay $endpoint -> $targetHost:$targetPort '
            '(app keeps internet over the default network)');
        return endpoint;
      }
    } catch (e) {
      appLog('WifiConnectService: relay start failed: $e');
      OvmsMqttLogger.log('DIRECT: relay start failed: $e');
    }
    try {
      final bound = await _channel
          .invokeMethod<bool>('bindProcess')
          .timeout(const Duration(seconds: 10));
      appLog(
          'WifiConnectService: relay unavailable, process bind fallback: $bound');
      // A bound process routes all app traffic over the internet-less AP, so
      // map tiles and cloud APIs stop loading.
      OvmsMqttLogger.log(
          'DIRECT: relay unavailable, bound whole process to AP: $bound '
          '(no internet for map tiles / cloud APIs while direct mode is active)');
    } catch (e) {
      appLog('WifiConnectService: process bind fallback failed: $e');
      OvmsMqttLogger.log('DIRECT: process bind fallback failed: $e');
    }
    return targetHost;
  }

  /// One-line diagnosis of why the relay is not delivering: the last upstream
  /// error plus the AP link's addresses. Empty addresses right after a join
  /// mean the module's DHCP has not answered and nothing can reach it yet.
  static Future<String?> relayDiagnostics() async {
    if (!Platform.isAndroid) return null;
    try {
      final status = await _channel
          .invokeMapMethod<String, dynamic>('relayStatus')
          .timeout(const Duration(seconds: 5));
      if (status == null) return null;
      final addresses = (status['addresses'] as String?) ?? '';
      final routes = (status['routes'] as String?) ?? '';
      return 'network=${status['hasNetwork']} '
          'iface=${status['interface']} '
          'addresses=${addresses.isEmpty ? '<none yet>' : addresses} '
          'routes=${routes.isEmpty ? '<none>' : routes} '
          'relayListening=${status['relayListening']} '
          'lastRelayError=${status['lastError'] ?? '-'}';
    } catch (e) {
      appLog('WifiConnectService: relayStatus failed: $e');
      return null;
    }
  }

  /// Binds the whole process to the module's AP network: the fallback when
  /// traffic through the relay does not reach the module. It is then reachable
  /// under its AP address, but all app traffic uses the internet-less AP.
  static Future<bool> bindProcessToModuleNetwork() async {
    if (!Platform.isAndroid) return false;
    try {
      final bound = await _channel
          .invokeMethod<bool>('bindProcess')
          .timeout(const Duration(seconds: 10));
      OvmsMqttLogger.log(
          'DIRECT: bound whole process to AP: $bound '
          '(no internet for map tiles / cloud APIs while direct mode is active)');
      return bound == true;
    } catch (e) {
      appLog('WifiConnectService: bindProcess failed: $e');
      OvmsMqttLogger.log('DIRECT: bindProcess failed: $e');
      return false;
    }
  }

  /// Releases the app-scoped WiFi connection (Android: stop relay + teardown,
  /// iOS: remove the temporary hotspot configuration).
  static Future<void> disconnect() async {
    _forgetRelay();
    if (!isPlatformSupported) return;
    try {
      await _channel.invokeMethod('disconnectWifi');
    } catch (e) {
      appLog('WifiConnectService: disconnect failed: $e');
    }
  }
}
