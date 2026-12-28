import 'package:ovms_connect/core/api/ovms_api_client.dart';

/// A metric snapshot for a vehicle the app is not connected to, for its home
/// screen widgets; MQTT delivers only the active vehicle. Needs a PyOVMS server.
///
/// The native widget code queries the same endpoint on its own schedule
/// (`WidgetUpdateWorker.kt`, `WidgetAPIService` in `OVMSWidget.swift`); this
/// copy runs on connect, to spare the 15-minute wait.
class WidgetMetricsApiService extends OvmsApiClient {
  WidgetMetricsApiService({super.client, Duration? timeout})
      : super(
          apiPath: 'v1',
          // Background work nobody waits for: shorter than the default 20 s.
          timeout: timeout ?? const Duration(seconds: 15),
        );

  /// The metrics the widgets store, in the dotted form the API expects.
  ///
  /// Keep in step with `METRIC_NAMES` in `WidgetUpdateWorker.kt` and
  /// `WidgetAPIConfig.metricNames` in `OVMSWidget.swift`, which run without a
  /// Flutter engine.
  static const List<String> metricNames = [
    'v.b.soc',
    'v.b.range.est',
    'v.c.charging',
    'v.c.duration.full',
    'v.b.temp',
    'v.b.power',
    'v.c.power',
    'v.e.on',
    'v.c.duration.soc',
    'v.c.limit.soc',
    'v.p.speed',
    'v.p.odometer',
    'v.c.voltage',
    'v.c.current',
    'v.b.range.ideal',
    'v.b.12v.voltage',
    'v.e.cabintemp',
    'v.e.temp',
    'v.e.locked',
    'm.time.utc',
  ];

  /// Current values for [metricNames], keyed by metric name. Metrics the module
  /// has never reported are absent.
  Future<Map<String, String>> fetchMetrics(String vehicleId) {
    return postJson(
      'vehicles/${apiSegment(vehicleId)}/metrics/query',
      body: {'metric_names': metricNames},
      parse: (json) {
        final metrics = (json as Map<String, dynamic>)['metrics'];
        if (metrics is! Map) return const <String, String>{};
        return {
          for (final entry in metrics.entries)
            if (entry.value != null) '${entry.key}': '${entry.value}',
        };
      },
    );
  }
}
