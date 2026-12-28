import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/route_api_service.dart';
import 'package:ovms_connect/core/services/server_profile.dart';

/// Whether the configured PyOVMS server offers routing.
///
/// The /route probe takes up to 5 s, so it runs once per app start and per
/// changed server configuration; the map screens listen to [server].
class RoutingAvailabilityService {
  RoutingAvailabilityService._();

  static const String _prefsKeyPrefix = 'routing_available_';

  /// Host to send route requests to, or null while routing is unavailable.
  /// Seeded from the last session's result, so dependent UI is stable from the
  /// first frame.
  static final ValueNotifier<String?> server = ValueNotifier<String?>(null);

  /// The server configuration with a definitive answer this session. A probe
  /// that failed for lack of network does not set it, so [ensureChecked]
  /// retries it.
  static String? _probedConfig;
  static Future<void>? _inFlight;

  /// Determines availability for the configured server. Cheap to repeat: it
  /// probes only without a definitive answer. Called at app start and by the
  /// map screens on (re)connect.
  static Future<void> ensureChecked() =>
      _inFlight ??= _check().whenComplete(() => _inFlight = null);

  static Future<void> _check() async {
    final prefs = await SharedPreferences.getInstance();
    final host = prefs.getString('mqtt_server');
    if (host == null || host.isEmpty || !ServerProfile.isPyovms.value) {
      server.value = null;
      return;
    }

    // Drop another server's host at once: route requests carry the stored
    // server's API key, which the previous host must not receive.
    if (server.value != null && server.value != host) server.value = null;
    if (prefs.getBool('$_prefsKeyPrefix$host') == true) {
      server.value = host;
    }

    final config = 'pyovms|$host';
    if (_probedConfig == config) return;

    // Uses the REST clients' transport, with API key and certificate
    // exemption.
    final available = await RouteApiService.checkAvailable(host);
    if (available == null) return; // Unreachable — leave the seed, retry later.
    _probedConfig = config;
    await prefs.setBool('$_prefsKeyPrefix$host', available);
    server.value = available ? host : null;
  }
}
