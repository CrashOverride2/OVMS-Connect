import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/metric_history_models.dart';

/// The metric history PyOVMS records per vehicle
/// (`/api/v1/vehicles/{id}/history`). Failures are [OvmsApiException]s; see
/// [OvmsApiClient].
class MetricHistoryApiService extends OvmsApiClient {
  MetricHistoryApiService({super.client, Duration? timeout})
      : super(
          apiPath: 'v1',
          timeout: timeout ?? const Duration(seconds: 20),
        );

  /// The `detail` of the server's 404 for a vehicle this user does not have. Any
  /// other 404 on the listing means a server without the history.
  static const String vehicleNotFoundDetail = 'vehicle_not_found';

  /// The bounds the server accepts for `max_points`.
  static const int pointsLowerBound = 10;
  static const int pointsUpperBound = 2000;

  /// The recordable metrics and which of them this vehicle has, or null for a
  /// server without the history (its 404 names no vehicle).
  Future<MetricHistoryInfo?> getHistoryInfo({required String vehicleId}) async {
    try {
      return await getJson(
        'vehicles/${apiSegment(vehicleId)}/history',
        parse: (json) =>
            MetricHistoryInfo.fromJson(json as Map<String, dynamic>),
      );
    } on OvmsApiException catch (e) {
      if (e.kind == OvmsApiErrorKind.notFound &&
          e.detail != vehicleNotFoundDetail) {
        return null;
      }
      rethrow;
    }
  }

  /// [metric] (`v.b.soc`) from [from] to [to], at most [maxPoints] points
  /// (clamped to what the server accepts).
  Future<MetricHistorySeries> getSeries({
    required String vehicleId,
    required String metric,
    required DateTime from,
    required DateTime to,
    int maxPoints = 600,
  }) {
    final points = maxPoints.clamp(pointsLowerBound, pointsUpperBound);
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/history/${apiSegment(metric)}',
      query: {
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        'max_points': '$points',
      },
      parseInBackground: true,
      parse: _parseSeries,
    );
  }

  /// Static, so it can be sent to the isolate `parseInBackground` uses.
  static MetricHistorySeries _parseSeries(dynamic json) =>
      MetricHistorySeries.fromJson(json as Map<String, dynamic>);
}
