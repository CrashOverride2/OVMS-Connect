import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/charge_log_models.dart';
import 'package:ovms_connect/core/models/vehicle_event_models.dart';

/// Charge session history and statistics from the server's charge log service.
/// Failures are [OvmsApiException]s; see [OvmsApiClient].
class ChargeLogApiService extends OvmsApiClient {
  ChargeLogApiService({super.client, Duration? timeout})
      : super(
          apiPath: 'chargelogs/v1',
          timeout: timeout ?? const Duration(seconds: 20),
        );

  /// The `detail` of the server's 404 for a charge session this user does not
  /// have: the code, and the sentence older servers send. Any other 404 (an
  /// unrouted path, a proxy) says nothing about the session.
  static const Set<String> chargeGoneDetails = {
    'charge_log_not_found',
    'Charge log not found',
  };

  Future<PaginatedChargeSummary> getCharges({
    required String vehicleId,
    int page = 1,
    int limit = 10,
  }) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/charges',
      query: {'page': '$page', 'limit': '$limit'},
      parse: (json) =>
          PaginatedChargeSummary.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ChargeDetail> getChargeDetails({required String chargeId}) {
    return getJson(
      'charges/${apiSegment(chargeId)}',
      // A long charge is thousands of points.
      parseInBackground: true,
      parse: parseChargeDetail,
    );
  }

  /// Static, so that it can be sent to the parsing isolate.
  static ChargeDetail parseChargeDetail(dynamic json) =>
      ChargeDetail.fromJson(json as Map<String, dynamic>);

  Future<ChargeStatistics> getChargeStatistics({required String vehicleId}) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/stats',
      parse: (json) => ChargeStatistics.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<void> deleteCharge({required String chargeId}) =>
      delete('charges/${apiSegment(chargeId)}');

  /// Like [chargeGoneDetails], for a vehicle event.
  static const Set<String> eventGoneDetails = {'event_not_found'};

  /// Climate and 12 V events of the parked vehicle. An older server answers 404;
  /// the caller must treat that as "no events".
  Future<PaginatedVehicleEvents> getVehicleEvents({
    required String vehicleId,
    int page = 1,
    int limit = 10,
  }) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/events',
      query: {'page': '$page', 'limit': '$limit'},
      parse: (json) =>
          PaginatedVehicleEvents.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<void> deleteVehicleEvent({required String eventId}) =>
      delete('events/${apiSegment(eventId)}');
}
