import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Why a request failed, in terms the user can act on. The UI localizes off
/// this, never off the exception text, which is English detail for the log.
enum OvmsApiErrorKind {
  /// No server address stored yet; the app is not set up.
  notConfigured,

  /// DNS, socket or TLS failure; the server was never reached.
  network,

  /// The request was sent but nothing came back in time.
  timeout,

  /// 401/403: the API key is missing, wrong or lacks access.
  unauthorized,

  /// 404: the vehicle or record does not exist on this server.
  notFound,

  /// 5xx, or any other unexpected status.
  server,

  /// A 2xx response whose body was not the JSON we expect.
  badResponse,

  /// None of the above, in practice a defect in this app. Separate from
  /// [network], so a bug does not read as "check your connection".
  unknown,
}

/// A failed OVMS API call, classified into something the UI can render.
class OvmsApiException implements Exception {
  OvmsApiException(
    this.kind, {
    this.statusCode,
    required this.technicalMessage,
    this.detail,
  });

  final OvmsApiErrorKind kind;

  /// HTTP status, when the server answered at all.
  final int? statusCode;

  /// The `detail` of the server's error body, if any: a machine-readable reason
  /// (`manual_backup_limit_reached`), never shown to the user as is.
  final String? detail;

  /// English diagnostic detail for the log, never shown to the user.
  final String technicalMessage;

  /// Whether retrying the identical request could plausibly succeed.
  bool get isTransient =>
      kind == OvmsApiErrorKind.network ||
      kind == OvmsApiErrorKind.timeout ||
      kind == OvmsApiErrorKind.server;

  @override
  String toString() => 'OvmsApiException(${kind.name}'
      '${statusCode != null ? ', status $statusCode' : ''}): $technicalMessage';
}

/// The one host whose certificate may be accepted unvalidated, or null for
/// "validate everything".
///
/// [ignoreSslErrors] is the "ignore TLS errors" switch for self-hosted servers,
/// [serverUrl] the address it was set for. A host, not a bool, so the exemption
/// is bound to the server the user accepted: a redirect elsewhere is still
/// validated. Null too for an address without a host, so a half-configured
/// server never widens the exemption.
String? certificateExemptHost(bool ignoreSslErrors, String serverUrl) {
  if (!ignoreSslErrors) return null;
  final host = Uri.tryParse(serverUrl)?.host ?? '';
  return host.isEmpty ? null : host;
}

/// A client that accepts [host]'s certificate unvalidated and validates every
/// other one, as [certificateExemptHost] grants. The only place that does so,
/// for the REST clients and the trip previews alike.
HttpClient exemptHttpClient(String host) =>
    HttpClient()..badCertificateCallback = (cert, h, port) => h == host;

/// The client for the PyOVMS server, with [exemptHost] from
/// [certificateExemptHost]. Every request that carries the API key must go
/// through one of these; see [ApiKeyClient].
http.Client serverHttpClient(String? exemptHost) => ApiKeyClient(
    exemptHost == null ? http.Client() : IOClient(exemptHttpClient(exemptHost)));

/// Keeps the `X-API-Key` header on the server it was meant for.
///
/// On a redirect to another host `dart:io` drops `Authorization` but not this
/// header, which would hand the key to e.g. a captive portal. A request with the
/// key is followed here instead, to the same origin only; any other redirect is
/// returned as the answer.
class ApiKeyClient extends http.BaseClient {
  ApiKeyClient(this._inner);

  static const int _maxRedirects = 5;

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final carriesKey = request.headers.keys
        .any((name) => name.toLowerCase() == 'x-api-key');
    if (!carriesKey) return _inner.send(request);

    request.followRedirects = false;
    var response = await _inner.send(request);
    // As `dart:io` does: only a request without a body is repeated.
    if (request.method != 'GET' && request.method != 'HEAD') return response;
    var url = request.url;
    for (var i = 0; i < _maxRedirects; i++) {
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        return response;
      }
      final location = Uri.tryParse(response.headers['location'] ?? '');
      if (location == null) return response;
      final next = url.resolveUri(location);
      if (next.scheme != url.scheme ||
          next.host != url.host ||
          next.port != url.port) {
        appLog('ApiKeyClient: redirect from ${url.host} to ${next.host} '
            'not followed');
        return response;
      }
      await response.stream.drain<void>();
      url = next;
      response = await _inner.send(http.Request(request.method, next)
        ..followRedirects = false
        ..persistentConnection = request.persistentConnection
        ..headers.addAll(request.headers));
    }
    return response;
  }

  @override
  void close() => _inner.close();
}

/// The server the REST APIs are reached on (the app's configured connection), or
/// null while there is none. Used by the REST clients and the trip previews, so
/// the API key goes to the same server.
String? storedApiServer(SharedPreferences prefs) {
  final server = prefs.getString('mqtt_server');
  return server == null || server.isEmpty ? null : server;
}

/// [certificateExemptHost] for the stored server.
String? storedCertificateExemptHost(SharedPreferences prefs) =>
    certificateExemptHost(
      prefs.getBool(OvmsApiClient.prefsKeyIgnoreSslErrors) ?? false,
      'https://${storedApiServer(prefs) ?? ''}',
    );

/// [path] percent-encoded segment by segment, or null when a segment is `.` or
/// `..`.
///
/// Ids in these paths come from the user, the module or the server; a raw `?`
/// or `#` would rewrite the request. `.` and `..` (also spelt `%2E%2E`) are
/// refused, because the request carries the API key. Empty segments are dropped.
///
/// The path is split on `/` before anything is decoded, so an id that may
/// contain a `/` must be interpolated through [apiSegment]. Segments are decoded
/// and encoded again, so nothing is encoded twice.
String? encodeApiPath(String path) {
  final out = <String>[];
  for (final raw in path.split('/')) {
    if (raw.isEmpty) continue;
    String segment;
    try {
      segment = Uri.decodeComponent(raw);
    } catch (_) {
      // A `%` that starts no escape is a literal one.
      segment = raw;
    }
    if (segment == '.' || segment == '..') return null;
    out.add(Uri.encodeComponent(segment));
  }
  return out.join('/');
}

/// [value] as exactly one path segment, for an id interpolated into a path for
/// [OvmsApiClient]: `vehicles/${apiSegment(id)}/trips`.
///
/// Encodes every character that is path syntax, `/` included. An id that cannot
/// be a segment (empty, `.`, `..`) becomes `..`, which [encodeApiPath] refuses,
/// so the request fails as an [OvmsApiException] instead of addressing another
/// endpoint.
String apiSegment(Object value) {
  final text = value.toString();
  if (text.isEmpty || text == '.' || text == '..') return '..';
  return Uri.encodeComponent(text);
}

/// Shared transport for the OVMS REST APIs: base URL from prefs, the
/// `X-API-Key` header, the timeout, and turning a response into a value or an
/// [OvmsApiException]. Subclasses supply [apiPath] and their typed methods.
///
/// Every request is bounded by [timeout]; `http` alone waits on the OS socket
/// timeout, minutes on a stalled mobile link.
abstract class OvmsApiClient {
  OvmsApiClient({
    required this.apiPath,
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _injectedClient = client;

  /// The switch on the server settings screen that accepts an untrusted
  /// certificate. Also read by MQTT and the PyOVMS login.
  static const String prefsKeyIgnoreSslErrors = 'mqtt_ignore_ssl_errors';

  /// Path segment between the host and the resource, e.g. `karto/v1`.
  final String apiPath;

  /// Per-request ceiling, applied to the whole send/receive cycle.
  final Duration timeout;

  /// Set only by tests.
  final http.Client? _injectedClient;

  /// The transport, built on first use for the certificate exemption in force
  /// ([_transportHost]) and rebuilt when that changes: a client held for the
  /// whole run must follow the "ignore TLS errors" switch in both directions.
  http.Client? _transport;
  String? _transportHost;

  /// Transports replaced while requests were out on them. Closing is a forced
  /// close, so they are closed once nothing is in flight.
  final List<http.Client> _retired = [];

  bool _disposed = false;

  /// Requests sent and not yet answered. [dispose] keeps the transport open
  /// until they are: a DELETE cut off mid-flight would be reported as failed
  /// although the server may have done it.
  int _inFlight = 0;

  Future<http.Client> _clientFor() async {
    final injected = _injectedClient;
    if (injected != null) return injected;
    final allowed = await exemptHost();
    final current = _transport;
    if (current != null && allowed == _transportHost) return current;
    if (current != null) _retired.add(current);
    _transportHost = allowed;
    return _transport = buildTransport(allowed);
  }

  /// [certificateExemptHost] for this client, read from the stored server.
  ///
  /// Answers null when anything goes wrong: an unreadable preference is never a
  /// reason to loosen TLS.
  @visibleForTesting
  Future<String?> exemptHost() async {
    try {
      return storedCertificateExemptHost(await SharedPreferences.getInstance());
    } catch (_) {
      return null;
    }
  }

  /// The transport for [exemptHost]; null validates every certificate.
  @protected
  http.Client buildTransport(String? exemptHost) =>
      serverHttpClient(exemptHost);

  /// Label used in log lines.
  String get _tag => runtimeType.toString();

  @visibleForTesting
  Future<Uri> resolve(String path, {Map<String, String>? query}) async {
    final server = storedApiServer(await SharedPreferences.getInstance());
    if (server == null) {
      throw OvmsApiException(
        OvmsApiErrorKind.notConfigured,
        technicalMessage: 'No server address configured',
      );
    }
    return Uri.parse('https://$server/api/$apiPath/${_encodePath(path)}')
        .replace(queryParameters: query?.isEmpty ?? true ? null : query);
  }

  /// [encodeApiPath], with a refused path thrown as an [OvmsApiException].
  String _encodePath(String path) =>
      encodeApiPath(path) ??
      (throw OvmsApiException(
        OvmsApiErrorKind.unknown,
        technicalMessage: 'Illegal path segment in "$path"',
      ));

  Future<Map<String, String>> _headers() async {
    final apiKey = await SecureCredentialStore.readApiKey();
    return {
      'Accept': 'application/json',
      if (apiKey != null && apiKey.isNotEmpty) 'X-API-Key': apiKey,
    };
  }

  /// GETs [path] and hands the decoded JSON to [parse].
  ///
  /// [parse] runs inside the error boundary: a shape mismatch becomes
  /// [OvmsApiErrorKind.badResponse], not a raw `TypeError`.
  ///
  /// [expectedStatus] is the set that counts as success. A 204 in it hands
  /// [parse] null.
  ///
  /// [parseInBackground] decodes and parses a body past
  /// [backgroundParseThreshold] in a short-lived isolate, to keep the UI smooth.
  /// [parse] must then be sendable: a top-level or static function, or a closure
  /// that captures no client, socket or `this`.
  Future<T> getJson<T>(
    String path, {
    Map<String, String>? query,
    Set<int> expectedStatus = const {200},
    bool parseInBackground = false,
    required T Function(dynamic json) parse,
  }) async {
    final response = await _send(() async {
      final uri = await resolve(path, query: query);
      return (await _clientFor()).get(uri, headers: await _headers());
    }, path);

    _requireStatus(response, path, expected: expectedStatus);

    try {
      if (response.statusCode == 204) return parse(null);
      final bytes = response.bodyBytes;
      if (parseInBackground && bytes.length > backgroundParseThreshold) {
        return await _parseInIsolate(bytes, parse);
      }
      return parse(jsonDecode(response.body));
    } catch (e) {
      throw OvmsApiException(
        OvmsApiErrorKind.badResponse,
        statusCode: response.statusCode,
        technicalMessage: 'Could not parse response for $path: $e',
      );
    }
  }

  /// Body size from which [getJson]'s `parseInBackground` leaves the UI isolate.
  /// Below it, starting an isolate costs more than the parse.
  static const int backgroundParseThreshold = 64 * 1024;

  /// Static, so the closure sent to the isolate captures only its two arguments;
  /// one built in [getJson] would drag along `this` and the HTTP client, which
  /// cannot cross. JSON is UTF-8 (RFC 8259), as in `response.body`.
  static Future<T> _parseInIsolate<T>(
          Uint8List bytes, T Function(dynamic json) parse) =>
      Isolate.run(() => parse(jsonDecode(utf8.decode(bytes))));

  /// POSTs [body] as JSON to [path] and hands the decoded response to [parse],
  /// with the same error boundary as [getJson].
  ///
  /// [expectedStatus] is the set that counts as success, 200 alone by default; a
  /// creating endpoint answers 201 and has to say so.
  Future<T> postJson<T>(
    String path, {
    Map<String, String>? query,
    required Object body,
    Set<int> expectedStatus = const {200},
    required T Function(dynamic json) parse,
  }) async {
    final (value, _) = await postJsonWithStatus<T>(
      path,
      query: query,
      body: body,
      expectedStatus: expectedStatus,
      parse: parse,
    );
    return value;
  }

  /// [postJson], also returning the status, for an endpoint where two statuses
  /// both succeed but mean different things (a backup upload: 201 for a new row,
  /// 200 for an existing one).
  Future<(T, int)> postJsonWithStatus<T>(
    String path, {
    Map<String, String>? query,
    required Object body,
    Set<int> expectedStatus = const {200},
    required T Function(dynamic json) parse,
  }) async {
    final response = await _send(() async {
      final uri = await resolve(path, query: query);
      return (await _clientFor()).post(
        uri,
        headers: {...await _headers(), 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
    }, path);

    _requireStatus(response, path, expected: expectedStatus);

    try {
      return (parse(jsonDecode(response.body)), response.statusCode);
    } catch (e) {
      throw OvmsApiException(
        OvmsApiErrorKind.badResponse,
        statusCode: response.statusCode,
        technicalMessage: 'Could not parse response for $path: $e',
      );
    }
  }

  /// PUTs [body] as JSON to [path] and hands the decoded response to [parse].
  ///
  /// The PyOVMS vehicle endpoint is a partial update, so [body] must carry only
  /// what is being changed: a full object would overwrite fields the screen
  /// never showed, and a null clears one.
  ///
  /// [expectedStatus] as on [postJson].
  Future<T> putJson<T>(
    String path, {
    Map<String, String>? query,
    required Object body,
    Set<int> expectedStatus = const {200},
    required T Function(dynamic json) parse,
  }) async {
    final response = await _send(() async {
      final uri = await resolve(path, query: query);
      return (await _clientFor()).put(
        uri,
        headers: {...await _headers(), 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
    }, path);

    _requireStatus(response, path, expected: expectedStatus);

    try {
      return parse(jsonDecode(response.body));
    } catch (e) {
      throw OvmsApiException(
        OvmsApiErrorKind.badResponse,
        statusCode: response.statusCode,
        technicalMessage: 'Could not parse response for $path: $e',
      );
    }
  }

  /// PATCHes [body] as JSON to [path] and hands the decoded response to
  /// [parse]. Same contract as [putJson].
  Future<T> patchJson<T>(
    String path, {
    Map<String, String>? query,
    required Object body,
    Set<int> expectedStatus = const {200},
    required T Function(dynamic json) parse,
  }) async {
    final response = await _send(() async {
      final uri = await resolve(path, query: query);
      return (await _clientFor()).patch(
        uri,
        headers: {...await _headers(), 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
    }, path);

    _requireStatus(response, path, expected: expectedStatus);

    try {
      return parse(jsonDecode(response.body));
    } catch (e) {
      throw OvmsApiException(
        OvmsApiErrorKind.badResponse,
        statusCode: response.statusCode,
        technicalMessage: 'Could not parse response for $path: $e',
      );
    }
  }

  /// GETs [path] as raw bytes (GPX/KML exports).
  Future<Uint8List> getBytes(String path) async {
    final response = await _send(() async {
      final uri = await resolve(path);
      return (await _clientFor()).get(uri, headers: await _headers());
    }, path);

    _requireStatus(response, path, expected: const {200});
    return response.bodyBytes;
  }

  /// DELETEs [path]. Accepts 204 and 200, since servers differ.
  Future<void> delete(String path) async {
    final response = await _send(() async {
      final uri = await resolve(path);
      return (await _clientFor()).delete(uri, headers: await _headers());
    }, path);

    _requireStatus(response, path, expected: const {200, 204});
  }

  /// Runs [request] under the timeout and maps transport failures to
  /// [OvmsApiException]. One thrown inside (by [resolve]) passes through.
  Future<http.Response> _send(
    Future<http.Response> Function() request,
    String path,
  ) async {
    // A request after dispose would build a transport nobody closes.
    if (_disposed) {
      throw _logged(OvmsApiException(
        OvmsApiErrorKind.unknown,
        technicalMessage: 'Request to $path after dispose',
      ));
    }
    _inFlight++;
    try {
      return await request().timeout(timeout);
    } on OvmsApiException {
      rethrow;
    } on TimeoutException {
      throw _logged(OvmsApiException(
        OvmsApiErrorKind.timeout,
        technicalMessage:
            'Request to $path timed out after ${timeout.inSeconds}s',
      ));
    } on SocketException catch (e) {
      throw _logged(OvmsApiException(
        OvmsApiErrorKind.network,
        technicalMessage: 'Network error for $path: ${e.osError?.message ?? e.message}',
      ));
    } on HandshakeException catch (e) {
      throw _logged(OvmsApiException(
        OvmsApiErrorKind.network,
        technicalMessage: 'TLS error for $path: ${e.message}',
      ));
    } on http.ClientException catch (e) {
      throw _logged(OvmsApiException(
        OvmsApiErrorKind.network,
        technicalMessage: 'HTTP client error for $path: ${e.message}',
      ));
    } catch (e) {
      throw _logged(OvmsApiException(
        OvmsApiErrorKind.unknown,
        technicalMessage: 'Unexpected error for $path: $e',
      ));
    } finally {
      _inFlight--;
      if (_inFlight == 0) {
        if (_disposed) {
          _close();
        } else {
          _closeRetired();
        }
      }
    }
  }

  void _requireStatus(
    http.Response response,
    String path, {
    required Set<int> expected,
  }) {
    if (expected.contains(response.statusCode)) return;

    final kind = switch (response.statusCode) {
      401 || 403 => OvmsApiErrorKind.unauthorized,
      404 => OvmsApiErrorKind.notFound,
      _ => OvmsApiErrorKind.server,
    };
    throw _logged(OvmsApiException(
      kind,
      statusCode: response.statusCode,
      technicalMessage: '$path returned ${response.statusCode}',
      detail: _detailOf(response),
    ));
  }

  /// The `detail` of a FastAPI error body, if the body is one.
  static String? _detailOf(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      final detail = decoded is Map ? decoded['detail'] : null;
      return detail is String ? detail : null;
    } catch (_) {
      return null;
    }
  }

  OvmsApiException _logged(OvmsApiException e) {
    appLog('$_tag: $e');
    return e;
  }

  /// Closes the underlying HTTP client once every request in flight has answered
  /// or timed out. Nothing can be sent after it. Safe to call more than once.
  ///
  /// Whoever holds a service as a field must call this in `dispose()`, or it
  /// leaks a connection pool per instance.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_inFlight == 0) _close();
  }

  void _close() {
    _injectedClient?.close();
    _transport?.close();
    _transport = null;
    _closeRetired();
  }

  void _closeRetired() {
    for (final client in _retired) {
      client.close();
    }
    _retired.clear();
  }
}
