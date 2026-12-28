import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:html/parser.dart' as html_parser;
import 'package:passkeys/authenticator.dart';
import 'package:passkeys/types.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart'
    show certificateExemptHost, serverHttpClient, storedApiServer,
        storedCertificateExemptHost;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Upper bound on every HTTP call in this service, as in `OvmsApiClient`.
const Duration _httpTimeout = Duration(seconds: 20);

/// Applies [_httpTimeout] to every request made through the wrapped client, so
/// no call site can be unbounded: `http` alone waits on the OS socket timeout,
/// minutes behind a captive portal.
///
/// The timeout on [send] covers the headers only; the byte stream carries its
/// own per-chunk timeout, or a server that stops mid-body would hang forever.
class _TimeoutClient extends http.BaseClient {
  _TimeoutClient(this._inner);

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request).timeout(_httpTimeout);
    return http.StreamedResponse(
      response.stream.timeout(_httpTimeout),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}

enum LoginResultType { success, needsTotp, needsWebAuthn, failure }

/// Why a login step failed, for the screen to translate. The server's own
/// `detail` travels beside it as `errorMessage`, untranslated, and is shown
/// when there is no kind for the failure.
enum LoginFailureKind {
  /// No answer, or the connection broke mid-request.
  network,

  /// An answer the app cannot read: a missing redirect, a page without its
  /// CSRF token, a token without its two halves.
  unexpectedResponse,
  invalidCredentials,

  /// The account has TOTP and the caller cannot ask for a code.
  totpRequired,
  totpInvalid,

  /// The web session was gone before the step could finish.
  sessionExpired,
  rateLimited,

  /// The server refused to begin a passkey ceremony.
  passkeyStartFailed,

  /// The account has no passkey registered for passwordless login.
  noPasskeyRegistered,

  /// This device holds no passkey for this server.
  noPasskeyOnDevice,

  /// The user dismissed the platform's passkey prompt.
  passkeyCancelled,
  passkeyFailed,

  /// The passkey is registered, but not as this account's second factor.
  passkeyNotSecondFactor,

  /// The challenge expired before the assertion arrived.
  passkeyExpired,
}

class LoginResult {
  final LoginResultType type;

  /// The server's own wording, when it gave one. See [LoginFailureKind].
  final String? errorMessage;
  final LoginFailureKind? failure;
  LoginResult(this.type, {this.errorMessage, this.failure});
}

class ApiKeyResult {
  final String prefix;
  final String fullKey;
  ApiKeyResult({required this.prefix, required this.fullKey});
}

/// Outcome of [PyovmsApiService.provisionDeviceToken].
///
/// [unsupported] and [useWebFlow] are not failures: the server or the account
/// cannot use the JSON endpoint, and the caller falls back to the legacy web
/// flow. Everything else ends the attempt.
enum DeviceTokenOutcome {
  success,
  totpRequired,
  totpInvalid,
  invalidCredentials,
  useWebFlow,
  unsupported,
  rateLimited,
  error,
}

class DeviceTokenResult {
  final DeviceTokenOutcome outcome;
  final ApiKeyResult? apiKey;

  /// The server's own wording, when it gave one. See [LoginFailureKind].
  final String? errorMessage;
  final LoginFailureKind? failure;
  DeviceTokenResult(this.outcome,
      {this.apiKey, this.errorMessage, this.failure});

  /// Whether the caller should retry with the legacy [PyovmsApiService.login]
  /// flow instead of showing an error.
  bool get shouldFallBack =>
      outcome == DeviceTokenOutcome.unsupported ||
      outcome == DeviceTokenOutcome.useWebFlow;
}

class PyovmsApiService {
  final String _baseUrl;
  final http.Client _client;
  final Map<String, String> _cookies = {};
  String? _lastResponseBody;
  String? _lastErrorMessage;
  LoginFailureKind? _lastFailure;
  final PasskeyAuthenticator _passkeyAuthenticator = PasskeyAuthenticator();

  /// [ignoreSslErrors] accepts a self-signed / untrusted certificate of a
  /// custom PyOVMS server. The exemption covers [baseUrl]'s host and nothing
  /// else (see [certificateExemptHost]). Leave it false for the predefined
  /// servers, whose certificates are trusted.
  ///
  /// [client] is for tests only.
  PyovmsApiService({
    String baseUrl = 'https://turboserv.0-c.de',
    bool ignoreSslErrors = false,
    @visibleForTesting http.Client? client,
  }) : this._(
            baseUrl, certificateExemptHost(ignoreSslErrors, baseUrl), client);

  /// The service for the stored server, or null while none is stored.
  ///
  /// Everything after the login must reach PyOVMS through here: it carries the
  /// certificate exemption the user granted ([storedCertificateExemptHost]),
  /// for that host only. Without it a self-signed server fails every call.
  static PyovmsApiService? forStoredServer(
    SharedPreferences prefs, {
    @visibleForTesting http.Client? client,
  }) {
    final server = storedApiServer(prefs);
    if (server == null) return null;
    return PyovmsApiService._(
        'https://$server', storedCertificateExemptHost(prefs), client);
  }

  PyovmsApiService._(this._baseUrl, String? exemptHost, http.Client? client)
      : _exemptHost = exemptHost,
        _client = client ?? _createClient(exemptHost);

  /// The host whose certificate this service accepts unvalidated, or null.
  final String? _exemptHost;

  @visibleForTesting
  String? get debugExemptHost => _exemptHost;

  static http.Client _createClient(String? allowed) {
    return _TimeoutClient(serverHttpClient(allowed));
  }

  /// What a thrown [error] means for the user. Only a transport failure (no
  /// answer, connection refused or broken, certificate refused) is
  /// [LoginFailureKind.network]. Anything else was thrown reading an answer
  /// that did arrive, so "check your connection" would mislead.
  static LoginFailureKind _failureOf(Object error) => switch (error) {
        IOException() || TimeoutException() || http.ClientException() =>
          LoginFailureKind.network,
        _ => LoginFailureKind.unexpectedResponse,
      };

  String? get lastErrorMessage => _lastErrorMessage;

  /// The kind of the last failure of [createApiKey] or the provisioning calls,
  /// for the screen to word.
  LoginFailureKind? get lastFailure => _lastFailure;

  void _updateSessionState(http.Response response) {
    String? rawCookieHeader = response.headers['set-cookie'];
    if (rawCookieHeader != null) {
      var cookieStrings =
          rawCookieHeader.split(RegExp(r',(?=\s?[a-zA-Z0-9_-]+=)'));
      for (var cookieString in cookieStrings) {
        if (cookieString.contains('=')) {
          var parts = cookieString.split(';')[0].split('=');
          if (parts.length >= 2) {
            _cookies[parts[0].trim()] = parts.sublist(1).join('=').trim();
          }
        }
      }
      appLog(
          "PyovmsApiService: Cookies updated: ${_cookies.keys.toList()}");
    }
  }

  Map<String, String> _getHeaders({String? referer}) {
    Map<String, String> headers = {
      'Content-Type': 'application/x-www-form-urlencoded',
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
      'User-Agent': 'OVMS-Connect-App/1.0',
      'Origin': _baseUrl,
      'Referer': referer ?? _baseUrl,
    };
    if (_cookies.isNotEmpty) {
      headers['Cookie'] =
          _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
    }
    return headers;
  }

  String _extractCsrfToken(String htmlBody) => extractCsrfToken(htmlBody);

  /// Shapes a platform assertion into the `credential` object that
  /// `/webauthn/auth/complete` and `/webauthn/2fa/complete` expect: standard
  /// WebAuthn JSON with the assertion fields nested under `response`.
  ///
  /// Read off the typed fields, never off `toJson()`, whose shape changes
  /// between versions of the passkeys package. An empty `userHandle` is left
  /// out, as browsers do.
  @visibleForTesting
  static Map<String, dynamic> webauthnCredentialPayload(
      AuthenticateResponseType r) {
    final response = <String, dynamic>{
      'clientDataJSON': r.clientDataJSON,
      'authenticatorData': r.authenticatorData,
      'signature': r.signature,
    };
    if (r.userHandle.isNotEmpty) {
      response['userHandle'] = r.userHandle;
    }
    return {
      'id': r.id,
      'rawId': r.rawId,
      'type': 'public-key',
      'response': response,
    };
  }

  /// Finds the CSRF token of a PyOVMS page, in whichever form that server
  /// version renders it.
  ///
  /// Current templates set it once, in `base.html`, as
  /// `window.csrfToken = "…";`, and the WebAuthn pages write
  /// `csrf_token: window.csrfToken || '…'`. Older servers render a hidden
  /// input, a meta tag or a bare inline literal.
  @visibleForTesting
  static String extractCsrfToken(String htmlBody) {
    try {
      var document = html_parser.parse(htmlBody);

      var csrfInput = document.querySelector('input[name="csrf_token"]');
      if (csrfInput != null) {
        final value = csrfInput.attributes['value'] ?? '';
        if (value.isNotEmpty) {
          appLog(
              "PyovmsApiService: Found CSRF token in input[name='csrf_token']");
          return value;
        }
      }

      var csrfMeta = document.querySelector('meta[name="csrf-token"]');
      if (csrfMeta != null) {
        final value = csrfMeta.attributes['content'] ?? '';
        if (value.isNotEmpty) {
          appLog("PyovmsApiService: Found CSRF token in meta tag");
          return value;
        }
      }

      var csrfData = document.querySelector('[data-csrf-token]');
      if (csrfData != null) {
        final value = csrfData.attributes['data-csrf-token'] ?? '';
        if (value.isNotEmpty) {
          appLog("PyovmsApiService: Found CSRF token in data attribute");
          return value;
        }
      }

      // Any form whose action contains "create"
      var forms = document.querySelectorAll('form');
      for (var form in forms) {
        var action = form.attributes['action'] ?? '';
        if (action.contains('create')) {
          var hiddenCsrf = form.querySelector('input[name="csrf_token"]');
          if (hiddenCsrf != null) {
            final value = hiddenCsrf.attributes['value'] ?? '';
            if (value.isNotEmpty) {
              appLog("PyovmsApiService: Found CSRF token in form");
              return value;
            }
          }
        }
      }

      // Current servers: window.csrfToken = "...", rendered through `tojson` and
      // so double-quoted, but either quote is accepted.
      final windowToken =
          RegExp(r"window\.csrfToken\s*=\s*[\x22']([^\x22']+)[\x22']")
              .firstMatch(htmlBody);
      if (windowToken != null && windowToken.group(1) != null) {
        final value = windowToken.group(1)!.trim();
        if (value.isNotEmpty) {
          appLog("PyovmsApiService: Found CSRF token in window.csrfToken");
          return value;
        }
      }

      // Inline JavaScript: csrf_token: '...' or
      // csrf_token: window.csrfToken || '...'
      final inlineSingleQuote =
          RegExp(r"csrf_token\s*:\s*(?:window\.csrfToken\s*\|\|\s*)?'([^']+)'")
              .firstMatch(htmlBody);
      if (inlineSingleQuote != null && inlineSingleQuote.group(1) != null) {
        final value = inlineSingleQuote.group(1)!.trim();
        if (value.isNotEmpty) {
          appLog(
              "PyovmsApiService: Found CSRF token in inline JavaScript (single quotes)");
          return value;
        }
      }

      // The same with double quotes
      final inlineDoubleQuote =
          RegExp(r'csrf_token\s*:\s*(?:window\.csrfToken\s*\|\|\s*)?"([^"]+)"')
              .firstMatch(htmlBody);
      if (inlineDoubleQuote != null && inlineDoubleQuote.group(1) != null) {
        final value = inlineDoubleQuote.group(1)!.trim();
        if (value.isNotEmpty) {
          appLog(
              "PyovmsApiService: Found CSRF token in inline JavaScript (double quotes)");
          return value;
        }
      }

      appLog("PyovmsApiService: No CSRF token found in page");
    } catch (e) {
      appLog("PyovmsApiService: Error extracting CSRF token: $e");
    }
    return '';
  }

  /// Provisions a device API key in a single JSON request, without cookie or
  /// session. Preferred over the legacy web flow ([login], [submitTotp],
  /// [createApiKey]), which scrapes the web UI.
  ///
  /// Older servers answer 404. Treat [DeviceTokenOutcome.unsupported] and
  /// [DeviceTokenOutcome.useWebFlow] as "fall back to the legacy flow", not as
  /// errors.
  Future<DeviceTokenResult> provisionDeviceToken({
    required String username,
    required String password,
    required String deviceName,
    String? totpCode,
  }) async {
    _lastErrorMessage = null;
    _lastFailure = null;
    final uri = Uri.parse('$_baseUrl/api/v1/auth/device-token');
    appLog(
        "PyovmsApiService: Provisioning device token (TOTP: ${totpCode != null ? 'yes' : 'no'})");

    try {
      final response = await _client.post(
        uri,
        // Deliberately no Cookie header: this endpoint is stateless and must not
        // depend on a session we might already hold.
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'username': username,
          'password': password,
          'device_name': deviceName,
          if (totpCode != null && totpCode.isNotEmpty) 'totp_code': totpCode,
        }),
      );

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final mqttUsername = (data['mqtt_username'] ?? data['key_prefix'] ?? '') as String;
        final mqttPassword = (data['mqtt_password'] ?? data['api_key'] ?? '') as String;
        if (mqttUsername.isEmpty || mqttPassword.isEmpty) {
          _lastFailure = LoginFailureKind.unexpectedResponse;
          return DeviceTokenResult(DeviceTokenOutcome.error,
              failure: _lastFailure);
        }
        appLog("PyovmsApiService: Device token provisioned successfully.");
        return DeviceTokenResult(
          DeviceTokenOutcome.success,
          apiKey: ApiKeyResult(prefix: mqttUsername, fullKey: mqttPassword),
        );
      }

      // Older server without the endpoint: the caller retries with the web flow.
      if (response.statusCode == 404) {
        appLog(
            "PyovmsApiService: Device token endpoint not available, falling back.");
        return DeviceTokenResult(DeviceTokenOutcome.unsupported);
      }

      String reason = '';
      String detail = '';
      try {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        reason = (data['reason'] ?? '') as String;
        detail = (data['detail'] ?? '') as String;
      } catch (_) {
        // 422 from request validation has a different shape; the generic
        // message below covers it.
      }
      _lastErrorMessage = detail.isNotEmpty ? detail : null;

      switch (reason) {
        case 'totp_required':
          return DeviceTokenResult(DeviceTokenOutcome.totpRequired);
        case 'totp_invalid':
          return DeviceTokenResult(DeviceTokenOutcome.totpInvalid,
              errorMessage: detail, failure: LoginFailureKind.totpInvalid);
        case 'invalid_credentials':
          return DeviceTokenResult(DeviceTokenOutcome.invalidCredentials,
              errorMessage: detail,
              failure: LoginFailureKind.invalidCredentials);
        case 'use_web_flow':
          // WebAuthn accounts cannot be provisioned over JSON; the legacy flow
          // can drive the authenticator.
          appLog(
              "PyovmsApiService: Account requires the web flow, falling back.");
          return DeviceTokenResult(DeviceTokenOutcome.useWebFlow);
        case 'rate_limited':
          return DeviceTokenResult(DeviceTokenOutcome.rateLimited,
              errorMessage: detail, failure: LoginFailureKind.rateLimited);
      }

      if (response.statusCode == 429) {
        return DeviceTokenResult(DeviceTokenOutcome.rateLimited,
            errorMessage: detail, failure: LoginFailureKind.rateLimited);
      }

      appLog(
          "PyovmsApiService: Device token failed, status ${response.statusCode}.");
      return DeviceTokenResult(DeviceTokenOutcome.error, errorMessage: detail);
    } catch (e) {
      appLog("PyovmsApiService: Exception during device provisioning: $e");
      _lastFailure = _failureOf(e);
      return DeviceTokenResult(DeviceTokenOutcome.error,
          failure: _lastFailure);
    }
  }

  /// The second factor a login redirect asks for, or null when it asks for
  /// none. Applies to passkey logins too: a passkey replaces the password, not
  /// the second factor.
  ///
  /// Fetches the form page, so that [submitTotp] / [submitWebAuthn] find its
  /// CSRF token in [_lastResponseBody].
  Future<LoginResult?> _secondFactorFor(Uri redirectUri,
      {required String referer}) async {
    final path = redirectUri.path;
    final LoginResultType type;
    if (path.endsWith('/login/totp')) {
      type = LoginResultType.needsTotp;
    } else if (path.contains('/login/webauthn') ||
        path.contains('/profile/login/webauthn')) {
      type = LoginResultType.needsWebAuthn;
    } else {
      return null;
    }
    final page =
        await _client.get(redirectUri, headers: _getHeaders(referer: referer));
    _updateSessionState(page);
    _lastResponseBody = page.body;
    return LoginResult(type);
  }

  Future<LoginResult> login(String username, String password) async {
    appLog("PyovmsApiService: Starting login flow for $_baseUrl...");
    try {
      appLog("PyovmsApiService: GET /login to acquire session cookie.");
      final getResponse = await _client.get(Uri.parse('$_baseUrl/login'));
      _updateSessionState(getResponse);

      final csrfToken = _extractCsrfToken(getResponse.body);
      appLog(
          "PyovmsApiService: CSRF token for login: ${csrfToken.isNotEmpty ? 'found' : 'not found'}");

      final Map<String, String> body = {
        'username': username,
        'password': password,
        'csrf_token': csrfToken,
      };

      appLog("PyovmsApiService: POST /login with credentials.");
      final request = http.Request('POST', Uri.parse('$_baseUrl/login'))
        ..headers.addAll(_getHeaders(referer: '$_baseUrl/login'))
        ..followRedirects = false
        ..bodyFields = body;

      final streamedResponse = await _client.send(request);
      final postResponse = await http.Response.fromStream(streamedResponse);
      _updateSessionState(postResponse);

      if (postResponse.statusCode == 303) {
        final location = postResponse.headers['location'];
        if (location == null) {
          return LoginResult(LoginResultType.failure,
              failure: LoginFailureKind.unexpectedResponse);
        }

        final Uri redirectUri = location.startsWith('http')
            ? Uri.parse(location)
            : Uri.parse('$_baseUrl$location');
        appLog(
            "PyovmsApiService: Login redirected to: ${redirectUri.path}");

        final secondFactor =
            await _secondFactorFor(redirectUri, referer: '$_baseUrl/login');
        if (secondFactor != null) {
          return secondFactor;
        } else if (redirectUri.path.endsWith('/dashboard')) {
          return LoginResult(LoginResultType.success);
        } else if (redirectUri.path.contains('error_message=')) {
          // The server's own wording, carried in the URL.
          final raw = redirectUri.queryParameters['error_message'];
          return LoginResult(LoginResultType.failure,
              errorMessage: raw == null ? null : Uri.decodeComponent(raw),
              failure: LoginFailureKind.unexpectedResponse);
        } else if (redirectUri.path.contains('/login')) {
          return LoginResult(LoginResultType.failure,
              failure: LoginFailureKind.invalidCredentials);
        } else {
          appLog(
              "PyovmsApiService: Unexpected redirect to: ${redirectUri.path}");
          return LoginResult(LoginResultType.failure,
              failure: LoginFailureKind.unexpectedResponse);
        }
      } else {
        appLog(
            "PyovmsApiService: Login response status: ${postResponse.statusCode}");
        appLog(
            "PyovmsApiService: Response body: ${redactBody(postResponse.body)}");
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.unexpectedResponse);
      }
    } catch (e) {
      appLog("PyovmsApiService: Exception during login: $e");
      return LoginResult(LoginResultType.failure,
          failure: _failureOf(e));
    }
  }

  Future<LoginResult> submitTotp(String totpCode) async {
    if (_cookies.isEmpty || _lastResponseBody == null) {
      return LoginResult(LoginResultType.failure,
          failure: LoginFailureKind.sessionExpired);
    }

    appLog("PyovmsApiService: Submitting TOTP code...");
    try {
      final csrfToken = _extractCsrfToken(_lastResponseBody!);
      appLog(
          "PyovmsApiService: CSRF token for TOTP: ${csrfToken.isNotEmpty ? 'found' : 'not found'}");
      final Map<String, String> body = {
        'totp_code': totpCode,
        'csrf_token': csrfToken,
      };

      final request = http.Request('POST', Uri.parse('$_baseUrl/login/totp'))
        ..headers.addAll(_getHeaders(referer: '$_baseUrl/login/totp'))
        ..followRedirects = false
        ..bodyFields = body;

      final streamedResponse = await _client.send(request);
      final response = await http.Response.fromStream(streamedResponse);
      _updateSessionState(response);

      if (response.statusCode == 303) {
        final location = response.headers['location'];
        if (location != null) {
          final Uri redirectUri = location.startsWith('http')
              ? Uri.parse(location)
              : Uri.parse('$_baseUrl$location');
          if (redirectUri.path.endsWith('/dashboard')) {
            appLog(
                "PyovmsApiService: TOTP successful, following redirect to dashboard to finalize session.");
            final dashboardResponse = await _client.get(redirectUri,
                headers: _getHeaders(referer: '$_baseUrl/login/totp'));
            _updateSessionState(dashboardResponse);
            if (dashboardResponse.statusCode == 200 &&
                dashboardResponse.body
                    .contains('<title>PyOVMS Dashboard</title>')) {
              appLog(
                  "PyovmsApiService: Successfully landed on dashboard.");
              return LoginResult(LoginResultType.success);
            }
          } else if (redirectUri.path.contains('/login/totp')) {
            // Redirected back to the TOTP page: likely an invalid code
            return LoginResult(LoginResultType.failure,
                failure: LoginFailureKind.totpInvalid);
          } else if (redirectUri.path.contains('/login')) {
            // Redirected back to login: session expired
            return LoginResult(LoginResultType.failure,
                failure: LoginFailureKind.sessionExpired);
          }
        }
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.unexpectedResponse);
      } else {
        appLog(
            "PyovmsApiService: TOTP submission failed. Status: ${response.statusCode}");
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.totpInvalid);
      }
    } catch (e) {
      appLog("PyovmsApiService: Exception during TOTP submission: $e");
      return LoginResult(LoginResultType.failure,
          failure: _failureOf(e));
    }
  }

  Future<LoginResult> loginPasswordless() async {
    appLog(
        "PyovmsApiService: Starting passwordless WebAuthn authentication...");
    try {
      // Step 1: get the session cookie and the WebAuthn challenge
      appLog(
          "PyovmsApiService: Attempting to get session cookie and WebAuthn challenge...");

      String refererUrl = '$_baseUrl/profile/webauthn/login';

      appLog(
          "PyovmsApiService: GET /profile/webauthn/login to acquire session cookie...");
      final getResponse = await _client.get(Uri.parse(refererUrl));
      _updateSessionState(getResponse);
      final csrfToken = _extractCsrfToken(getResponse.body);
      if (csrfToken.isEmpty) {
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.unexpectedResponse);
      }

      var beginRequest = http.Request(
          'POST', Uri.parse('$_baseUrl/profile/webauthn/auth/begin'))
        ..headers.addAll(_getHeaders(referer: refererUrl))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({'csrf_token': csrfToken});

      var beginStreamedResponse = await _client.send(beginRequest);
      var beginResponse = await http.Response.fromStream(beginStreamedResponse);
      _updateSessionState(beginResponse);

      appLog(
          "PyovmsApiService: /profile/webauthn/auth/begin returned status: ${beginResponse.statusCode}");

      if (beginResponse.statusCode != 200) {
        appLog("PyovmsApiService: Response body: ${redactBody(beginResponse.body)}");

        // Only "this account has no passkey" is named; anything else is shown
        // in the server's words.
        var failure = LoginFailureKind.passkeyStartFailed;
        String? detail;
        try {
          final errorData = jsonDecode(beginResponse.body);
          if (errorData['detail'] != null) {
            detail = errorData['detail'].toString();
            if (detail.contains('No passwordless WebAuthn credentials')) {
              failure = LoginFailureKind.noPasskeyRegistered;
              detail = null;
            }
          }
        } catch (e) {
          // Non-JSON body; the kind alone covers it.
        }

        return LoginResult(LoginResultType.failure,
            errorMessage: detail, failure: failure);
      }

      final challengeData = jsonDecode(beginResponse.body);
      appLog(
          "PyovmsApiService: Received passwordless WebAuthn challenge from server.");

      final publicKeyData = challengeData['publicKey'] as Map<String, dynamic>;

      List<CredentialType>? allowCredentials;
      if (publicKeyData['allowCredentials'] != null) {
        allowCredentials = (publicKeyData['allowCredentials'] as List)
            .map((cred) => CredentialType(
                  id: cred['id'] as String,
                  type: cred['type'] as String,
                  transports:
                      (cred['transports'] as List<dynamic>?)?.cast<String>() ??
                          [],
                ))
            .toList();
      }

      final authRequest = AuthenticateRequestType(
        relyingPartyId: publicKeyData['rpId'] as String,
        challenge: publicKeyData['challenge'] as String,
        timeout: publicKeyData['timeout'] as int?,
        userVerification: publicKeyData['userVerification'] as String?,
        allowCredentials: allowCredentials,
        mediation: MediationType.Optional,
        preferImmediatelyAvailableCredentials:
            false, // Allow external security keys (USB/NFC)
      );

      // Step 2: authenticate with the passkey
      appLog(
          "PyovmsApiService: Requesting user to authenticate with passkey (passwordless)...");
      final AuthenticateResponseType platformResponse;
      try {
        platformResponse =
            await _passkeyAuthenticator.authenticate(authRequest);
      } on NoCredentialsAvailableException catch (e) {
        appLog("PyovmsApiService: No passkey available for this server: $e");
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.noPasskeyOnDevice);
      } catch (e) {
        appLog(
            "PyovmsApiService: Passkey authentication cancelled or failed: $e");
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.passkeyCancelled);
      }

      appLog(
          "PyovmsApiService: Passkey authentication completed, sending response to server...");

      // Step 3: send the assertion to the server
      final credentialPayload = webauthnCredentialPayload(platformResponse);

      // Must match the begin endpoint
      final completeUrl = '$_baseUrl/profile/webauthn/auth/complete';

      final completeRequest = http.Request('POST', Uri.parse(completeUrl))
        ..headers.addAll(_getHeaders(referer: refererUrl))
        ..headers['Content-Type'] = 'application/json'
        ..followRedirects = false
        ..body = jsonEncode({
          'credential': credentialPayload,
          'csrf_token': csrfToken,
        });

      final completeStreamedResponse = await _client.send(completeRequest);
      final completeResponse =
          await http.Response.fromStream(completeStreamedResponse);
      _updateSessionState(completeResponse);

      if (completeResponse.statusCode == 200) {
        final responseData = jsonDecode(completeResponse.body);
        if (responseData['success'] == true) {
          // `success` only means the assertion verified: an account with TOTP or
          // a second security key is sent to that form in `redirect_url`, and
          // until it is answered the server refuses the session (403, "CSRF
          // token missing").
          final redirect = responseData['redirect_url'];
          if (redirect is String && redirect.isNotEmpty) {
            final redirectUri = redirect.startsWith('http')
                ? Uri.parse(redirect)
                : Uri.parse('$_baseUrl$redirect');
            final secondFactor =
                await _secondFactorFor(redirectUri, referer: refererUrl);
            if (secondFactor != null) {
              appLog(
                  "PyovmsApiService: Passkey accepted, second factor required (${secondFactor.type}).");
              return secondFactor;
            }
          }
          appLog(
              "PyovmsApiService: Passwordless WebAuthn authentication successful.");
          return LoginResult(LoginResultType.success);
        }
      }

      appLog(
          "PyovmsApiService: Passwordless authentication failed. Status: ${completeResponse.statusCode}");
      appLog(
          "PyovmsApiService: Response body: ${redactBody(completeResponse.body)}");

      // The server's own wording, when it gave one.
      String? detail;
      try {
        final errorData = jsonDecode(completeResponse.body);
        if (errorData['detail'] != null) {
          detail = errorData['detail'].toString();
        } else if (errorData['error'] != null) {
          detail = errorData['error'].toString();
        }
      } catch (e) {
        appLog("PyovmsApiService: Could not parse error response: $e");
      }

      return LoginResult(LoginResultType.failure,
          errorMessage: detail, failure: LoginFailureKind.passkeyFailed);
    } catch (e) {
      appLog(
          "PyovmsApiService: Exception during passwordless authentication: $e");
      return LoginResult(LoginResultType.failure,
          failure: _failureOf(e));
    }
  }

  Future<LoginResult> submitWebAuthn() async {
    if (_cookies.isEmpty || _lastResponseBody == null) {
      return LoginResult(LoginResultType.failure,
          failure: LoginFailureKind.sessionExpired);
    }

    appLog("PyovmsApiService: Starting WebAuthn 2FA authentication...");
    try {
      final csrfToken = _extractCsrfToken(_lastResponseBody!);
      if (csrfToken.isEmpty) {
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.unexpectedResponse);
      }

      // Step 1: get the WebAuthn challenge
      appLog(
          "PyovmsApiService: Requesting WebAuthn challenge from server...");
      final beginRequest = http.Request(
          'POST', Uri.parse('$_baseUrl/profile/login/webauthn/begin'))
        ..headers
            .addAll(_getHeaders(referer: '$_baseUrl/profile/login/webauthn'))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({'csrf_token': csrfToken});

      final beginStreamedResponse = await _client.send(beginRequest);
      final beginResponse =
          await http.Response.fromStream(beginStreamedResponse);
      _updateSessionState(beginResponse);

      if (beginResponse.statusCode != 200) {
        appLog(
            "PyovmsApiService: Failed to get WebAuthn challenge. Status: ${beginResponse.statusCode}");
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.passkeyStartFailed);
      }

      final challengeData = jsonDecode(beginResponse.body);
      appLog(
          "PyovmsApiService: Received WebAuthn challenge from server.");

      final publicKeyData = challengeData['publicKey'] as Map<String, dynamic>;

      List<CredentialType>? allowCredentials;
      if (publicKeyData['allowCredentials'] != null) {
        allowCredentials = (publicKeyData['allowCredentials'] as List)
            .map((cred) => CredentialType(
                  id: cred['id'] as String,
                  type: cred['type'] as String,
                  transports:
                      (cred['transports'] as List<dynamic>?)?.cast<String>() ??
                          [],
                ))
            .toList();
      }

      final authRequest = AuthenticateRequestType(
        relyingPartyId: publicKeyData['rpId'] as String,
        challenge: publicKeyData['challenge'] as String,
        timeout: publicKeyData['timeout'] as int?,
        userVerification: publicKeyData['userVerification'] as String?,
        allowCredentials: allowCredentials,
        mediation: MediationType.Optional,
        preferImmediatelyAvailableCredentials:
            false, // Allow external security keys (USB/NFC)
      );

      // Step 2: authenticate with the passkey
      appLog(
          "PyovmsApiService: Requesting user to authenticate with passkey...");
      final AuthenticateResponseType platformResponse;
      try {
        platformResponse =
            await _passkeyAuthenticator.authenticate(authRequest);
      } catch (e) {
        appLog(
            "PyovmsApiService: Passkey authentication cancelled or failed: $e");
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.passkeyCancelled);
      }

      appLog(
          "PyovmsApiService: Passkey authentication completed, sending response to server...");

      // Step 3: send the assertion to the server
      final credentialPayload = webauthnCredentialPayload(platformResponse);

      final completeRequest = http.Request(
          'POST', Uri.parse('$_baseUrl/profile/login/webauthn/complete'))
        ..headers
            .addAll(_getHeaders(referer: '$_baseUrl/profile/login/webauthn'))
        ..headers['Content-Type'] = 'application/json'
        ..followRedirects = false
        ..body = jsonEncode({
          'credential': credentialPayload,
          'csrf_token': csrfToken,
        });

      final completeStreamedResponse = await _client.send(completeRequest);
      final completeResponse =
          await http.Response.fromStream(completeStreamedResponse);
      _updateSessionState(completeResponse);

      if (completeResponse.statusCode == 200) {
        final responseData = jsonDecode(completeResponse.body);
        if (responseData['success'] == true) {
          appLog("PyovmsApiService: WebAuthn 2FA successful.");
          return LoginResult(LoginResultType.success);
        }
      }

      appLog(
          "PyovmsApiService: WebAuthn submission failed. Status: ${completeResponse.statusCode}");
      appLog(
          "PyovmsApiService: Response body: ${redactBody(completeResponse.body)}");

      // Two refusals are named; anything else is shown in the server's words.
      var failure = LoginFailureKind.passkeyFailed;
      String? detail;
      try {
        final errorData = jsonDecode(completeResponse.body);
        if (errorData['detail'] != null) {
          detail = errorData['detail'].toString();
          if (detail.contains('Unknown credential') ||
              detail.contains('not configured for')) {
            failure = LoginFailureKind.passkeyNotSecondFactor;
            detail = null;
          } else if (detail.contains('expired') || detail.contains('Invalid')) {
            failure = LoginFailureKind.passkeyExpired;
            detail = null;
          }
        }
      } catch (e) {
        // Non-JSON body; the kind alone covers it.
      }

      return LoginResult(LoginResultType.failure,
          errorMessage: detail, failure: failure);
    } catch (e) {
      appLog(
          "PyovmsApiService: Exception during WebAuthn submission: $e");
      return LoginResult(LoginResultType.failure,
          failure: _failureOf(e));
    }
  }

  /// Seeds a session cookie without a login, for tests of
  /// [provisionDeviceTokenFromSession], which makes no request without one.
  @visibleForTesting
  void debugSeedSessionCookie(String name, String value) {
    _cookies[name] = value;
  }

  /// Turns an authenticated web session into a device key: the last step of
  /// the legacy web flow.
  ///
  /// Preferred over [createApiKey], whose plain user key never expires and
  /// survives the revocation on a password change. Accounts with a security key
  /// as second factor must come this way, since /api/v1/auth/device-token
  /// refuses them.
  ///
  /// Returns [DeviceTokenOutcome.unsupported] on 404; callers must then fall
  /// back to [createApiKey], or setup fails on servers without the endpoint.
  Future<DeviceTokenResult> provisionDeviceTokenFromSession(
      String deviceName) async {
    _lastErrorMessage = null;
    _lastFailure = null;
    if (_cookies.isEmpty) {
      return DeviceTokenResult(DeviceTokenOutcome.unsupported);
    }
    try {
      // This route carries the session, so the server requires the CSRF token.
      final csrfResponse = await _client.get(
        Uri.parse('$_baseUrl/profile/csrf-token'),
        headers: _getHeaders(referer: '$_baseUrl/profile'),
      );
      _updateSessionState(csrfResponse);
      String csrfToken = '';
      if (csrfResponse.statusCode == 200) {
        try {
          csrfToken =
              (jsonDecode(csrfResponse.body) as Map<String, dynamic>)['csrf_token']
                      as String? ??
                  '';
        } catch (_) {
          // Not JSON: the session did not survive. Fall back.
          return DeviceTokenResult(DeviceTokenOutcome.unsupported);
        }
      }

      final request = http.Request('POST',
          Uri.parse('$_baseUrl/api/v1/auth/device-token/from-session'))
        ..headers.addAll(_getHeaders(referer: '$_baseUrl/profile'))
        ..headers['Content-Type'] = 'application/json'
        ..headers['Accept'] = 'application/json'
        ..followRedirects = false
        ..body =
            jsonEncode({'device_name': deviceName, 'csrf_token': csrfToken});

      final streamed = await _client.send(request);
      final response = await http.Response.fromStream(streamed);
      _updateSessionState(response);

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final mqttUsername =
            (data['mqtt_username'] ?? data['key_prefix'] ?? '') as String;
        final mqttPassword =
            (data['mqtt_password'] ?? data['api_key'] ?? '') as String;
        if (mqttUsername.isEmpty || mqttPassword.isEmpty) {
          _lastFailure = LoginFailureKind.unexpectedResponse;
          return DeviceTokenResult(DeviceTokenOutcome.error,
              failure: _lastFailure);
        }
        appLog(
            "PyovmsApiService: Device token provisioned from session.");
        return DeviceTokenResult(
          DeviceTokenOutcome.success,
          apiKey: ApiKeyResult(prefix: mqttUsername, fullKey: mqttPassword),
        );
      }

      // Server predates the endpoint; the caller uses createApiKey.
      if (response.statusCode == 404) {
        appLog(
            "PyovmsApiService: from-session endpoint absent, using the API key form.");
        return DeviceTokenResult(DeviceTokenOutcome.unsupported);
      }

      String detail = '';
      try {
        detail = ((jsonDecode(response.body) as Map<String, dynamic>)['detail'] ??
            '') as String;
      } catch (_) {
        // Non-JSON body; the generic message below covers it.
      }
      _lastErrorMessage = detail.isNotEmpty ? detail : null;
      appLog(
          "PyovmsApiService: from-session provisioning failed, status ${response.statusCode}.");
      return DeviceTokenResult(DeviceTokenOutcome.error, errorMessage: detail);
    } catch (e) {
      appLog("PyovmsApiService: Exception during session provisioning: $e");
      _lastFailure = _failureOf(e);
      return DeviceTokenResult(DeviceTokenOutcome.error,
          failure: _lastFailure);
    }
  }

  Future<ApiKeyResult?> createApiKey(String keyName) async {
    _lastErrorMessage = null;
    _lastFailure = null;
    if (_cookies.isEmpty) return null;
    try {
      appLog(
          "PyovmsApiService: Getting CSRF token. Current cookies: ${_cookies.keys.toList()}");
      final csrfResponse = await _client.get(
        Uri.parse('$_baseUrl/profile/csrf-token'),
        headers: _getHeaders(referer: '$_baseUrl/profile'),
      );
      _updateSessionState(csrfResponse);

      String csrfToken = '';
      if (csrfResponse.statusCode == 200) {
        try {
          final csrfData = jsonDecode(csrfResponse.body) as Map<String, dynamic>;
          csrfToken = csrfData['csrf_token'] as String? ?? '';
          appLog("PyovmsApiService: Got CSRF token from API");
        } catch (e) {
          appLog("PyovmsApiService: Failed to parse CSRF token: $e");
        }
      } else {
        appLog(
            "PyovmsApiService: Failed to get CSRF token, status: ${csrfResponse.statusCode}");
      }

      final Map<String, String> body = {
        'key_name': keyName,
        'expires_in_days': '',
        'csrf_token': csrfToken,
      };

      appLog(
          "PyovmsApiService: Attempting to create API key named '$keyName' (CSRF: ${csrfToken.isNotEmpty ? 'yes' : 'no'})");
      final request =
          http.Request('POST', Uri.parse('$_baseUrl/profile/apikeys/create'))
            ..headers.addAll(_getHeaders(referer: '$_baseUrl/profile/apikeys'))
            ..followRedirects = false
            ..bodyFields = body;

      final streamedResponse = await _client.send(request);
      final response = await http.Response.fromStream(streamedResponse);
      _updateSessionState(response);

      if (response.statusCode == 303) {
        final location = response.headers['location'];
        if (location == null) {
          appLog(
              "PyovmsApiService: API key creation redirected but no location header found.");
          _lastFailure = LoginFailureKind.unexpectedResponse;
          return null;
        }

        final Uri redirectUri = location.startsWith('http')
            ? Uri.parse(location)
            : Uri.parse('$_baseUrl$location');
        final redirectError = redirectUri.queryParameters['error_message'];
        if (redirectError != null && redirectError.trim().isNotEmpty) {
          _lastErrorMessage = Uri.decodeComponent(redirectError);
          appLog(
              "PyovmsApiService: API key creation error: $_lastErrorMessage");
          return null;
        }

        appLog(
            "PyovmsApiService: API Key created, following redirect to ${redirectUri.toString()}");
        final finalPageResponse = await _client.get(redirectUri,
            headers: _getHeaders(referer: '$_baseUrl/profile'));
        _updateSessionState(finalPageResponse);

        var document = html_parser.parse(finalPageResponse.body);
        var newKeyDiv = document.querySelector('div[id^="new-key-"]');
        if (newKeyDiv == null) {
          appLog(
              "PyovmsApiService: Could not find new key container on final page.");
          return null;
        }

        var allCodeElements = newKeyDiv.querySelectorAll('code');
        String? prefix;
        String? fullKey;

        if (allCodeElements.length >= 2) {
          prefix = allCodeElements[0].text.trim();
          fullKey = allCodeElements[1].text.trim();
        } else if (allCodeElements.isNotEmpty) {
          prefix = allCodeElements[0].text.trim();
        }

        if (prefix != null &&
            prefix.isNotEmpty &&
            fullKey != null &&
            fullKey.isNotEmpty) {
          appLog(
              "PyovmsApiService: Successfully created and parsed API key.");
          return ApiKeyResult(prefix: prefix, fullKey: fullKey);
        } else {
          appLog(
              "PyovmsApiService: Failed to parse prefix or key from final page HTML. Prefix: ${redact(prefix)}, Key: ${redact(fullKey)}");
          _lastFailure = LoginFailureKind.unexpectedResponse;
        }
      } else {
        appLog(
            "PyovmsApiService: API key creation failed. Expected redirect, got ${response.statusCode}");
        appLog("PyovmsApiService: Response body: ${redactBody(response.body)}");

        try {
          final errorData = jsonDecode(response.body);
          if (errorData['detail'] != null) {
            appLog(
                "PyovmsApiService: Error detail: ${errorData['detail']}");
            _lastErrorMessage = errorData['detail'].toString();
          }
        } catch (e) {
          // Non-JSON body
        }
        if (_lastErrorMessage == null) {
          _lastFailure = LoginFailureKind.unexpectedResponse;
        }
      }
      return null;
    } catch (e) {
      appLog("PyovmsApiService: Exception during API key creation: $e");
      _lastFailure = _failureOf(e);
      return null;
    }
  }

  Future<bool> validateApiKey(String apiKey) async {
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/api/v1/apikeys'),
        headers: {
          'Accept': 'application/json',
          'X-API-Key': apiKey,
        },
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Resets the unread count of all the account's vehicles:
  /// `POST /api/v1/user/reset-all-badges`, authenticated via X-API-Key.
  ///
  /// [deviceId] is this install's persistent id, as in the push subscriptions:
  /// the server sends the account's other devices a silent badge reset and
  /// leaves this one out.
  Future<bool> resetAllBadges(String apiKey, {String? deviceId}) async {
    try {
      appLog("PyovmsApiService: Resetting all badges with API key");

      final uri = Uri.parse('$_baseUrl/api/v1/user/reset-all-badges');

      final response = await _client.post(
        uri,
        headers: {
          'Accept': 'application/json',
          'X-API-Key': apiKey,
          'Content-Type': 'application/json',
        },
        body: deviceId == null || deviceId.isEmpty
            ? null
            : jsonEncode({'device_id': deviceId}),
      ).timeout(_httpTimeout);

      if (response.statusCode == 200) {
        appLog("PyovmsApiService: Successfully reset all badges");
        return true;
      } else {
        appLog(
            "PyovmsApiService: Failed to reset badges. Status: ${response.statusCode}");
        appLog("PyovmsApiService: Response body: ${redactBody(response.body)}");
        return false;
      }
    } catch (e) {
      appLog("PyovmsApiService: Exception during badge reset: $e");
      return false;
    }
  }

  /// Registers a vehicle on the server (`POST /api/v1/vehicles`) with the
  /// device key from the login. Needs no administrator: the server makes the
  /// calling user the owner.
  ///
  /// The protocol is fixed to `v3`, over which PyOVMS offers its full feature
  /// set. The server syncs the broker's password and ACL files itself, so the
  /// vehicle may connect immediately.
  Future<VehicleCreateResult> createVehicle({
    required String apiKey,
    required String vehicleId,
    required String serverPassword,
    String? vehicleName,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse('$_baseUrl/api/v1/vehicles'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'X-API-Key': apiKey,
        },
        body: jsonEncode({
          'vehicle_id': vehicleId,
          if (vehicleName != null && vehicleName.isNotEmpty)
            'vehicle_name': vehicleName,
          'server_password': serverPassword,
          'protocol': 'v3',
          'notification_preference': 'v3',
        }),
      );

      if (response.statusCode == 201) {
        appLog('PyovmsApiService: registered vehicle $vehicleId');
        return VehicleCreateResult(VehicleCreateOutcome.success);
      }

      appLog('PyovmsApiService: vehicle registration failed, '
          'status ${response.statusCode}, body ${redactBody(response.body)}');

      if (response.statusCode == 401 || response.statusCode == 403) {
        return VehicleCreateResult(VehicleCreateOutcome.unauthorized);
      }

      final detail = _detailOf(response.body);
      // 400 means "this ID exists" or a malformed request; only the first is
      // worth retrying with a fresh ID.
      if (response.statusCode == 400 &&
          detail != null &&
          detail.contains('already registered')) {
        return VehicleCreateResult(VehicleCreateOutcome.idTaken);
      }
      return VehicleCreateResult(VehicleCreateOutcome.error,
          errorMessage: detail);
    } catch (e) {
      appLog('PyovmsApiService: vehicle registration threw: $e');
      return VehicleCreateResult(VehicleCreateOutcome.error);
    }
  }

  /// The vehicles this account owns, with their connection state
  /// (`GET /api/v1/vehicles`). Unlike MQTT discovery it includes vehicles that
  /// are offline.
  ///
  /// Null when the request failed, which the caller must tell apart from an
  /// account with no vehicles before offering to set up a new module.
  Future<List<PyovmsVehicleSummary>?> listVehicles(String apiKey) async {
    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/api/v1/vehicles'),
        headers: {
          'Accept': 'application/json',
          'X-API-Key': apiKey,
        },
      );
      if (response.statusCode != 200) {
        appLog('PyovmsApiService: vehicle list failed, '
            'status ${response.statusCode}');
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return null;
      return [
        for (final entry in decoded)
          if (entry is Map<String, dynamic>)
            PyovmsVehicleSummary.fromJson(entry),
      ];
    } catch (e) {
      appLog('PyovmsApiService: vehicle list threw: $e');
      return null;
    }
  }

  /// Removes a vehicle with everything recorded against it
  /// (`DELETE /api/v1/vehicles/{id}`, by [PyovmsVehicleSummary.id]).
  ///
  /// The server deletes the trip history through Karto first and answers 503,
  /// keeping the vehicle, if that fails. That has an outcome of its own because
  /// it is temporary and worth retrying.
  Future<VehicleDeleteOutcome> deleteVehicle({
    required String apiKey,
    required int id,
  }) async {
    try {
      final response = await _client.delete(
        Uri.parse('$_baseUrl/api/v1/vehicles/$id'),
        headers: {'Accept': 'application/json', 'X-API-Key': apiKey},
      );
      return switch (response.statusCode) {
        204 || 200 => VehicleDeleteOutcome.success,
        401 || 403 => VehicleDeleteOutcome.notAllowed,
        404 => VehicleDeleteOutcome.notFound,
        503 => VehicleDeleteOutcome.tripDataBusy,
        _ => VehicleDeleteOutcome.error,
      };
    } catch (e) {
      appLog('PyovmsApiService: vehicle deletion threw: $e');
      return VehicleDeleteOutcome.error;
    }
  }

  /// FastAPI's `detail`: a string for an `HTTPException`, a list of objects for
  /// a validation error.
  static String? _detailOf(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final detail = decoded['detail'];
      if (detail is String) return detail;
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] is String) return first['msg'] as String;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _client.close();
  }
}

enum VehicleCreateOutcome {
  success,

  /// The chosen vehicle ID exists on this server. IDs are unique across all
  /// accounts, so this can happen to a generated ID too.
  idTaken,

  /// The device key was rejected: expired, or revoked in the server's profile
  /// page.
  unauthorized,
  error,
}

/// One row of the account's vehicle list, as the server sees it.
class PyovmsVehicleSummary {
  const PyovmsVehicleSummary({
    this.id,
    required this.vehicleId,
    this.name,
    this.ownerUsername,
    required this.connectionType,
    this.soc,
  });

  /// The server's own row id, by which every endpoint that changes or removes
  /// a vehicle addresses it (not [vehicleId]).
  final int? id;

  /// The module's ID, the third segment of every topic it publishes on.
  final String vehicleId;

  /// The display name given when the vehicle was registered, if any.
  final String? name;

  /// The owner's account name. The broker's ACL is
  /// `ovms/<owner username>/<VEHICLEID>/#`, so it is the second segment of
  /// every topic. A passwordless (WebAuthn) login learns it only from here.
  final String? ownerUsername;

  /// `Offline`, `V2`, `V3` or `V2+V3`, as the server sends it. Not a bool: the
  /// app must be able to report "online over V2 only".
  final String connectionType;

  final double? soc;

  bool get isOnline => connectionType != 'Offline' && connectionType.isNotEmpty;

  /// Whether the vehicle is reachable over V3 (MQTT), which the app uses with
  /// PyOVMS.
  bool get isOnlineV3 => connectionType.contains('V3');

  String get displayName => (name != null && name!.isNotEmpty) ? name! : vehicleId;

  factory PyovmsVehicleSummary.fromJson(Map<String, dynamic> json) {
    // The decoded status message; absent for a vehicle that never reported.
    final status = json['latest_status_parsed'];
    final soc = status is Map ? status['soc'] : null;

    return PyovmsVehicleSummary(
      id: json['id'] is int ? json['id'] as int : null,
      vehicleId: (json['vehicle_id'] ?? '').toString(),
      name: json['vehicle_name'] as String?,
      ownerUsername: json['owner_username'] as String?,
      connectionType: (json['connection_type'] ?? 'Offline').toString(),
      soc: soc is num ? soc.toDouble() : double.tryParse('${soc ?? ''}'),
    );
  }
}

enum VehicleDeleteOutcome {
  success,
  notAllowed,
  notFound,

  /// The trip history could not be removed right now, so the server kept the
  /// vehicle. Temporary; retry.
  tripDataBusy,
  error,
}

class VehicleCreateResult {
  VehicleCreateResult(this.outcome, {this.errorMessage});
  final VehicleCreateOutcome outcome;
  final String? errorMessage;
  bool get isSuccess => outcome == VehicleCreateOutcome.success;
}
