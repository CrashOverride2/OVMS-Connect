import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/app_restart.dart';
import 'package:ovms_connect/core/services/ovms_module_service.dart';
import 'package:ovms_connect/core/services/pyovms_api_service.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/wifi_connect_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/display_units.dart';
import 'package:ovms_connect/core/utils/posix_timezone.dart';
import 'package:ovms_connect/presentation/widgets/timezone_picker_sheet.dart';
import 'package:ovms_connect/core/utils/provisioning_credentials.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/core/utils/timezone_regions.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_setting_tables.dart'
    show apnProblem, simPinProblem;
import 'package:ovms_connect/presentation/screens/vehicle_management_screen.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/getting_started_screen.dart';
import 'package:ovms_connect/presentation/widgets/restart_notice.dart';

/// Sets up a factory-fresh OVMS module end to end, without the user handling a
/// credential.
///
/// **A module does not route internet to the phones on its access point**
/// (`installation.rst`), so a phone reaches either the server or the module.
/// Everything that needs the internet therefore happens in [_Step.name], with
/// the credentials kept in memory; only then does the app join the module's
/// wifi. [_reachModule] makes that network usable, and every path out of this
/// screen has to release it again, see [dispose].
///
/// The module ends up as the firmware's own wizard would leave it: an access
/// point named after the vehicle, secured with the module password, which is
/// what [_saveLocalVehicle] relies on. That password is the one credential the
/// user has to keep.
class ModuleSetupWizardScreen extends StatefulWidget {
  const ModuleSetupWizardScreen({super.key, this.restartOnFinish = false});

  /// Set after a setup-time restore: the finished wizard restarts the app, which a
  /// restored configuration needs to be fully in force ([AppRestart]). Replacing
  /// the stack with the home screen would unmount the login screen, whose
  /// continuation then never restarts.
  final bool restartOnFinish;

  @override
  State<ModuleSetupWizardScreen> createState() =>
      _ModuleSetupWizardScreenState();
}

enum _Step {
  /// Naming the car and optionally choosing its credentials. The last step that
  /// needs the internet.
  name,

  /// Joining the module's access point.
  join,

  /// What the module needs to know: its vehicle type and how it gets online.
  configure,

  /// Writing it, one command at a time.
  apply,

  done,
}

class _ModuleSetupWizardScreenState extends State<ModuleSetupWizardScreen> {
  _Step _step = _Step.name;

  /// The PyOVMS account name: the middle segment of every MQTT topic and what the
  /// module must be told. *Not* `mqtt_username`, which is the API key prefix the
  /// app authenticates with.
  String? _accountUsername;
  String? _serverHost;
  String? _apiKey;
  bool _loadingAccount = true;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _vehicleIdController = TextEditingController();
  final TextEditingController _serverPasswordController =
      TextEditingController();

  /// Whether the user edited the vehicle ID. Until then it follows the typed name;
  /// after, it is never overwritten.
  bool _vehicleIdEdited = false;
  bool _showAdvanced = false;

  /// Set once the vehicle exists on the server, so going back and forth cannot
  /// register it twice.
  String? _registeredVehicleId;

  final OvmsModuleService _module = OvmsModuleService();
  String? _apSsid;
  List<ModuleVehicleType> _vehicleTypes = const [];
  List<String> _scannedSsids = const [];
  bool _scanning = false;

  /// Whether this firmware build has a cellular modem; null when the module did
  /// not say, and then cellular is offered with a note. False only on the shell's
  /// own answer, never on a missing reply ([OvmsModuleService.hasModem]).
  bool? _hasModem = false;

  /// Which transports the module is given. Two switches, not an enum, because both
  /// can be on: the module falls back to the modem when wifi is out of range.
  bool _useCellular = false;
  bool _useWifi = true;
  final TextEditingController _apnController = TextEditingController();
  final TextEditingController _apnUserController = TextEditingController();
  final TextEditingController _apnPasswordController = TextEditingController();
  final TextEditingController _simPinController = TextEditingController();

  final TextEditingController _wifiSsidController = TextEditingController();
  final TextEditingController _wifiPasswordController = TextEditingController();
  final TextEditingController _modulePasswordController =
      TextEditingController();

  /// The vehicle PIN, required: a module without `password pin` refuses every
  /// lock, unlock and valet command (`OvmsVehicle::PinCheck`). Not stored in the
  /// app; the PIN prompt asks for it on every such command.
  final TextEditingController _vehiclePinController = TextEditingController();

  /// Used only when the module was configured before and wants its existing
  /// password.
  final TextEditingController _existingPasswordController =
      TextEditingController();
  bool _needsExistingPassword = false;

  /// The access point of a module that was set up before.
  ///
  /// Such a module no longer broadcasts the factory network: its AP is named after
  /// the vehicle ID and secured with the module password. Only the user knows
  /// those; the join then runs as for a factory module.
  final TextEditingController _apSsidController = TextEditingController();
  final TextEditingController _apPasswordController = TextEditingController();

  bool get _hasCustomAp => _apSsidController.text.trim().isNotEmpty;

  String get _joinSsid =>
      _hasCustomAp ? _apSsidController.text.trim() : OvmsModuleService.kFactoryApSsid;

  String get _joinPassword => _hasCustomAp
      ? _apPasswordController.text
      : OvmsModuleService.kFactoryApPassword;

  /// Set once the app has failed to join the module's network by itself. Only then
  /// are the network's name and password shown.
  bool _manualJoinNeeded = false;

  /// Progress text during the join, which takes long enough to look like a hang.
  String? _status;

  /// Ticks the seconds into [_status]: the OS dialog can stand for 45 seconds, and
  /// the module's DHCP is slow too.
  Timer? _statusTimer;

  /// Shows [label], with the elapsed seconds from the second one on.
  void _showStatus(String label) {
    _statusTimer?.cancel();
    final started = DateTime.now();
    setState(() => _status = label);
    _statusTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final seconds = DateTime.now().difference(started).inSeconds;
      if (seconds < 2) return;
      setState(() => _status = '$label ($seconds s)');
    });
  }

  void _stopStatus() {
    _statusTimer?.cancel();
    _statusTimer = null;
  }

  /// Whether the app itself joined the module's access point, and so has to
  /// release the phone's network on leaving.
  bool _joinedAp = false;

  String? _selectedVehicleType;

  /// The phone's clock rule as a POSIX TZ string, in the two forms the module may
  /// want ([_bracketNamesSupported]). The fallback when no entry in
  /// [timeZoneRegions] matches. Derived once, since it scans a year of offsets.
  late final String _phoneTimezonePlain = posixTimeZoneForLocal();
  late final String _phoneTimezoneNative = posixTimeZoneForLocal(null, true);

  String get _phoneTimezone =>
      _bracketNamesSupported ? _phoneTimezoneNative : _phoneTimezonePlain;

  /// The firmware's ESP-IDF major version, null until known.
  ///
  /// Decides how a zone without a letter abbreviation is written: `<+04>-4` is read
  /// by ESP-IDF 5.x, but 3.3 silently misreads it into a clock four hours out.
  /// Unknown means the form both understand.
  int? _moduleIdfMajor;

  bool get _bracketNamesSupported => (_moduleIdfMajor ?? 0) >= 5;

  /// The zone the module will be set to, as an IANA name, or null for the phone's
  /// own rule. Prefilled from the phone; a name, because nobody can check a POSIX
  /// rule.
  String? _timezoneRegion;

  /// What is actually written to `vehicle timezone`.
  String get _timezone =>
      timeZoneRegionNamed(_timezoneRegion ?? '')?.posixFor(_moduleIdfMajor) ??
      _phoneTimezone;

  /// The units configured on the module. Prefilled from the app's own settings and
  /// folded away. MQTT and direct WiFi stay metric whatever is chosen here, see
  /// `display_units.dart`.
  bool _imperialUnits = false;
  bool _fahrenheitUnits = false;

  bool _modulePasswordSaved = false;

  bool _busy = false;
  String? _error;
  final List<ModuleSetupStepResult> _results = [];

  /// The steps [_apply] is working through: the progress bar needs the total, and
  /// the line under it names the step *in flight*, the one after the last result.
  List<ModuleSetupStep> _plannedSteps = const [];

  /// Set while the module is rebooting, after the bar is full.
  bool _rebooting = false;

  /// The settings are all written but the module refused `module reset`.
  bool _rebootFailed = false;

  @override
  void initState() {
    super.initState();
    _loadAccount();
    final settings = context.read<AppSettingsProvider>();
    // Prefilled from the units the user looks at, in either display mechanism;
    // see `display_units.dart`.
    _imperialUnits = showsImperial(settings.unitSystem);
    _fahrenheitUnits = showsFahrenheit(settings.temperatureUnit);
    // Names the phone's rule after a place that keeps it. The country picks among
    // regions with the same rule (Berlin, not Madrid). Matched against the plain
    // form, which the table is keyed on.
    _timezoneRegion = timeZoneRegionForPosix(_phoneTimezonePlain,
            country:
                WidgetsBinding.instance.platformDispatcher.locale.countryCode)
        ?.name;
    _vehicleIdController.text = ProvisioningCredentials.vehicleId();
    _serverPasswordController.text = ProvisioningCredentials.serverPassword();
    // Prefilled because a module without a password answers its web interface,
    // which can unlock the doors, to anyone in radio range.
    _modulePasswordController.text = ProvisioningCredentials.serverPassword();
  }

  @override
  void dispose() {
    // Leaving mid-run must give the phone its network back. On the process-bind
    // fallback the app otherwise stays on an internet-less AP for the rest of the
    // session, and every cloud request fails.
    if (_joinedAp) WifiConnectService.disconnect();
    _stopStatus();
    _module.dispose();
    _nameController.dispose();
    _vehicleIdController.dispose();
    _serverPasswordController.dispose();
    _wifiSsidController.dispose();
    _wifiPasswordController.dispose();
    _modulePasswordController.dispose();
    _existingPasswordController.dispose();
    _apSsidController.dispose();
    _apPasswordController.dispose();
    _apnController.dispose();
    _apnUserController.dispose();
    _apnPasswordController.dispose();
    _simPinController.dispose();
    _vehiclePinController.dispose();
    super.dispose();
  }

  Future<void> _loadAccount() async {
    final prefs = await SharedPreferences.getInstance();
    final apiKey = await SecureCredentialStore.readApiKey();
    if (!mounted) return;
    setState(() {
      _accountUsername = prefs.getString('ovms_username');
      _serverHost = prefs.getString('mqtt_server');
      _apiKey = apiKey;
      _loadingAccount = false;
    });
    // An account that looks logged in but has no API key stops the wizard on its
    // first screen without a visible reason, so log it.
    traceLog(
        'SETUP',
        'wizard opened — server ${_serverHost ?? '<none>'}, '
            'account ${_accountUsername ?? '<none>'}, '
            'api key ${redact(_apiKey)}');
  }

  bool get _isReady =>
      (_accountUsername?.isNotEmpty ?? false) &&
      (_serverHost?.isNotEmpty ?? false) &&
      (_apiKey?.isNotEmpty ?? false);

  void _onNameChanged(String value) {
    if (_vehicleIdEdited) return;
    setState(() => _vehicleIdController.text =
        ProvisioningCredentials.vehicleId(name: value.trim()));
  }

  String? _problemText(AppLocalizations l10n, CredentialProblem? problem) =>
      switch (problem) {
        null => null,
        CredentialProblem.empty => l10n.moduleSetup_errorEmpty,
        CredentialProblem.tooShort => l10n.moduleSetup_errorPasswordTooShort,
        CredentialProblem.tooLong => l10n.moduleSetup_errorTooLong,
        CredentialProblem.charset => l10n.moduleSetup_errorVehicleIdCharset,
        CredentialProblem.quotes => l10n.moduleSetup_errorPasswordQuotes,
        CredentialProblem.tooSimple => l10n.moduleSetup_errorPasswordTooSimple,
      };

  Future<void> _register() async {
    final l10n = AppLocalizations.of(context)!;

    final idProblem =
        ProvisioningCredentials.validateVehicleId(_vehicleIdController.text);
    final passwordProblem = ProvisioningCredentials.validateServerPassword(
        _serverPasswordController.text);
    if (idProblem != null || passwordProblem != null) {
      // The rejected value is in the advanced section; open it, so the user can
      // see the field.
      setState(() {
        _showAdvanced = true;
        _error = _problemText(l10n, idProblem ?? passwordProblem);
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    // Non-null: `_serverHost` was read from it and checked on open.
    final api =
        PyovmsApiService.forStoredServer(await SharedPreferences.getInstance())!;
    try {
      final id = _vehicleIdController.text.trim().toUpperCase();
      final result = await api.createVehicle(
        apiKey: _apiKey!,
        vehicleId: id,
        serverPassword: _serverPasswordController.text,
        vehicleName: _nameController.text.trim(),
      );

      if (!mounted) return;
      if (result.isSuccess) {
        traceLog('SETUP', 'vehicle $id registered on $_serverHost');
        setState(() {
          _registeredVehicleId = id;
          _busy = false;
          _step = _Step.join;
        });
        return;
      }

      traceLog('SETUP', 'registering $id failed: ${result.outcome.name}');
      setState(() {
        _busy = false;
        _showAdvanced = result.outcome == VehicleCreateOutcome.idTaken;
        _error = switch (result.outcome) {
          VehicleCreateOutcome.idTaken => l10n.moduleSetup_errorIdTaken,
          VehicleCreateOutcome.unauthorized =>
            l10n.moduleSetup_errorUnauthorized,
          _ => result.errorMessage ?? l10n.moduleSetup_errorRegister,
        };
      });
    } finally {
      api.dispose();
    }
  }

  /// How many times to try the module's access point before asking the user to join
  /// by hand. The first attempt often loses: the module may still be booting, and
  /// the OS puts its own confirmation dialog in the way.
  static const int _joinAttempts = 3;

  /// Joins the module's network and then talks to it.
  ///
  /// Falls back to instructions only after [_joinAttempts] failures, naming the
  /// likely reason: a module set up before no longer broadcasts `OVMS`.
  Future<void> _connectAndCheck() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });

    // Must come first: from Android 17 on, an ungranted local-network permission
    // looks exactly like an unreachable module, and retrying never fixes it.
    if (!await WifiConnectService.ensureLocalNetworkAccess()) {
      traceLog('SETUP', 'local network permission denied — cannot continue');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = null;
        _error = l10n.directConnection_localNetworkDenied;
      });
      return;
    }
    if (!mounted) return;

    // Named credentials mean "try this network", so the app takes the join back
    // over after a failed run on the factory network.
    if (_hasCustomAp && _manualJoinNeeded) {
      setState(() => _manualJoinNeeded = false);
    }

    // A configured module answers only with its password. Failing that, try the
    // access point's: by the firmware's convention AP passphrase, module password
    // and `apikey` are one secret.
    final existing = _existingPasswordController.text.trim().isNotEmpty
        ? _existingPasswordController.text.trim()
        : (_hasCustomAp ? _apPasswordController.text.trim() : '');
    _module.password = existing.isEmpty ? null : existing;
    traceLog(
        'SETUP',
        'looking for the module on "$_joinSsid" '
            '(${existing.isEmpty ? 'no password given' : 'with the password given'}'
            '${_manualJoinNeeded ? ', joining is the user\'s' : ''})');

    final reachable = await _reachModule(l10n);
    if (!mounted) return;
    setState(() => _status = null);

    if (!reachable) {
      // Release the network before reporting: on the process-bind fallback the
      // app would otherwise stay without internet.
      traceLog('SETUP', 'module not found — handing over to the user');
      await WifiConnectService.disconnect();
      _useEndpoint(OvmsModuleService.kModuleApAddress);
      _joinedAp = false;
      if (!mounted) return;
      setState(() {
        _busy = false;
        // The user takes over, so the credentials are shown from here on.
        _manualJoinNeeded = true;
        _error = l10n.moduleSetup_errorNoModule;
      });
      return;
    }

    await _inspectModule(l10n, existing);
  }

  /// The address [_module] currently talks to: the module's own or, after an
  /// app-scoped join on Android, the loopback relay bound to the AP network. Tells
  /// the fallbacks which of the two is in play.
  String _endpoint = OvmsModuleService.kModuleApAddress;

  void _useEndpoint(String endpoint) {
    if (_endpoint != endpoint) {
      traceLog('SETUP', 'talking to the module via $endpoint');
    }
    _endpoint = endpoint;
    _module.endpoint = endpoint;
  }

  /// Gets the phone onto the module's access point and finds the address that
  /// reaches it; true once the module answers.
  ///
  /// On Android the AP is given to the app alone and is *not* the default route, so
  /// requests to 192.168.4.1 would leave over mobile data and time out. Hence:
  ///
  ///  * after a join, requests go through the loopback relay
  ///    ([WifiConnectService.relayEndpointFor]);
  ///  * reachability is polled over a window, because until the softAP has handed
  ///    out a DHCP lease a connect fails *immediately*;
  ///  * where the relay does not deliver, the whole process is bound to the AP, at
  ///    the cost of the app's internet.
  Future<bool> _reachModule(AppLocalizations l10n,
      {int attempts = _joinAttempts}) async {
    // Stops the ticking status line on every way out.
    try {
      return await _joinAndReach(l10n, attempts: attempts);
    } finally {
      _stopStatus();
    }
  }

  Future<bool> _joinAndReach(AppLocalizations l10n,
      {int attempts = _joinAttempts}) async {
    // The phone may already be on the module's network, joined by hand or by an
    // earlier attempt whose relay is still up.
    if (await _probeModule(const Duration(seconds: 4))) {
      traceLog('SETUP', 'module already reachable on $_endpoint');
      return true;
    }
    if (!mounted) return false;

    if (_manualJoinNeeded || !WifiConnectService.isPlatformSupported) {
      traceLog(
          'SETUP',
          'not joining: '
              '${_manualJoinNeeded ? 'the user is doing it' : 'platform cannot'}');
      return false;
    }

    for (var attempt = 1; attempt <= attempts; attempt++) {
      if (!mounted) return false;
      _showStatus(l10n.moduleSetup_joining(attempt, attempts));
      final outcome = await WifiConnectService.connect(
        ssid: _joinSsid,
        password: _joinPassword,
      );
      if (!mounted) {
        // Left while the join was under way: it arrived after [dispose], which
        // had no network to release.
        if (outcome.isConnected) await _releaseAbandonedJoin();
        return false;
      }
      // Nothing to retry: this device cannot join a network programmatically.
      traceLog(
          'SETUP',
          'join attempt $attempt/$attempts of "$_joinSsid": '
              '${outcome.result.name}'
              '${outcome.detail == null ? '' : ' (${outcome.detail})'}');
      if (outcome.result == WifiConnectResult.unsupported) return false;
      _showStatus(l10n.moduleSetup_joinChecking);

      if (outcome.isConnected) {
        _joinedAp = true;
        _useEndpoint(await WifiConnectService.relayEndpointFor(
            OvmsModuleService.kModuleApAddress));
        if (!mounted) {
          // [dispose] released the network, but the relay may have been started
          // after it.
          await _releaseAbandonedJoin();
          return false;
        }
      }

      // Long after a join, because the module's DHCP is slow; short otherwise,
      // since only a network joined by hand is left.
      if (await _probeModule(outcome.isConnected
          ? const Duration(seconds: 15)
          : const Duration(seconds: 5))) {
        traceLog('SETUP', 'module answered on $_endpoint');
        return true;
      }
      if (!mounted) return false;

      if (_endpoint != OvmsModuleService.kModuleApAddress) {
        final diagnostics = await WifiConnectService.relayDiagnostics();
        if (diagnostics != null) {
          appLog('ModuleSetupWizard: relay gave up — $diagnostics');
        }
        if (!mounted) return false;
        traceLog('SETUP',
            'relay did not deliver — binding the whole process to the AP');
        final bound = await WifiConnectService.bindProcessToModuleNetwork();
        if (!mounted) {
          // Bound after [dispose] released the network, the process would stay on
          // the internet-less AP for the rest of the session.
          if (bound) await _releaseAbandonedJoin();
          return false;
        }
        if (bound) {
          _useEndpoint(OvmsModuleService.kModuleApAddress);
          if (await _probeModule(const Duration(seconds: 10))) {
            traceLog('SETUP', 'module answered on the bound process');
            return true;
          }
          if (!mounted) return false;
        }
      }
    }
    traceLog('SETUP', 'gave up after $attempts join attempts');
    return false;
  }

  /// Releases a join, relay or bind that completed after the screen was left.
  /// [dispose] cannot see a platform call still on its way; without this it would
  /// keep the AP, and on the bind fallback all app traffic, for the session.
  Future<void> _releaseAbandonedJoin() async {
    traceLog('SETUP', 'join completed after the setup was left — releasing');
    _joinedAp = false;
    await WifiConnectService.disconnect();
  }

  /// Asks the module whether it is there, repeatedly, until [window] is spent.
  Future<bool> _probeModule(Duration window) async {
    final deadline = DateTime.now().add(window);
    while (true) {
      if (await _module.isReachable(timeout: const Duration(seconds: 3))) {
        return true;
      }
      if (!mounted || !DateTime.now().isBefore(deadline)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return false;
    }
  }

  /// Reads everything the configure step needs, once the module answers.
  Future<void> _inspectModule(AppLocalizations l10n, String existing) async {
    final outcome = await _module.probe();
    traceLog('SETUP', 'module probe: ${outcome.name}');
    if (!mounted) return;

    if (outcome == ModuleCommandOutcome.authRequired) {
      setState(() {
        _busy = false;
        _needsExistingPassword = true;
        _error = existing.isEmpty
            ? l10n.moduleSetup_errorModuleAuth
            : l10n.moduleSetup_errorModulePasswordWrong;
      });
      return;
    }
    if (outcome != ModuleCommandOutcome.ok) {
      setState(() {
        _busy = false;
        _error = l10n.moduleSetup_errorNoModule;
      });
      return;
    }

    // The vehicle list depends on the components in this firmware build. The AP
    // SSID is the fallback for the boot wifi mode if this run sets none.
    final types = await _module.vehicleTypes();
    final apSsid = await _module.configuredApSsid();
    final hasModem = await _module.hasModem();
    final idfMajor = await _module.idfMajorVersion();
    if (!mounted) return;
    traceLog(
        'SETUP',
        'module inspected — ${types.length} vehicle types, '
            'modem ${hasModem == null ? 'unknown' : hasModem ? 'yes' : 'no'}, '
            'access point ${apSsid ?? '<none>'}, '
            'esp-idf ${idfMajor ?? '<unknown>'}');
    setState(() {
      _busy = false;
      _needsExistingPassword = false;
      _vehicleTypes = types;
      _apSsid = apSsid;
      _hasModem = hasModem;
      _moduleIdfMajor = idfMajor;
      // A module with a modem starts on cellular, every other on wifi. One that
      // did not say keeps the cellular choice open, with a note saying why.
      _useCellular = hasModem == true;
      _useWifi = hasModem != true;
      _step = _Step.configure;
    });
  }

  /// Wipes a previously configured module and starts over from factory state.
  ///
  /// Writing over the top would leave everything the wizard does not touch in
  /// place, possibly including a second server the module still reports to.
  Future<void> _factoryReset() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.moduleSetup_factoryResetTitle),
            content: Text(l10n.moduleSetup_factoryResetWarning),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.common_cancel),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.moduleSetup_factoryResetAction,
                    style: TextStyle(color: AppColors.danger)),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
      _status = l10n.moduleSetup_factoryResetting;
    });

    traceLog('SETUP', 'user chose to wipe the module');
    _module.password = _existingPasswordController.text.trim();
    final sent = await _module.factoryReset();
    if (!mounted) return;
    if (!sent) {
      setState(() {
        _busy = false;
        _status = null;
        _error = l10n.moduleSetup_errorModulePasswordWrong;
      });
      return;
    }

    // The module comes back without a password and broadcasting `OVMS`. The
    // current network goes away with the reboot, so the join starts from scratch,
    // including the relay, whose sockets belong to the old network.
    _module.password = null;
    _existingPasswordController.clear();
    // The module's own access point went with the wipe; a name left here would
    // make every pass below join a network that no longer exists.
    _apSsidController.clear();
    _apPasswordController.clear();
    await WifiConnectService.disconnect();
    _useEndpoint(OvmsModuleService.kModuleApAddress);
    _joinedAp = false;
    if (!mounted) return;
    setState(() {
      _needsExistingPassword = false;
      _manualJoinNeeded = false;
    });

    for (var attempt = 0; attempt < 12; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!mounted) return;
      traceLog(
          'SETUP', 'waiting for the module to come back (${attempt + 1}/12)');
      setState(() => _status = l10n.moduleSetup_factoryResetWaiting);
      // One join attempt per pass: the module needs about twenty seconds to come
      // back up, which the outer loop provides.
      if (await _reachModule(l10n, attempts: 1)) {
        if (!mounted) return;
        setState(() => _status = null);
        await _inspectModule(l10n, '');
        return;
      }
    }

    // As in the ordinary give-up: a pass above may have joined, started the relay
    // or bound the process. Restore the app's internet before the user joins by
    // hand.
    await WifiConnectService.disconnect();
    _useEndpoint(OvmsModuleService.kModuleApAddress);
    _joinedAp = false;
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = null;
      _manualJoinNeeded = true;
      _error = l10n.moduleSetup_errorNoModule;
    });
  }

  /// Opens the vehicle list as a searchable sheet.
  ///
  /// Empty string means "not in the list" (the module is left without a vehicle
  /// type); null means dismissed and changes nothing.
  Future<void> _pickVehicleType() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _VehicleTypePicker(
          types: _vehicleTypes, selected: _selectedVehicleType),
    );
    if (chosen == null || !mounted) return;
    setState(() => _selectedVehicleType = chosen.isEmpty ? null : chosen);
  }

  /// Opens the zone list as a searchable sheet.
  ///
  /// Answers with a region name, the empty string for "whatever this phone is on",
  /// or null when dismissed, which must not change the clock.
  Future<void> _pickTimezone() async {
    final chosen = await showTimeZonePicker(
      context,
      selected: _timezoneRegion,
      phoneTimezone: _phoneTimezone,
      idfMajor: _moduleIdfMajor,
    );
    if (chosen == null || !mounted) return;
    setState(() => _timezoneRegion = chosen.isEmpty ? null : chosen);
  }

  String _selectedVehicleTypeLabel(AppLocalizations l10n) {
    final code = _selectedVehicleType;
    if (code == null) return l10n.moduleSetup_vehicleTypeUnset;
    final match = _vehicleTypes.where((t) => t.code == code);
    return match.isEmpty ? code : '${match.first.name} ($code)';
  }

  Future<void> _scan() async {
    traceLog('SETUP', 'asking the module to scan for wifi networks');
    setState(() => _scanning = true);
    final ssids = await _module.scanWifi();
    if (!mounted) return;
    setState(() {
      _scanning = false;
      _scannedSsids = ssids;
    });
  }

  ModuleSetupPlan get _plan {
    final modulePassword = _modulePasswordController.text.trim();
    return ModuleSetupPlan(
      mqttHost: _serverHost!,
      vehicleId: _registeredVehicleId!,
      serverPassword: _serverPasswordController.text,
      mqttUsername: _accountUsername!,
      vehicleType: _selectedVehicleType,
      timezone: _timezone,
      timezoneRegion: _timezoneRegion,
      units: ModuleUnitPreferences(
          imperial: _imperialUnits, fahrenheit: _fahrenheitUnits),
      wifiSsid: _useWifi ? _wifiSsidController.text.trim() : null,
      wifiPassword: _useWifi ? _wifiPasswordController.text : null,
      apSsid: _apSsid,
      modulePassword: modulePassword.isEmpty ? null : modulePassword,
      vehiclePin: _vehiclePinController.text.trim(),
      useModem: _useCellular,
      modemApn: _useCellular ? _apnController.text.trim() : null,
      modemApnUser: _useCellular ? _apnUserController.text.trim() : null,
      modemApnPassword: _useCellular ? _apnPasswordController.text : null,
      modemPin: _useCellular ? _simPinController.text.trim() : null,
      // GPS lives in the modem. When the module did not say whether it has one,
      // written only if the user chose cellular: without the component the `modem`
      // parameter does not exist, and the write would stop the plan.
      enableGps: _hasModem == true || (_hasModem == null && _useCellular),
    );
  }

  Future<void> _apply() async {
    final l10n = AppLocalizations.of(context)!;
    final plan = _plan;
    // Logs the shape of the plan without its values: transports, identity block
    // and vehicle type explain most modules that never report in.
    traceLog(
        'SETUP',
        'writing plan for ${plan.vehicleId} — server ${plan.mqttHost}, '
            'topic prefix ovms/${plan.mqttUsername}/${plan.vehicleId}/, '
            'vehicle type ${plan.vehicleType ?? '<none>'}, '
            'timezone ${plan.timezoneRegion ?? '<unnamed>'} '
            '(${plan.timezone ?? '<none>'}), '
            'units ${_imperialUnits ? 'imperial' : 'metric'}/'
            '${_fahrenheitUnits ? 'fahrenheit' : 'celsius'}, '
            'wifi ${plan.wifiSsid == null || plan.wifiSsid!.isEmpty ? 'no' : 'yes'}, '
            'modem ${plan.configuresModem ? 'yes (apn ${plan.effectiveApn})' : 'no'}, '
            'gps ${plan.enableGps ? 'yes' : 'no'}, '
            'access point ${plan.configuresAccessPoint ? plan.resultingApSsid : '<untouched>'}');
    // The same list `apply` will walk. Building it can throw on a value the
    // module shell cannot express, which `apply` reports properly; here it only
    // means no total, so the bar runs indeterminate.
    List<ModuleSetupStep> steps;
    try {
      steps = plan.steps;
    } on UnquotableValueException {
      steps = const [];
    }

    setState(() {
      _busy = true;
      _error = null;
      _results.clear();
      _plannedSteps = steps;
      _rebooting = false;
      _rebootFailed = false;
      _step = _Step.apply;
    });

    final results = await _module.apply(
      plan,
      onStep: (result) {
        if (!mounted) return;
        setState(() => _results.add(result));

        // From here on every request, the reboot included, has to carry the new
        // password.
        if (result.ok && result.step.id == ModuleSetupStepId.modulePassword) {
          _module.password = plan.modulePassword;
        }
      },
      // After an unanswered command, re-join before the retry: the AP link is
      // what drops.
      recover: () async {
        if (!mounted) return false;
        setState(() => _status = l10n.moduleSetup_applyReconnecting);
        final back = await _reachModule(l10n, attempts: 1);
        if (!mounted) return false;
        setState(() => _status = null);
        return back;
      },
    );

    final failed = results.where((r) => !r.ok).toList();
    if (!mounted) return;
    if (failed.isNotEmpty) {
      // `steps`, never `plan.steps` again: that getter throws on a value the
      // shell cannot take, and nothing here would catch it.
      traceLog(
          'SETUP',
          'plan stopped at ${failed.first.step.id.name} '
              '(${failed.first.outcome.name}) after ${results.length} of '
              '${steps.isEmpty ? '?' : steps.length} settings');
      setState(() {
        _busy = false;
        _error = switch (failed.first.outcome) {
          ModuleCommandOutcome.unreachable => l10n.moduleSetup_errorLostModule,
          ModuleCommandOutcome.authRequired => l10n.moduleSetup_errorModuleAuth,
          ModuleCommandOutcome.unquotable => l10n.moduleSetup_errorUnquotable,
          _ => l10n.moduleSetup_errorWrite,
        };
      });
      return;
    }

    traceLog('SETUP', 'all settings written, rebooting the module');
    if (!mounted) return;
    setState(() => _rebooting = true);
    _matchAppUnitsToModule();
    await _saveLocalVehicle(plan);

    await _rebootAndFinish(l10n, plan.vehicleId);
  }

  /// Restarts the module and, once it took the command, releases its network and
  /// ends on done.
  ///
  /// A refused restart ends in an error with a retry: the `auto` settings and the
  /// access point only take effect at boot.
  Future<void> _rebootAndFinish(
      AppLocalizations l10n, String vehicleId) async {
    // The `auto` settings and the new access point only take effect at boot;
    // `esp32wifi` does not re-read that configuration while running.
    final restarted = await _module.reboot();
    if (!mounted) return;
    if (!restarted) {
      traceLog('SETUP', 'the module refused the restart');
      setState(() {
        _busy = false;
        _rebooting = false;
        _rebootFailed = true;
        _error = l10n.moduleSetup_errorReboot;
      });
      return;
    }

    // The access point is about to disappear. Releasing it now puts the app back
    // on the internet in time to see the vehicle report in.
    if (_joinedAp) {
      await WifiConnectService.disconnect();
      _joinedAp = false;
    }
    _useEndpoint(OvmsModuleService.kModuleApAddress);
    traceLog('SETUP', 'setup complete for $vehicleId');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _step = _Step.done;
    });
  }

  Future<void> _retryReboot() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
      _rebootFailed = false;
      _rebooting = true;
    });
    await _rebootAndFinish(l10n, _registeredVehicleId!);
  }

  /// Puts the app's unit settings in step with what the module was just told.
  ///
  /// Miles chosen for the module switch the app to miles; metric for the module
  /// leaves an app that shows miles alone. Always uses the converting mode:
  /// this wizard runs against MQTT, which is metric whatever the module is set to
  /// (`display_units.dart`).
  void _matchAppUnitsToModule() {
    final settings = context.read<AppSettingsProvider>();

    final unitSystem = unitSystemFor(
        wantsImperial: _imperialUnits || showsImperial(settings.unitSystem));
    if (settings.unitSystem != unitSystem) settings.setUnitSystem(unitSystem);

    final temperatureUnit = temperatureUnitFor(
        wantsFahrenheit:
            _fahrenheitUnits || showsFahrenheit(settings.temperatureUnit));
    if (settings.temperatureUnit != temperatureUnit) {
      settings.setTemperatureUnit(temperatureUnit);
    }
  }

  /// Adds the vehicle to this app's own list, with its WiFi-direct settings filled
  /// in: the module's access point is named after the vehicle, and the module
  /// password is both the AP password and the `apikey` of its HTTP API.
  Future<void> _saveLocalVehicle(ModuleSetupPlan plan) async {
    final provider = context.read<OvmsDataProvider>();
    final id = plan.vehicleId.toUpperCase();
    // `guessModelKeyFromId` finds an alias anywhere in the ID, so the random
    // suffix does not matter. The name is asked second, for an ID typed by hand or
    // cut short. The vehicle editor can change the result.
    var modelKey = guessModelKeyFromId(id);
    if (modelKey == 'defaults') {
      modelKey = guessModelKeyFromId(_nameController.text.trim());
    }
    await provider.addNewVehicleToList(
      id,
      modelKey: modelKey,
      colorKey: availableVehicleVisuals[modelKey]?.colors.first,
      makeActive: true,
    );

    if (!plan.configuresAccessPoint) return;
    final index = provider.savedVehicles.indexWhere((v) => v.id == id);
    if (index == -1) return;

    traceLog('SETUP',
        'vehicle $id added locally with its direct-connection settings');
    final vehicle = provider.savedVehicles[index];
    vehicle.wifiApSsid = plan.resultingApSsid;
    vehicle.wifiApPassword = plan.modulePassword;
    vehicle.moduleApiKey = plan.modulePassword;
    await provider.saveVehiclesToPrefs();
  }

  /// Settings are being written to the module, or it is being rebooted.
  bool get _writingModule => _busy && _step == _Step.apply;

  bool _askingToLeave = false;

  /// Asks before leaving while the plan is written: that would stop it between two
  /// settings, without the reboot that makes them take effect.
  Future<void> _confirmLeaveWhileWriting() async {
    if (_askingToLeave) return;
    _askingToLeave = true;
    final l10n = AppLocalizations.of(context)!;
    final leave = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.moduleSetup_leaveApplyTitle),
            content: Text(l10n.moduleSetup_leaveApplyBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.moduleSetup_leaveApplyStay),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.danger),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.moduleSetup_leaveApplyLeave),
              ),
            ],
          ),
        ) ??
        false;
    _askingToLeave = false;
    if (!leave || !mounted) return;
    traceLog('SETUP', 'setup left while the module was being written');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopScope(
      canPop: !_writingModule,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeaveWhileWriting();
      },
      child: _scaffold(context, l10n),
    );
  }

  Widget _scaffold(BuildContext context, AppLocalizations l10n) {
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.moduleSetup_title),
        actions: [
          IconButton(
            tooltip: l10n.gettingStarted_title,
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const GettingStartedScreen(
                    initialSection: GettingStartedScreen.setupSection),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: withBottomSystemInset(context, const EdgeInsets.all(16)),
          children: [
            _StepIndicator(step: _step),
            const SizedBox(height: 20),
            if (_loadingAccount)
              const Center(child: CircularProgressIndicator())
            else if (!_isReady)
              _InfoBox(
                icon: Icons.login,
                title: l10n.moduleSetup_needsLoginTitle,
                message: l10n.moduleSetup_needsLoginMessage,
              )
            else
              ..._bodyFor(l10n),
            if (_error != null) ...[
              const SizedBox(height: 16),
              _ErrorBox(message: _error!),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _bodyFor(AppLocalizations l10n) => switch (_step) {
        _Step.name => _nameStep(l10n),
        _Step.join => _joinStep(l10n),
        _Step.configure => _configureStep(l10n),
        _Step.apply => _applyStep(l10n),
        _Step.done => _doneStep(l10n),
      };

  List<Widget> _nameStep(AppLocalizations l10n) => [
        Text(l10n.moduleSetup_nameHeading,
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(l10n.moduleSetup_nameExplanation,
            style: TextStyle(color: AppColors.textTertiary)),
        const SizedBox(height: 16),
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          onChanged: _onNameChanged,
          decoration: InputDecoration(
            labelText: l10n.moduleSetup_nameLabel,
            hintText: l10n.moduleSetup_nameHint,
          ),
        ),
        const SizedBox(height: 8),
        _advancedSection(l10n),
        const SizedBox(height: 8),
        _InfoBox(
          icon: Icons.wifi,
          title: l10n.moduleSetup_stayOnlineTitle,
          message: l10n.moduleSetup_stayOnlineMessage,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _register,
          child: _busy
              ? const _ButtonSpinner()
              : Text(l10n.moduleSetup_registerAction),
        ),
      ];

  /// The credentials, folded away, since each has a working generated value.
  Widget _advancedSection(AppLocalizations l10n) {
    return Theme(
      // No divider lines, which would read as a section break within the form.
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: _showAdvanced,
        key: ValueKey(_showAdvanced),
        tilePadding: EdgeInsets.zero,
        // Top padding, because a floating label is drawn *above* its field's box
        // and would be cut off. Anchored at the top, because the default centres
        // the children, which clips both ends while it animates.
        childrenPadding: const EdgeInsets.only(top: 12, bottom: 8),
        expandedAlignment: Alignment.topLeft,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(l10n.moduleSetup_advancedTitle,
            style: Theme.of(context).textTheme.bodyMedium),
        subtitle: Text(l10n.moduleSetup_advancedSubtitle,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.textTertiary)),
        onExpansionChanged: (expanded) => _showAdvanced = expanded,
        children: [
          TextField(
            controller: _vehicleIdController,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => _vehicleIdEdited = true,
            decoration: InputDecoration(
              labelText: l10n.moduleSetup_vehicleIdLabel,
              helperText: l10n.moduleSetup_vehicleIdHelp,
              // Clipped at three lines in this narrower column.
              helperMaxLines: 4,
              suffixIcon: IconButton(
                tooltip: l10n.moduleSetup_regenerateTooltip,
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() {
                  _vehicleIdEdited = false;
                  _vehicleIdController.text = ProvisioningCredentials.vehicleId(
                      name: _nameController.text.trim());
                }),
              ),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _serverPasswordController,
            decoration: InputDecoration(
              labelText: l10n.moduleSetup_serverPasswordLabel,
              helperText: l10n.moduleSetup_serverPasswordHelp,
              helperMaxLines: 4,
              suffixIcon: IconButton(
                tooltip: l10n.moduleSetup_regenerateTooltip,
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() => _serverPasswordController.text =
                    ProvisioningCredentials.serverPassword()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _joinStep(AppLocalizations l10n) => [
        _SuccessBox(message: l10n.moduleSetup_registered),
        const SizedBox(height: 16),
        Text(l10n.moduleSetup_joinHeading,
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
            _manualJoinNeeded
                ? l10n.moduleSetup_joinManualExplanation
                : l10n.moduleSetup_joinExplanation,
            style: TextStyle(color: AppColors.textTertiary)),

        // Shown only once the app has failed to join by itself, and not when the user
        // named the module's own network, since this is the factory pair.
        if (_manualJoinNeeded && !_hasCustomAp) ...[
          const SizedBox(height: 16),
          _CredentialRow(
            label: l10n.moduleSetup_joinNetworkLabel,
            value: OvmsModuleService.kFactoryApSsid,
          ),
          _CredentialRow(
            label: l10n.moduleSetup_joinPasswordLabel,
            value: OvmsModuleService.kFactoryApPassword,
          ),
          const SizedBox(height: 8),
          _InfoBox(
            icon: Icons.help_outline,
            title: l10n.moduleSetup_joinFailedTitle,
            message: l10n.moduleSetup_joinFailedMessage,
          ),
        ],

        if (_needsExistingPassword) ...[
          const SizedBox(height: 16),
          _InfoBox(
            icon: Icons.lock_outline,
            title: l10n.moduleSetup_existingModuleTitle,
            message: l10n.moduleSetup_existingModuleMessage,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _existingPasswordController,
            obscureText: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: l10n.moduleSetup_existingPasswordLabel,
            ),
          ),
          const SizedBox(height: 12),
          // The user's choice: a configured module carries settings this wizard
          // cannot see (another server on V2, saved networks, scripts). Writing over
          // the top leaves them in place; wiping loses them.
          Text(l10n.moduleSetup_configuredChoiceHeading,
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.restart_alt),
            label: Text(l10n.moduleSetup_factoryResetAction),
            onPressed: _busy || _existingPasswordController.text.trim().isEmpty
                ? null
                : _factoryReset,
          ),
          const SizedBox(height: 4),
          Text(l10n.moduleSetup_factoryResetHint,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.textTertiary)),
        ],

        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _connectAndCheck,
          child: _busy
              ? const _ButtonSpinner()
              : Text(_needsExistingPassword
                  ? l10n.moduleSetup_continueOverwriteAction
                  : _manualJoinNeeded
                      ? l10n.moduleSetup_joinAction
                      : l10n.moduleSetup_connectAction),
        ),

        // Folded, because a new module needs none of this. Opens once the join has
        // failed: a module that no longer broadcasts `OVMS` is the most likely
        // reason.
        _FoldedSettings(
          // ExpansionTile reads `initiallyExpanded` only on its first build; the key
          // makes the fold open at the moment the join fails.
          key: ValueKey(_manualJoinNeeded),
          title: l10n.moduleSetup_joinCustomApTitle,
          initiallyExpanded: _manualJoinNeeded,
          children: [
            Text(
              l10n.moduleSetup_joinCustomApExplanation,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.textTertiary),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _apSsidController,
              autocorrect: false,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.moduleSetup_joinNetworkLabel,
                hintText: OvmsModuleService.kFactoryApSsid,
                prefixIcon: const Icon(Icons.wifi, size: 18),
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _apPasswordController,
              obscureText: true,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: l10n.moduleSetup_joinPasswordLabel,
                prefixIcon: const Icon(Icons.lock_outline, size: 18),
              ),
            ),
          ],
        ),
        if (_status != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const _ButtonSpinner(),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(_status!,
                      style: Theme.of(context).textTheme.bodySmall)),
            ],
          ),
        ],
      ];

  /// Four cards: which car, how it gets online, the module password and the
  /// vehicle PIN.
  /// The transport is a choice first and its fields second; what only some SIMs
  /// need is folded away.
  List<Widget> _configureStep(AppLocalizations l10n) => [
        _SuccessBox(message: l10n.moduleSetup_moduleFound),
        const SizedBox(height: 16),
        Text(l10n.moduleSetup_configureHeading,
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(l10n.moduleSetup_configureExplanation,
            style: TextStyle(color: AppColors.textTertiary)),
        const SizedBox(height: 16),
        _SetupCard(
          icon: Icons.directions_car,
          title: l10n.moduleSetup_sectionVehicleTitle,
          subtitle: l10n.moduleSetup_sectionVehicleSubtitle,
          children: [
            // Absent on a firmware build without vehicle components, which is a real
            // Lilygo configuration.
            if (_vehicleTypes.isNotEmpty) ...[
              // Opens a searchable picker; a dropdown with fifty entries can only be
              // scrolled.
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: _pickVehicleType,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.moduleSetup_vehicleTypeLabel,
                    suffixIcon: const Icon(Icons.search),
                  ),
                  child: Text(
                    _selectedVehicleTypeLabel(l10n),
                    style: _selectedVehicleType == null
                        ? TextStyle(color: AppColors.textTertiary)
                        : null,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
            // Folded, because the prefilled answers are usually right; offered,
            // because a wrong one is hard to notice.
            _FoldedSettings(
              title: l10n.moduleSetup_unitsTitle,
              children: [
                Text(
                  l10n.moduleSetup_unitsExplanation,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.textTertiary),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<bool>(
                  isExpanded: true,
                  initialValue: _imperialUnits,
                  decoration: InputDecoration(
                    labelText: l10n.moduleSetup_unitsDistanceLabel,
                  ),
                  items: [
                    DropdownMenuItem(
                        value: false,
                        child: Text(l10n.moduleSetup_unitsDistanceMetric, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(
                        value: true,
                        child: Text(l10n.moduleSetup_unitsDistanceImperial, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (value) =>
                      setState(() => _imperialUnits = value ?? false),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<bool>(
                  isExpanded: true,
                  initialValue: _fahrenheitUnits,
                  decoration: InputDecoration(
                    labelText: l10n.moduleSetup_unitsTemperatureLabel,
                  ),
                  items: [
                    DropdownMenuItem(
                        value: false,
                        child: Text(l10n.moduleSetup_unitsTemperatureCelsius, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(
                        value: true,
                        child:
                            Text(l10n.moduleSetup_unitsTemperatureFahrenheit, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (value) =>
                      setState(() => _fahrenheitUnits = value ?? false),
                ),
                const SizedBox(height: 20),
                // Used for the module's logs and notifications; the firmware default
                // is UTC. The rule underneath is what is written, the name what is
                // chosen.
                InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: _pickTimezone,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l10n.moduleSetup_timezoneLabel,
                      helperText: l10n.moduleSetup_timezoneHelp,
                      helperMaxLines: 5,
                      prefixIcon: const Icon(Icons.schedule, size: 18),
                      suffixIcon: const Icon(Icons.search),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _timezoneRegion ?? l10n.moduleSetup_timezoneFromPhone,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _timezone,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                  color: AppColors.textTertiary,
                                  fontFamily: 'RobotoMono'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SetupCard(
          icon: Icons.cloud_outlined,
          title: l10n.moduleSetup_sectionConnectionTitle,
          subtitle: _hasModem != false
              ? l10n.moduleSetup_sectionConnectionSubtitle
              : l10n.moduleSetup_sectionConnectionSubtitleWifiOnly,
          children: [
            // Only asked on a board that has both. A module that did not say gets
            // the choice, and the reason.
            if (_hasModem == null) ...[
              Text(l10n.moduleSetup_modemUnknown,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.warning)),
              const SizedBox(height: 12),
            ],
            if (_hasModem != false) ...[
              SegmentedButton<bool>(
                multiSelectionEnabled: true,
                emptySelectionAllowed: true,
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.sim_card_outlined, size: 18),
                    label: Text(l10n.moduleSetup_transportCellular),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.wifi, size: 18),
                    label: Text(l10n.moduleSetup_transportWifi),
                  ),
                ],
                selected: {
                  if (_useCellular) true,
                  if (_useWifi) false,
                },
                onSelectionChanged: (selection) => setState(() {
                  _useCellular = selection.contains(true);
                  _useWifi = selection.contains(false);
                }),
              ),
              const SizedBox(height: 16),
            ],
            if (_useCellular) ...[
              TextField(
                controller: _apnController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: l10n.moduleSetup_apnLabelOptional,
                  helperText: l10n.moduleSetup_apnHelp,
                  helperMaxLines: 4,
                  errorText: _apnError(l10n),
                  errorMaxLines: 3,
                ),
              ),
              // Most consumer SIMs need neither a PIN nor APN credentials, so they
              // are folded.
              _FoldedSettings(
                title: l10n.moduleSetup_simAdvancedTitle,
                children: [
                  TextField(
                    controller: _simPinController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: l10n.moduleSetup_simPinLabel,
                      helperText: l10n.moduleSetup_simPinHelp,
                      helperMaxLines: 3,
                      errorText: _simPinError(l10n),
                      errorMaxLines: 3,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _apnUserController,
                    decoration: InputDecoration(
                        labelText: l10n.moduleSetup_apnUserLabel),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _apnPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: l10n.moduleSetup_apnPasswordLabel),
                  ),
                ],
              ),
              if (_useWifi) const SizedBox(height: 20),
            ],
            if (_useWifi) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _wifiSsidController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l10n.moduleSetup_wifiSsidLabel,
                        helperText: l10n.moduleSetup_wifiSsidHelp,
                        helperMaxLines: 3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: l10n.moduleSetup_wifiScanTooltip,
                    onPressed: _scanning ? null : _scan,
                    icon: _scanning
                        ? const _ButtonSpinner()
                        : const Icon(Icons.wifi_find),
                  ),
                ],
              ),
              if (_scannedSsids.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final ssid in _scannedSsids)
                      ActionChip(
                        label: Text(ssid),
                        onPressed: () =>
                            setState(() => _wifiSsidController.text = ssid),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              TextField(
                controller: _wifiPasswordController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.moduleSetup_wifiPasswordLabel,
                ),
              ),
            ],
            if (!_plan.configuresTransport) ...[
              const SizedBox(height: 16),
              _InfoBox(
                icon: Icons.cloud_off,
                title: l10n.moduleSetup_noTransportTitle,
                message: l10n.moduleSetup_noTransportMessage,
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _SetupCard(
          icon: Icons.lock_outline,
          title: l10n.moduleSetup_modulePasswordHeading,
          subtitle: l10n.moduleSetup_modulePasswordExplanation,
          children: [
            TextField(
              controller: _modulePasswordController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.moduleSetup_modulePasswordLabel,
                suffixIcon: IconButton(
                  tooltip: l10n.moduleSetup_copyTooltip,
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(
                        ClipboardData(text: _modulePasswordController.text));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.moduleSetup_copied)),
                    );
                  },
                ),
              ),
            ),
            CheckboxListTile(
              value: _modulePasswordSaved,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (value) =>
                  setState(() => _modulePasswordSaved = value ?? false),
              title: Text(l10n.moduleSetup_modulePasswordSaved),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SetupCard(
          icon: Icons.pin_outlined,
          title: l10n.moduleSetup_vehiclePinHeading,
          subtitle: l10n.moduleSetup_vehiclePinExplanation,
          children: [
            TextField(
              controller: _vehiclePinController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.moduleSetup_vehiclePinLabel,
                helperText: l10n.moduleSetup_vehiclePinHelp,
                helperMaxLines: 3,
                errorText: _vehiclePinError(l10n),
                errorMaxLines: 3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _canApply ? _apply : null,
          child: Text(l10n.moduleSetup_applyAction),
        ),
      ];

  /// What must hold before the plan is written:
  ///
  ///  * a transport (wifi or a cellular APN), or the module could never reach the
  ///    server;
  ///  * the module password acknowledged, because losing it means a factory reset;
  ///  * a vehicle PIN, because without `password pin` the firmware's `PinCheck`
  ///    fails every PIN;
  ///  * a valid APN and SIM PIN, because the firmware builds AT commands from them
  ///    unchecked: a `"` in the APN ends its string early, and a PIN that is not
  ///    4–8 digits is rejected, which sets the lock-out flag.
  bool get _canApply {
    final l10n = AppLocalizations.of(context)!;
    return !_busy &&
        _plan.configuresTransport &&
        _apnError(l10n) == null &&
        _simPinError(l10n) == null &&
        ModuleSetupPlan.vehiclePinPattern
            .hasMatch(_vehiclePinController.text.trim()) &&
        (_modulePasswordController.text.trim().isEmpty || _modulePasswordSaved);
  }

  /// Null while the field is empty: that is the gate's business, not an error.
  String? _vehiclePinError(AppLocalizations l10n) {
    final pin = _vehiclePinController.text.trim();
    return pin.isEmpty || ModuleSetupPlan.vehiclePinPattern.hasMatch(pin)
        ? null
        : l10n.moduleSetup_vehiclePinInvalid;
  }

  String? _apnError(AppLocalizations l10n) =>
      _useCellular ? apnProblem(l10n, _apnController.text.trim()) : null;

  /// An empty PIN is valid: most SIMs have none.
  String? _simPinError(AppLocalizations l10n) {
    final pin = _simPinController.text.trim();
    return _useCellular && pin.isNotEmpty ? simPinProblem(l10n, pin) : null;
  }

  /// One bar and one line saying what is happening. Not a list of commands: seven
  /// of them belong to the server connection alone and would read as repeats.
  List<Widget> _applyStep(AppLocalizations l10n) {
    final total = _plannedSteps.length;
    final done = _results.length;
    return [
      Text(l10n.moduleSetup_applyHeading,
          style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 20),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          minHeight: 8,
          // Indeterminate before the first result, and on a plan that could not
          // be built.
          value: (total == 0 || (_busy && done == 0 && !_rebooting))
              ? null
              : (_rebooting ? 1.0 : done / total),
          backgroundColor: AppColors.surfaceElevated,
        ),
      ),
      const SizedBox(height: 14),
      Text(_applyStatusLine(l10n),
          style: Theme.of(context).textTheme.bodyMedium),
      if (total > 0 && !_rebooting) ...[
        const SizedBox(height: 4),
        Text(l10n.moduleSetup_applyProgress(done.clamp(0, total), total),
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.textTertiary)),
      ],
      if (!_busy && _rebootFailed) ...[
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _retryReboot,
          child: Text(l10n.moduleSetup_rebootRetry),
        ),
      ],
      if (!_busy && _error != null) ...[
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => setState(() => _step = _Step.configure),
          child: Text(l10n.moduleSetup_backToConfigure),
        ),
      ],
    ];
  }

  /// What is being written, in the user's terms. A reconnect takes precedence: it
  /// is the one long pause, during which the bar stops.
  String _applyStatusLine(AppLocalizations l10n) {
    if (_status != null) return _status!;
    if (_rebooting) return l10n.moduleSetup_applyRebooting;
    if (_rebootFailed) return l10n.moduleSetup_applyRebootFailed;
    if (!_busy && _error != null) {
      final failed = _results.isEmpty ? null : _results.last;
      return failed == null
          ? l10n.moduleSetup_applyStopped
          : l10n.moduleSetup_applyStoppedAt(_stepLabel(l10n, failed.step.id));
    }
    if (_results.length < _plannedSteps.length) {
      return l10n.moduleSetup_applyWriting(
          _stepLabel(l10n, _plannedSteps[_results.length].id));
    }
    return l10n.moduleSetup_applyHeading;
  }

  List<Widget> _doneStep(AppLocalizations l10n) => [
        _SuccessBox(message: l10n.moduleSetup_doneHeading),
        const SizedBox(height: 16),
        Text(l10n.moduleSetup_doneExplanation),
        const SizedBox(height: 16),
        _InfoBox(
          icon: Icons.wifi,
          title: l10n.moduleSetup_doneReturnTitle,
          message: l10n.moduleSetup_doneReturnMessage,
        ),
        if (_plan.configuresAccessPoint) ...[
          const SizedBox(height: 12),
          _InfoBox(
            icon: Icons.settings_input_antenna,
            title: l10n.moduleSetup_doneDirectTitle,
            message: l10n.moduleSetup_doneDirectMessage,
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _finish,
          child: Text(widget.restartOnFinish
              ? (AppRestart.supportsRelaunch
                  ? l10n.restart_action
                  : l10n.restart_actionIos)
              : context.read<OvmsDataProvider>().savedVehicles.length > 1
                  ? l10n.moduleSetup_doneToVehicles
                  : l10n.moduleSetup_doneAction),
        ),
      ];

  /// Leaves the finished wizard. Replaces the stack, because the screens behind it
  /// (server vehicle list, getting-started guide) are out of date.
  ///
  /// A first car leads to the dashboard; with several, the vehicle list opens on
  /// top.
  void _finish() {
    if (widget.restartOnFinish) {
      traceLog('SETUP',
          'finished — restarting the app for the restored configuration');
      restartAppWithNotice(context);
      return;
    }
    final several = context.read<OvmsDataProvider>().savedVehicles.length > 1;
    traceLog('SETUP',
        'finished — going to ${several ? 'the vehicle list' : 'the dashboard'}');
    final navigator = Navigator.of(context);
    navigator.pushNamedAndRemoveUntil('/home', (route) => false);
    if (several) {
      navigator.push(
          MaterialPageRoute(builder: (_) => const VehicleManagementScreen()));
    }
  }

  String _stepLabel(AppLocalizations l10n, ModuleSetupStepId id) =>
      switch (id) {
        ModuleSetupStepId.serverHost ||
        ModuleSetupStepId.serverPort ||
        ModuleSetupStepId.serverTls ||
        ModuleSetupStepId.serverUser ||
        ModuleSetupStepId.serverTopicPrefix ||
        ModuleSetupStepId.serverPassword ||
        ModuleSetupStepId.serverAutostart =>
          l10n.moduleSetup_stepServer,
        ModuleSetupStepId.autoInit => l10n.moduleSetup_stepAutostart,
        ModuleSetupStepId.vehicleType => l10n.moduleSetup_stepVehicleType,
        ModuleSetupStepId.timezone => l10n.moduleSetup_stepTimezone,
        ModuleSetupStepId.units => l10n.moduleSetup_stepUnits,
        ModuleSetupStepId.modemPin ||
        ModuleSetupStepId.modemApn ||
        ModuleSetupStepId.modemCredentials ||
        ModuleSetupStepId.modemAutostart ||
        ModuleSetupStepId.modemGps =>
          l10n.moduleSetup_stepModem,
        ModuleSetupStepId.vehiclePin => l10n.moduleSetup_stepVehiclePin,
        ModuleSetupStepId.vehicleIdentity ||
        ModuleSetupStepId.accessPoint ||
        ModuleSetupStepId.accessPointBoot =>
          l10n.moduleSetup_stepIdentity,
        ModuleSetupStepId.wifiCredentials ||
        ModuleSetupStepId.wifiClient ||
        ModuleSetupStepId.wifiMode =>
          l10n.moduleSetup_stepWifi,
        ModuleSetupStepId.modulePassword => l10n.moduleSetup_stepPassword,
      };
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.step});
  final _Step step;

  @override
  Widget build(BuildContext context) {
    final index = _Step.values.indexOf(step);
    final count = _Step.values.length;
    return Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i <= index
                    ? AppColors.accentPrimary
                    : AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (i < count - 1) const SizedBox(width: 4),
        ],
      ],
    );
  }
}

/// The module's vehicle list (fifty-odd types) with a search box that matches
/// the name and the type code (`RZ2`, `NL`, `TS`).
///
/// Returns the chosen code, the empty string for "not in the list", or null when
/// dismissed, which must not clear the setting.
class _VehicleTypePicker extends StatefulWidget {
  const _VehicleTypePicker({required this.types, required this.selected});

  final List<ModuleVehicleType> types;
  final String? selected;

  @override
  State<_VehicleTypePicker> createState() => _VehicleTypePickerState();
}

class _VehicleTypePickerState extends State<_VehicleTypePicker> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<ModuleVehicleType> get _matches {
    final needle = _query.text.trim().toLowerCase();
    if (needle.isEmpty) return widget.types;
    return [
      for (final type in widget.types)
        if (type.name.toLowerCase().contains(needle) ||
            type.code.toLowerCase().contains(needle))
          type,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final matches = _matches;
    return Padding(
      // As tall as the content allows, and above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _query,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.moduleSetup_vehicleTypeSearch,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(_query.clear),
                      ),
              ),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              // The list, the "not in the list" row and, when nothing matched, the
              // explanation. That row is on top and unfiltered: it is the answer when
              // the search comes back empty.
              itemCount: matches.length + (matches.isEmpty ? 2 : 1),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return ListTile(
                    leading: Icon(Icons.block,
                        color: AppColors.textTertiary, size: 20),
                    title: Text(l10n.moduleSetup_vehicleTypeNone),
                    trailing: widget.selected == null
                        ? Icon(Icons.check, color: AppColors.accentPrimary)
                        : null,
                    onTap: () => Navigator.of(context).pop(''),
                  );
                }
                if (matches.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    child: Text(l10n.moduleSetup_vehicleTypeNoMatch,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppColors.textTertiary)),
                  );
                }
                final type = matches[index - 1];
                final chosen = type.code == widget.selected;
                return ListTile(
                  title: Text(type.name),
                  subtitle: Text(type.code,
                      style: const TextStyle(fontFamily: 'RobotoMono')),
                  trailing: chosen
                      ? Icon(Icons.check, color: AppColors.accentPrimary)
                      : null,
                  onTap: () => Navigator.of(context).pop(type.code),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// One question of the configure step, with the reason it is asked.
class _SetupCard extends StatelessWidget {
  const _SetupCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.accentPrimary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(subtitle,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.textTertiary)),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    );
  }
}

/// Settings that only some setups need, behind one line.
///
/// Alignment and padding are not the defaults: `ExpansionTile` centres its
/// children while animating, which would clip the first field's floating label.
class _FoldedSettings extends StatelessWidget {
  const _FoldedSettings({
    super.key,
    required this.title,
    required this.children,
    this.initiallyExpanded = false,
  });

  final String title;
  final List<Widget> children;

  /// Open from the start, for a fold that is the answer to what just failed.
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 12, bottom: 4),
        expandedAlignment: Alignment.topLeft,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(title, style: Theme.of(context).textTheme.bodyMedium),
        children: children,
      ),
    );
  }
}

class _CredentialRow extends StatelessWidget {
  const _CredentialRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
              child:
                  Text(label, style: TextStyle(color: AppColors.textTertiary))),
          SelectableText(value,
              style: const TextStyle(
                  fontFamily: 'RobotoMono', fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox(
      {required this.icon, required this.title, required this.message});
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.info),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(message, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SuccessBox extends StatelessWidget {
  const _SuccessBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.check_circle, color: AppColors.success, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(message)),
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: AppColors.danger, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
}
