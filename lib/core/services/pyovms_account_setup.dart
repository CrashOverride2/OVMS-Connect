import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/pyovms_api_service.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Where a login stands, for a status line the screen words.
enum AccountSetupPhase { loggingIn, twoFactor, securityKey, creatingApiKey }

/// Why a login did not end in a credential.
enum AccountSetupFailure { loginFailed, apiKeyError, error }

sealed class AccountSetupResult {
  const AccountSetupResult();
}

/// The account is set up: connection prefs and API key are written and
/// [ServerProfile] says PyOVMS. The restore offer, the MQTT connect and the
/// vehicle list are up to the screen.
class AccountSetupSuccess extends AccountSetupResult {
  const AccountSetupSuccess({
    required this.host,
    required this.port,
    required this.useTls,
    required this.ignoreSslErrors,
    required this.apiKey,
    this.username,
  });

  final String host;
  final int port;
  final bool useTls;
  final bool ignoreSslErrors;
  final ApiKeyResult apiKey;

  /// The account name, or null after a passkey login; the vehicle list learns
  /// it later from the owner of the first vehicle.
  final String? username;
}

/// The user dismissed the second-factor prompt. Nothing was written.
class AccountSetupCancelled extends AccountSetupResult {
  const AccountSetupCancelled();
}

class AccountSetupFailed extends AccountSetupResult {
  const AccountSetupFailed(this.reason, {this.message, this.failure});

  final AccountSetupFailure reason;

  /// The server's own wording (English), if any. A screen prefers [failure],
  /// then this, then a generic line for [reason].
  final String? message;

  /// What went wrong, in terms the screen can translate.
  final LoginFailureKind? failure;
}

typedef PyovmsApiServiceFactory = PyovmsApiService Function(
    String baseUrl, bool ignoreSslErrors);

/// Turns a PyOVMS account into an app credential and stores it: key reuse, the
/// device-token endpoint with its TOTP retry, and the legacy web-UI fallback
/// for older servers and security-key accounts.
///
/// Shared by all login screens, hence no `BuildContext`; the second-factor
/// prompt and the status line are callbacks.
class PyovmsAccountSetup {
  PyovmsAccountSetup({
    required this.host,
    this.port = 8883,
    this.useTls = true,
    this.ignoreSslErrors = false,
    @visibleForTesting PyovmsApiServiceFactory? apiServiceFactory,
  }) : _apiServiceFactory = apiServiceFactory ??
            ((baseUrl, ignoreSsl) =>
                PyovmsApiService(baseUrl: baseUrl, ignoreSslErrors: ignoreSsl));

  final String host;
  final int port;
  final bool useTls;
  final bool ignoreSslErrors;
  final PyovmsApiServiceFactory _apiServiceFactory;

  /// Always `https`, whatever [useTls] says about the broker: the login carries
  /// the password, the TOTP and the issued key, and every later call goes to
  /// `https://<server>` anyway (`PyovmsApiService.forStoredServer`).
  String get baseUrl => 'https://$host';

  /// Username + password. [promptTotp] is asked for a code when the account
  /// has a second factor; returning null or an empty string cancels.
  Future<AccountSetupResult> loginWithPassword({
    required String username,
    required String password,
    required String deviceKeyName,
    required Future<String?> Function() promptTotp,
    void Function(AccountSetupPhase phase)? onStatus,
    AppSettingsProvider? settings,
  }) async {
    final api = _apiServiceFactory(baseUrl, ignoreSslErrors);
    try {
      final prefs = await SharedPreferences.getInstance();

      // Reuse a still-valid key before authenticating: the device-token
      // endpoint replaces this device's key on every call and would invalidate
      // the credentials the app is connected with.
      var apiKey = await _reusableKey(api, prefs, username: username);

      // Preferred path: a single JSON request. Falls through to the web flow
      // when the server lacks the endpoint (404) or the account uses a security
      // key, which JSON cannot carry.
      if (apiKey == null) {
        onStatus?.call(AccountSetupPhase.loggingIn);
        var token = await api.provisionDeviceToken(
          username: username,
          password: password,
          deviceName: deviceKeyName,
        );

        if (token.outcome == DeviceTokenOutcome.totpRequired) {
          onStatus?.call(AccountSetupPhase.twoFactor);
          final code = await promptTotp();
          if (code == null || code.isEmpty) {
            return const AccountSetupCancelled();
          }
          onStatus?.call(AccountSetupPhase.loggingIn);
          token = await api.provisionDeviceToken(
            username: username,
            password: password,
            deviceName: deviceKeyName,
            totpCode: code,
          );
        }

        if (token.outcome == DeviceTokenOutcome.success) {
          apiKey = token.apiKey;
        } else if (!token.shouldFallBack) {
          return AccountSetupFailed(AccountSetupFailure.loginFailed,
              message: token.errorMessage, failure: token.failure);
        }
      }

      // Legacy path: drive the web UI.
      if (apiKey == null) {
        appLog('PyovmsAccountSetup: falling back to the legacy web login.');
        final login = await _completeSecondFactor(
            api, await api.login(username, password),
            promptTotp: promptTotp, onStatus: onStatus);
        if (login == null) return const AccountSetupCancelled();
        if (login.type != LoginResultType.success) {
          return AccountSetupFailed(AccountSetupFailure.loginFailed,
              message: login.errorMessage, failure: login.failure);
        }

        onStatus?.call(AccountSetupPhase.creatingApiKey);
        apiKey = await _provisionAfterWebLogin(api, deviceKeyName);
      }

      if (apiKey == null) {
        return AccountSetupFailed(AccountSetupFailure.apiKeyError,
            message: api.lastErrorMessage, failure: api.lastFailure);
      }

      await _persist(prefs, apiKey, username: username, settings: settings);
      return AccountSetupSuccess(
        host: host,
        port: port,
        useTls: useTls,
        ignoreSslErrors: ignoreSslErrors,
        apiKey: apiKey,
        username: username,
      );
    } catch (e) {
      appLog('PyovmsAccountSetup: login failed: $e');
      return const AccountSetupFailed(AccountSetupFailure.error);
    } finally {
      api.dispose();
    }
  }

  /// Passkey (WebAuthn) login, no password. The account name is not known
  /// afterwards; see [AccountSetupSuccess.username].
  ///
  /// A passkey does not replace the second factor: the account's TOTP is asked
  /// through [promptTotp], or its second security key is requested.
  Future<AccountSetupResult> loginWithPasskey({
    required String deviceKeyName,
    Future<String?> Function()? promptTotp,
    void Function(AccountSetupPhase phase)? onStatus,
    AppSettingsProvider? settings,
  }) async {
    final api = _apiServiceFactory(baseUrl, ignoreSslErrors);
    try {
      onStatus?.call(AccountSetupPhase.securityKey);
      final login = await _completeSecondFactor(
          api, await api.loginPasswordless(),
          promptTotp: promptTotp, onStatus: onStatus);
      if (login == null) return const AccountSetupCancelled();
      if (login.type != LoginResultType.success) {
        return AccountSetupFailed(AccountSetupFailure.loginFailed,
            message: login.errorMessage, failure: login.failure);
      }

      final prefs = await SharedPreferences.getInstance();
      // The stored key is not reused: a passkey login does not say which
      // account it is, and the key may belong to another one on this server.
      onStatus?.call(AccountSetupPhase.creatingApiKey);
      final apiKey = await _provisionAfterWebLogin(api, deviceKeyName);
      if (apiKey == null) {
        return AccountSetupFailed(AccountSetupFailure.apiKeyError,
            message: api.lastErrorMessage, failure: api.lastFailure);
      }

      await _persist(prefs, apiKey, settings: settings);
      return AccountSetupSuccess(
        host: host,
        port: port,
        useTls: useTls,
        ignoreSslErrors: ignoreSslErrors,
        apiKey: apiKey,
      );
    } catch (e) {
      appLog('PyovmsAccountSetup: passkey login failed: $e');
      return const AccountSetupFailed(AccountSetupFailure.error);
    } finally {
      api.dispose();
    }
  }

  /// Answers the second factor a web login asks for, if any. Null when the user
  /// dismissed the TOTP prompt; without a [promptTotp] a TOTP request is a
  /// failure.
  Future<LoginResult?> _completeSecondFactor(
    PyovmsApiService api,
    LoginResult login, {
    required Future<String?> Function()? promptTotp,
    required void Function(AccountSetupPhase phase)? onStatus,
  }) async {
    if (login.type == LoginResultType.needsTotp) {
      if (promptTotp == null) {
        return LoginResult(LoginResultType.failure,
            failure: LoginFailureKind.totpRequired);
      }
      onStatus?.call(AccountSetupPhase.twoFactor);
      final code = await promptTotp();
      if (code == null || code.isEmpty) return null;
      onStatus?.call(AccountSetupPhase.loggingIn);
      login = await api.submitTotp(code);
    }
    if (login.type == LoginResultType.needsWebAuthn) {
      onStatus?.call(AccountSetupPhase.securityKey);
      login = await api.submitWebAuthn();
    }
    return login;
  }

  /// The stored key, if it belongs to this server and this account and the
  /// server still accepts it.
  Future<ApiKeyResult?> _reusableKey(
    PyovmsApiService api,
    SharedPreferences prefs, {
    required String username,
  }) async {
    final existingServer = prefs.getString('mqtt_server');
    final existingPrefix = prefs.getString('mqtt_username');
    final existingKey = await SecureCredentialStore.readApiKey();
    if (existingServer != host ||
        existingPrefix == null ||
        existingPrefix.isEmpty ||
        existingKey == null ||
        existingKey.isEmpty) {
      return null;
    }
    if (prefs.getString('ovms_username') != username) {
      return null;
    }
    if (!await api.validateApiKey(existingKey)) return null;
    appLog('PyovmsAccountSetup: reusing the existing API key.');
    return ApiKeyResult(prefix: existingPrefix, fullKey: existingKey);
  }

  /// Obtains the device credential after an interactive web login.
  ///
  /// Prefers the session-based endpoint: its device key expires and is revoked
  /// when the account password changes. Falls back to the plain API-key form
  /// only when the server does not know that route.
  Future<ApiKeyResult?> _provisionAfterWebLogin(
      PyovmsApiService api, String deviceKeyName) async {
    final fromSession = await api.provisionDeviceTokenFromSession(deviceKeyName);
    if (fromSession.outcome == DeviceTokenOutcome.success) {
      return fromSession.apiKey;
    }
    if (fromSession.outcome != DeviceTokenOutcome.unsupported) {
      // A real refusal (CSRF, step-up, quota): report it rather than silently
      // create a weaker credential.
      return null;
    }
    appLog('Server has no session provisioning endpoint; '
        'falling back to the API key form.');
    return api.createApiKey(deviceKeyName);
  }

  /// Writes the connection identity. `server_type` is written only here, after
  /// a login, so an abandoned form does not flag the install as PyOVMS.
  Future<void> _persist(
    SharedPreferences prefs,
    ApiKeyResult apiKey, {
    String? username,
    AppSettingsProvider? settings,
  }) async {
    if (settings != null) {
      await settings.setMapProviderType(MapProviderType.protomaps);
      await settings.setProtomapsUrl('$baseUrl/maps/world.pmtiles');
    }
    await prefs.setString('mqtt_server', host);
    await prefs.setInt('mqtt_port', port);
    await prefs.setString('mqtt_username', apiKey.prefix);
    await SecureCredentialStore.writeApiKey(apiKey.fullKey);
    if (username != null) {
      await prefs.setString('ovms_username', username);
    } else {
      // Passkey login: the stored name may be another account's. The vehicle
      // list learns the right one from the owner.
      await prefs.remove('ovms_username');
    }
    await prefs.setBool('mqtt_use_tls', useTls);
    await prefs.setBool('mqtt_ignore_ssl_errors', ignoreSslErrors);
    await ServerProfile.write(ServerKind.pyovms, prefs);
  }
}
