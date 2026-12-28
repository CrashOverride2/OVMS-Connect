import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/config_backup_api_service.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/app_restart.dart';
import 'package:ovms_connect/core/services/pyovms_account_setup.dart';
import 'package:ovms_connect/core/services/pyovms_api_service.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/server_vehicles_screen.dart';
import 'package:ovms_connect/presentation/widgets/config_restore_dialogs.dart';
import 'package:ovms_connect/presentation/widgets/restart_notice.dart';
import 'package:ovms_connect/presentation/widgets/restore_offer_sheet.dart';

/// UI half of a PyOVMS login, shared by the welcome flow and the server form:
/// second-factor dialog, wording of [PyovmsAccountSetup]'s phases and
/// failures, and the steps after the account is set up.

/// Asks for a one-time code. Null when dismissed.
Future<String?> showTotpDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final controller = TextEditingController();
  try {
    return await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: Text(l10n.serverSettings_totpDialogTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.serverSettings_totpDialogMessage),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                autofillHints: const [AutofillHints.oneTimeCode],
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration:
                    InputDecoration(labelText: l10n.serverSettings_totpCodeLabel),
                onSubmitted: (_) =>
                    Navigator.of(context).pop(controller.text.trim()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(l10n.serverSettings_cancel),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(controller.text.trim()),
              child: Text(l10n.serverSettings_submit),
            ),
          ],
        );
      },
    );
  } finally {
    // Delayed: the field is still attached while the route animates out.
    Future.delayed(const Duration(seconds: 1), controller.dispose);
  }
}

String accountSetupPhaseLabel(AppLocalizations l10n, AccountSetupPhase phase) {
  return switch (phase) {
    AccountSetupPhase.loggingIn => l10n.serverSettings_status_loggingIn,
    AccountSetupPhase.twoFactor => l10n.serverSettings_totpDialogTitle,
    AccountSetupPhase.securityKey => l10n.serverSettings_webauthnPrompt,
    AccountSetupPhase.creatingApiKey => l10n.serverSettings_status_creatingApiKey,
  };
}

String accountSetupFailureMessage(
    AppLocalizations l10n, AccountSetupFailed failure) {
  final kind = failure.failure;
  if (kind != null) return loginFailureMessage(l10n, kind);
  // The server's own text: untranslated, but more specific.
  final own = failure.message;
  if (own != null && own.isNotEmpty) return own;
  return switch (failure.reason) {
    AccountSetupFailure.loginFailed => l10n.serverSettings_loginFailed,
    AccountSetupFailure.apiKeyError => l10n.serverSettings_apiKeyError,
    AccountSetupFailure.error => l10n.serverSettings_connectionError,
  };
}

/// The localized wording for a [LoginFailureKind].
String loginFailureMessage(AppLocalizations l10n, LoginFailureKind kind) {
  return switch (kind) {
    LoginFailureKind.network => l10n.loginError_network,
    LoginFailureKind.unexpectedResponse => l10n.loginError_unexpectedResponse,
    LoginFailureKind.invalidCredentials => l10n.loginError_invalidCredentials,
    LoginFailureKind.totpRequired => l10n.loginError_totpRequired,
    LoginFailureKind.totpInvalid => l10n.loginError_totpInvalid,
    LoginFailureKind.sessionExpired => l10n.loginError_sessionExpired,
    LoginFailureKind.rateLimited => l10n.loginError_rateLimited,
    LoginFailureKind.passkeyStartFailed => l10n.loginError_passkeyStartFailed,
    LoginFailureKind.noPasskeyRegistered => l10n.loginError_noPasskeyRegistered,
    LoginFailureKind.noPasskeyOnDevice => l10n.loginError_noPasskeyOnDevice,
    LoginFailureKind.passkeyCancelled => l10n.loginError_passkeyCancelled,
    LoginFailureKind.passkeyFailed => l10n.loginError_passkeyFailed,
    LoginFailureKind.passkeyNotSecondFactor =>
      l10n.loginError_passkeyNotSecondFactor,
    LoginFailureKind.passkeyExpired => l10n.loginError_passkeyExpired,
  };
}

/// Offers the account's stored configurations before the vehicle list; true
/// when one was applied. Needs the server address and API key already stored.
///
/// A 404 (older server) skips silently; a backup from a newer app is not
/// offered. Restores without reconnect or navigator reset, because the caller
/// ends by restarting the app (`restartAfter`).
Future<bool> maybeOfferServerRestore(
  BuildContext context, {
  void Function(String status)? onStatus,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final api = ConfigBackupApiService(timeout: const Duration(seconds: 10));
  try {
    final result = await api.list();
    final restorable = result.items.where((b) => b.restorable).toList();
    if (!result.enabled || restorable.isEmpty || !context.mounted) return false;

    final chosen = await showRestoreOfferSheet(context, backups: restorable);
    if (chosen == null || !context.mounted) return false;

    onStatus?.call(l10n.backup_restoring);
    final payload = await api.fetch(chosen.id);
    if (!context.mounted) return false;
    final report = await runRestoreFlow(
      context,
      payload: payload,
      trusted: true,
      reconnect: false,
      resetNavigator: false,
      restartAfter: true,
    );
    return report != null;
  } on OvmsApiException catch (e) {
    appLog('Restore offer skipped: $e');
  } catch (e) {
    appLog('Restore offer failed: $e');
  } finally {
    api.dispose();
  }
  return false;
}

/// What follows a successful login, on every path: restore offer, MQTT
/// session, then [ServerVehiclesScreen] (fed by the server's API, since
/// discovery only sees vehicles that are online). The offer comes first so
/// the list only shows vehicles the backup did not bring.
///
/// Vehicles added: go to the home screen. Nothing added: return to the caller.
/// The module wizard, if it ran, has already replaced the stack.
///
/// After a restore the app restarts instead (see [AppRestart]): at once when
/// the server has no further vehicles, otherwise from the list, which is also
/// shown when that check fails because it has the retry.
///
/// [connectMqtt] is false for a passkey login: the account name behind the
/// topic prefix is unknown until the list reads it from a vehicle's owner.
Future<void> continueAfterAccountLogin(
  BuildContext context, {
  required AccountSetupSuccess result,
  bool connectMqtt = true,
  void Function(String status)? onStatus,
}) async {
  final provider = context.read<OvmsDataProvider>();
  final l10n = AppLocalizations.of(context)!;
  // Read before a restore adds vehicles: backing out of the list is then a
  // finished setup, not an abandoned one.
  final wasUnconfigured = provider.savedVehicles.isEmpty;

  final restored = await maybeOfferServerRestore(context, onStatus: onStatus);
  if (!context.mounted) return;

  final username = result.username;
  // Not for a passkey login (only the list learns the account name, without
  // which there is no topic prefix) nor for a backup without vehicles.
  if (restored && username != null && provider.savedVehicles.isNotEmpty) {
    onStatus?.call(l10n.serverSettings_status_discovering);
    final nothingToAdd = await serverAddsNoVehicle(provider);
    if (!context.mounted) return;
    if (nothingToAdd) {
      onStatus?.call(l10n.restart_restarting);
      await restartAppWithNotice(context);
      return;
    }
  }

  if (connectMqtt && username != null) {
    onStatus?.call(l10n.serverSettings_status_connectingMqtt);
    await provider.connectToServer(
          server: result.host,
          port: result.port,
          username: result.apiKey.prefix,
          password: result.apiKey.fullKey,
          ovmsUsername: username,
          ovmsVehicleId: 'discovery',
          useTLS: result.useTls,
          ignoreSslErrors: result.ignoreSslErrors,
        );
    if (!context.mounted) return;
  }

  onStatus?.call('');
  final added = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
        builder: (_) => ServerVehiclesScreen(restartOnFinish: restored)),
  );
  if (!context.mounted) return;
  if (restored) {
    // Reached by the back gesture; the list's own buttons restart themselves.
    onStatus?.call(l10n.restart_restarting);
    await restartAppWithNotice(context);
    return;
  }
  if (added == true ||
      (wasUnconfigured && provider.savedVehicles.isNotEmpty)) {
    Navigator.of(context).pushNamedAndRemoveUntil('/home', (_) => false);
  }
}

/// Whether every vehicle the server lists is already in the app; also true
/// for an account with none. False when the list could not be fetched, so the
/// caller shows the screen with the retry. Asks the server just stored by the
/// login, with its certificate exemption.
Future<bool> serverAddsNoVehicle(
  OvmsDataProvider provider, {
  @visibleForTesting PyovmsApiService? api,
}) async {
  final apiKey = await SecureCredentialStore.readApiKey();
  if (apiKey == null || apiKey.isEmpty) return false;
  api ??=
      PyovmsApiService.forStoredServer(await SharedPreferences.getInstance());
  if (api == null) return false;
  try {
    final vehicles = await api.listVehicles(apiKey);
    if (vehicles == null) return false;
    final known = provider.savedVehicles.map((v) => v.id).toSet();
    return vehicles.every((v) => known.contains(v.vehicleId));
  } finally {
    api.dispose();
  }
}
