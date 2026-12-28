import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/route_models.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Valhalla answered that there is no route between the two points: no road
/// connects them, one is too far from any road, or the distance exceeds the
/// server's limit. The user has to pick another destination or profile.
class NoRouteException implements Exception {
  NoRouteException(this.errorCode, this.message);

  /// Valhalla's `error_code`.
  final int errorCode;

  /// Valhalla's `error`, English, for the log.
  final String message;

  @override
  String toString() => 'NoRouteException($errorCode): $message';
}

/// Turn-by-turn routing through the Valhalla instance the PyOVMS server exposes
/// at `/route`, over [OvmsApiClient]'s transport.
///
/// Failures are [OvmsApiException]s (localized with `localizeApiError`) or, when
/// no route exists, a [NoRouteException].
class RouteApiService {
  RouteApiService._();

  static const _langMap = {
    'de': 'de-DE',
    'en': 'en-US',
    'es': 'es-ES',
    'fr': 'fr-FR',
  };

  /// Valhalla's codes for "these points cannot be connected": 154/155/156
  /// distance limits exceeded, 170/171 unconnected regions or no road near a
  /// location, 442 no path, 443 no exact route match.
  static const Set<int> _noRouteCodes = {154, 155, 156, 170, 171, 442, 443};

  /// Whether the server exposes a Valhalla-compatible /route endpoint, or null
  /// when it did not answer (offline, DNS, timeout).
  static Future<bool?> checkAvailable(String server) async {
    final client =
        _RouteClient(server, timeout: const Duration(seconds: 5));
    try {
      await client.getJson('route', parse: (_) => null);
      return true;
    } on OvmsApiException catch (e) {
      return switch (e.kind) {
        OvmsApiErrorKind.notFound => false,
        // A 400 for the missing body, a 401, a 405: the endpoint is there.
        OvmsApiErrorKind.server ||
        OvmsApiErrorKind.unauthorized ||
        OvmsApiErrorKind.badResponse =>
          true,
        _ => null,
      };
    } finally {
      client.dispose();
    }
  }

  /// Fetches a route from [start] to [end] for the Valhalla [costing] profile
  /// ('auto', 'bicycle' or 'pedestrian'), with polyline and maneuvers.
  /// [localeCode] selects the language of the instructions.
  static Future<RouteResult> getRoute({
    required String server,
    required LatLng start,
    required LatLng end,
    required String costing,
    String localeCode = 'en',
  }) async {
    final language = _langMap[localeCode] ?? 'en-US';
    final client = _RouteClient(server);
    try {
      // A 400 is Valhalla refusing the request, with its reason in the body, so
      // it is read here instead of failing as a server error.
      final (json, status) = await client.postJsonWithStatus<dynamic>(
        'route',
        expectedStatus: const {200, 400},
        body: {
          'locations': [
            {'lon': start.longitude, 'lat': start.latitude},
            {'lon': end.longitude, 'lat': end.latitude},
          ],
          'costing': costing,
          'directions_options': {
            'units': 'kilometers',
            'language': language,
          },
        },
        parse: (json) => json,
      );
      if (status == 400) throw _refusal(json);
      try {
        return parseRoute(json);
      } catch (e) {
        appLog('RouteApiService: unreadable route: $e');
        throw OvmsApiException(
          OvmsApiErrorKind.badResponse,
          statusCode: status,
          technicalMessage: 'Unreadable route: $e',
        );
      }
    } finally {
      client.dispose();
    }
  }

  /// What a 400 from Valhalla says: no route between the points, or a request
  /// the server would not take (a server error with its status).
  static Exception _refusal(dynamic json) {
    final code = json is Map ? json['error_code'] : null;
    final message = json is Map ? '${json['error'] ?? ''}' : '';
    if (code is int && _noRouteCodes.contains(code)) {
      appLog('RouteApiService: no route ($code): $message');
      return NoRouteException(code, message);
    }
    return OvmsApiException(
      OvmsApiErrorKind.server,
      statusCode: 400,
      technicalMessage: 'Route request refused ($code): $message',
      detail: code?.toString(),
    );
  }

  /// A Valhalla route response, checked for what the map relies on: a first leg
  /// with a shape of at least two points, and maneuvers whose shape indices lie
  /// on it. Throws on anything else.
  static RouteResult parseRoute(dynamic data) {
    if (data is! Map) throw const FormatException('route is not an object');
    final trip = data['trip'];
    if (trip is! Map) throw const FormatException('no trip in route');
    final legs = trip['legs'];
    if (legs is! List || legs.isEmpty || legs.first is! Map) {
      throw const FormatException('route has no leg');
    }
    final leg = legs.first as Map;
    final shape = leg['shape'];
    if (shape is! String) throw const FormatException('leg has no shape');
    final points = _decodePolyline6(shape);
    if (points.length < 2) {
      throw FormatException('shape has ${points.length} points');
    }

    final rawManeuvers = leg['maneuvers'];
    if (rawManeuvers is! List) {
      throw const FormatException('leg has no maneuvers');
    }
    final maneuvers = [
      for (final m in rawManeuvers)
        RouteManeuver.fromJson(Map<String, dynamic>.from(m as Map)),
    ];
    final last = points.length - 1;
    for (final m in maneuvers) {
      if (m.beginShapeIndex < 0 ||
          m.beginShapeIndex > last ||
          m.endShapeIndex < 0 ||
          m.endShapeIndex > last) {
        throw FormatException('maneuver off the shape '
            '(${m.beginShapeIndex}..${m.endShapeIndex} of $last)');
      }
    }

    final summary = trip['summary'];
    double figure(String key) =>
        summary is Map ? (summary[key] as num?)?.toDouble() ?? 0.0 : 0.0;

    return RouteResult(
      points: points,
      maneuvers: maneuvers,
      totalDistanceKm: figure('length'),
      totalTimeSeconds: figure('time'),
    );
  }

  /// Decodes a Valhalla-encoded polyline (Google Polyline Algorithm, precision
  /// 6). Throws a [FormatException] on a truncated string.
  static List<LatLng> _decodePolyline6(String encoded) {
    final List<LatLng> points = [];
    int index = 0, lat = 0, lng = 0;

    int next() {
      int result = 0, shift = 0, b;
      do {
        if (index >= encoded.length) {
          throw const FormatException('truncated polyline');
        }
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
    }

    while (index < encoded.length) {
      lat += next();
      lng += next();
      final point = (lat / 1e6, lng / 1e6);
      if (point.$1.abs() > 90 || point.$2.abs() > 180) {
        throw FormatException('point off the globe: $point');
      }
      points.add(LatLng(point.$1, point.$2));
    }
    return points;
  }
}

/// [OvmsApiClient] for `https://<server>/route`, which lives beside the server's
/// `/api/`, not under it.
///
/// The request carries the stored server's API key, so any other [server] (left
/// over from the previous configuration) is refused.
class _RouteClient extends OvmsApiClient {
  _RouteClient(this.server, {super.timeout = const Duration(seconds: 20)})
      : super(apiPath: '');

  final String server;

  @override
  Future<Uri> resolve(String path, {Map<String, String>? query}) async {
    final stored = storedApiServer(await SharedPreferences.getInstance());
    if (stored == null || stored != server) {
      throw OvmsApiException(
        OvmsApiErrorKind.notConfigured,
        technicalMessage: 'Routing server is not the configured server',
      );
    }
    return Uri.parse('https://$server/$path')
        .replace(queryParameters: query?.isEmpty ?? true ? null : query);
  }
}
