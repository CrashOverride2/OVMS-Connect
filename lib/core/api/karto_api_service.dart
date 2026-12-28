import 'package:flutter/foundation.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/trip_models.dart';

/// Trip history and statistics from the server's Karto service. Failures are
/// [OvmsApiException]s; see [OvmsApiClient].
class KartoApiService extends OvmsApiClient {
  KartoApiService({super.client, Duration? timeout})
      : super(
          apiPath: apiPathName,
          timeout: timeout ?? const Duration(seconds: 20),
        );

  /// Where Karto lives under `/api/`; the trip previews are fetched there too,
  /// outside this client.
  static const String apiPathName = 'karto/v1';

  /// The `detail` of Karto's 404 for a trip this user does not have: the code,
  /// and the sentence older servers send. Any other 404 (an unrouted path, a
  /// proxy) says nothing about the trip.
  static const Set<String> tripGoneDetails = {
    'trip_not_found',
    'Trip not found',
  };

  Future<PaginatedTripSummary> getTrips({
    required String vehicleId,
    int page = 1,
    int limit = 10,
  }) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/trips',
      query: {'page': '$page', 'limit': '$limit'},
      parse: (json) =>
          PaginatedTripSummary.fromJson(json as Map<String, dynamic>),
    );
  }

  /// The trip in progress, or null when the vehicle has none (204). The trip
  /// list holds completed trips only.
  Future<CurrentTrip?> getCurrentTrip({required String vehicleId}) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/trips/current',
      expectedStatus: const {200, 204},
      parse: (json) => json == null
          ? null
          : CurrentTrip.fromJson(json as Map<String, dynamic>),
    );
  }

  /// The trip with its whole track, up to hundreds of kilobytes, so it is parsed
  /// off the UI isolate ([OvmsApiClient.getJson]).
  Future<TripDetail> getTripDetails({required String tripId}) {
    return getJson(
      'trips/${apiSegment(tripId)}',
      parseInBackground: true,
      parse: parseTripDetail,
    );
  }

  /// Static, so that it can be sent to the parsing isolate. The API may nest the
  /// trip under 'trip' or 'data'; otherwise the root object is the trip.
  static TripDetail parseTripDetail(dynamic json) {
    final tripJson =
        json is Map<String, dynamic> ? (json['trip'] ?? json['data'] ?? json) : json;
    if (tripJson is! Map<String, dynamic>) {
      throw const FormatException('trip detail payload is not an object');
    }
    return TripDetail.fromJson(tripJson);
  }

  Future<TripStatistics> getTripStatistics({required String vehicleId}) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/stats',
      parse: (json) => TripStatistics.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<void> deleteTrip({required String tripId}) =>
      delete('trips/${apiSegment(tripId)}');

  Future<void> deleteAllTrips({required String vehicleId}) =>
      delete('vehicles/${apiSegment(vehicleId)}/trips');

  Future<Uint8List> getTripGpx({required String tripId}) =>
      getBytes('trips/${apiSegment(tripId)}/gpx');

  Future<Uint8List> getTripKml({required String tripId}) =>
      getBytes('trips/${apiSegment(tripId)}/kml');
}
