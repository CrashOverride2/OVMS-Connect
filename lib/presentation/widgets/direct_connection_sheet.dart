import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/direct_connection_service.dart';
import 'package:ovms_connect/core/services/mqtt_logger.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/services/wifi_connect_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// Connects directly to the module over WiFi. [settings] opens the full editor
/// (SSID, passwords, hosts); without it this is the compact quick connect.
Future<void> showDirectConnectionSheet(BuildContext context, Vehicle vehicle,
    {bool settings = false}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => DirectConnectionSheet(vehicle: vehicle, showSettings: settings),
  );
}

class DirectConnectionSheet extends StatefulWidget {
  final Vehicle vehicle;
  final bool showSettings;

  const DirectConnectionSheet(
      {super.key, required this.vehicle, this.showSettings = false});

  @override
  State<DirectConnectionSheet> createState() => _DirectConnectionSheetState();
}

class _DirectConnectionSheetState extends State<DirectConnectionSheet> {
  bool _busy = false;
  String? _statusText;
  String? _errorText;
  bool _apActivationSent = false;
  bool _obscureWifiPassword = true;
  bool _obscureApiKey = true;

  /// Ticks the seconds into [_statusText]. The join and the probe can each take
  /// tens of seconds; without a moving line users assume a hang and retry,
  /// which makes it worse.
  Timer? _elapsedTimer;

  /// Endpoint the successful probe used, passed to enterDirectMode so the
  /// websocket takes the same path (home network host or Android relay).
  String? _chosenHost;

  late final TextEditingController _ssidController;
  late final TextEditingController _wifiPasswordController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _hostController;
  late final TextEditingController _homeHostController;
  late final OvmsDataProvider _provider;

  String get _ssid => widget.showSettings
      ? (_ssidController.text.trim().isNotEmpty
          ? _ssidController.text.trim()
          : widget.vehicle.id)
      : (widget.vehicle.wifiApSsid ?? widget.vehicle.id);

  @override
  void initState() {
    super.initState();
    _provider = context.read<OvmsDataProvider>();
    final v = widget.vehicle;
    _ssidController = TextEditingController(text: v.wifiApSsid ?? v.id);
    _wifiPasswordController =
        TextEditingController(text: v.wifiApPassword ?? '');
    _apiKeyController = TextEditingController(text: v.moduleApiKey ?? '');
    _hostController = TextEditingController(text: v.directHost ?? '');
    _homeHostController = TextEditingController(text: v.homeNetworkHost ?? '');
  }

  @override
  void dispose() {
    // The settings variant persists edits even when the sheet is just closed.
    if (widget.showSettings) {
      _saveSettingsToVehicle();
    }
    // Closed without direct mode active: release the app-scoped WiFi network
    // and its relay.
    if (!_provider.isDirectMode) {
      WifiConnectService.disconnect();
    }
    _elapsedTimer?.cancel();
    _ssidController.dispose();
    _wifiPasswordController.dispose();
    _apiKeyController.dispose();
    _hostController.dispose();
    _homeHostController.dispose();
    super.dispose();
  }

  /// Shows [label], with elapsed seconds from the second one on. Every long
  /// wait in [_connectFlow] goes through this.
  void _showProgress(String label) {
    _elapsedTimer?.cancel();
    final started = DateTime.now();
    setState(() => _statusText = label);
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final seconds = DateTime.now().difference(started).inSeconds;
      if (seconds < 2) return;
      setState(() => _statusText = '$label ($seconds s)');
    });
  }

  void _stopProgress() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }

  /// Persists all direct-connection settings from the sheet onto the vehicle.
  Future<void> _saveSettingsToVehicle() async {
    final v = widget.vehicle;
    String? valueOf(TextEditingController c) =>
        c.text.trim().isNotEmpty ? c.text.trim() : null;

    final newSsid = valueOf(_ssidController);
    final newWifiPassword = _wifiPasswordController.text.isNotEmpty
        ? _wifiPasswordController.text
        : null;
    final newApiKey = valueOf(_apiKeyController);
    final newHost = valueOf(_hostController);
    final newHomeHost = valueOf(_homeHostController);

    if (v.wifiApSsid != newSsid ||
        v.wifiApPassword != newWifiPassword ||
        v.moduleApiKey != newApiKey ||
        v.directHost != newHost ||
        v.homeNetworkHost != newHomeHost) {
      v.wifiApSsid = newSsid;
      v.wifiApPassword = newWifiPassword;
      v.moduleApiKey = newApiKey;
      v.directHost = newHost;
      v.homeNetworkHost = newHomeHost;
      await _provider.saveVehiclesToPrefs();
    }
  }

  Future<void> _connectFlow() async {
    final l10n = AppLocalizations.of(context)!;
    final vehicle = widget.vehicle;
    setState(() {
      _busy = true;
      _errorText = null;
      _statusText = null;
      _chosenHost = null;
    });
    if (widget.showSettings) {
      await _saveSettingsToVehicle();
      if (!mounted) return;
    }

    // First, because every path below talks to a local address: on Android 17
    // a missing local-network permission looks like an unreachable module.
    if (!await WifiConnectService.ensureLocalNetworkAccess()) {
      if (!mounted) return;
      _stopProgress();
      setState(() {
        _busy = false;
        _statusText = null;
        _errorText = l10n.directConnection_localNetworkDenied;
      });
      return;
    }
    if (!mounted) return;

    // Mode 1: module in the same (home) WiFi, reached over the phone's current
    // network without an AP join.
    final homeHost = vehicle.homeNetworkHost?.trim() ?? '';
    if (homeHost.isNotEmpty) {
      _showProgress(l10n.directConnection_tryingHomeNetwork(homeHost));
      final homeResult = await DirectConnectionService.probeModule(homeHost);
      if (!mounted) return;
      if (homeResult.reachable) {
        _chosenHost = homeHost;
        await _handleProbeResult(homeResult);
        return;
      }
    }

    // Mode 2: module WiFi AP. Joined programmatically when credentials exist;
    // the user may also already be on it.
    final wifiPassword = vehicle.wifiApPassword ?? '';
    bool joined = false;
    if (_ssid.isNotEmpty && wifiPassword.isNotEmpty) {
      _showProgress(l10n.directConnection_autoJoining(_ssid));
      final joinOutcome =
          await WifiConnectService.connect(ssid: _ssid, password: wifiPassword);
      if (!mounted) return;
      joined = joinOutcome.isConnected;
      _stopProgress();
      if (joinOutcome.result == WifiConnectResult.unsupported) {
        setState(() => _statusText = l10n.directConnection_autoJoinUnsupported);
      } else if (joinOutcome.result == WifiConnectResult.failed) {
        // Keep going: the phone may already be on the AP manually.
        final detail = joinOutcome.detail;
        setState(() => _statusText = detail == null
            ? l10n.directConnection_autoJoinFailed
            : '${l10n.directConnection_autoJoinFailed}\n($detail)');
      }
    }

    // With an app-scoped AP network the module is only reachable through the
    // network-bound relay; the app's default route stays LTE/5G.
    var apEndpoint = vehicle.effectiveDirectHost;
    if (joined) {
      apEndpoint = await WifiConnectService.relayEndpointFor(apEndpoint);
      if (!mounted) return;
    }

    _showProgress(l10n.directConnection_probing);
    var result = await _probeUntilReachable(
      apEndpoint,
      // After the join the module's softAP still has to hand out a DHCP lease,
      // and until then a connect fails immediately instead of timing out. Too
      // short a window falls into the process-bind fallback, which is sticky
      // and costs the app its internet.
      window: joined ? const Duration(seconds: 15) : const Duration(seconds: 5),
    );
    if (!mounted) return;

    // The relay fails on some devices although the AP is up: bind the whole
    // process to the AP network and probe the module directly.
    if (!result.reachable && apEndpoint != vehicle.effectiveDirectHost) {
      final diagnostics = await WifiConnectService.relayDiagnostics();
      if (!mounted) return;
      if (diagnostics != null) {
        OvmsMqttLogger.log('DIRECT: relay gave up — $diagnostics');
      }
      final bound = await WifiConnectService.bindProcessToModuleNetwork();
      if (!mounted) return;
      if (bound) {
        apEndpoint = vehicle.effectiveDirectHost;
        result = await _probeUntilReachable(
          apEndpoint,
          window: const Duration(seconds: 10),
        );
        if (!mounted) return;
      }
    }

    _stopProgress();
    if (!result.reachable) {
      // Release the network before reporting the failure: the process may be
      // bound to the internet-less AP, where every cloud request and the MQTT
      // link would fail.
      await WifiConnectService.disconnect();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusText = null;
        _errorText = result.error == null
            ? l10n.directConnection_probeFailed
            : '${l10n.directConnection_probeFailed}\n(${result.error})';
      });
      return;
    }

    _chosenHost = apEndpoint;
    await _handleProbeResult(result);
  }

  /// Probes [endpoint] until it answers or [window] has elapsed. Every failed
  /// attempt goes into the MQTT log, the only trace of why.
  Future<DirectModuleProbeResult> _probeUntilReachable(
    String endpoint, {
    required Duration window,
  }) async {
    final deadline = DateTime.now().add(window);
    var attempt = 0;
    while (true) {
      attempt++;
      final result = await DirectConnectionService.probeModule(
        endpoint,
        timeout: const Duration(seconds: 3),
      );
      if (result.reachable) {
        OvmsMqttLogger.log(
            'DIRECT: module answered at $endpoint after $attempt attempt(s)');
        return result;
      }
      OvmsMqttLogger.log(
          'DIRECT: probe $endpoint #$attempt failed: ${result.error}');
      if (!mounted || !DateTime.now().isBefore(deadline)) return result;
      await Future.delayed(const Duration(milliseconds: 800));
      if (!mounted) return result;
    }
  }

  Future<void> _handleProbeResult(DirectModuleProbeResult result) async {
    _stopProgress();
    final l10n = AppLocalizations.of(context)!;

    if (result.moduleId != null &&
        result.moduleId!.trim() != widget.vehicle.id.trim()) {
      setState(() {
        _busy = false;
        _statusText = null;
      });
      await _showMismatchDialog(result.moduleId!.trim());
      return;
    }

    if (result.moduleId == null) {
      // Reachable, but very old firmware without data-moduleid.
      setState(() {
        _busy = false;
        _statusText = null;
      });
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.directConnection_mismatchTitle),
          content: Text(l10n.directConnection_identityUnknown),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.serverSettings_cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.directConnection_connectAnyway),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    await _enterDirectMode(widget.vehicle);
  }

  Future<void> _showMismatchDialog(String foundId) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<OvmsDataProvider>();
    Vehicle? matchingVehicle;
    for (final v in provider.savedVehicles) {
      if (v.id == foundId) {
        matchingVehicle = v;
        break;
      }
    }

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.directConnection_mismatchTitle),
        content: Text(
            l10n.directConnection_mismatchBody(foundId, widget.vehicle.id)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: Text(l10n.serverSettings_cancel),
          ),
          if (matchingVehicle != null)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('switch'),
              child: Text(l10n.directConnection_switchToVehicle(foundId)),
            ),
          TextButton(
            style:
                TextButton.styleFrom(foregroundColor: AppColors.warning),
            onPressed: () => Navigator.of(ctx).pop('anyway'),
            child: Text(l10n.directConnection_connectAnyway),
          ),
        ],
      ),
    );
    if (!mounted) return;

    if (action == 'anyway') {
      await _enterDirectMode(widget.vehicle);
    } else if (action == 'switch' && matchingVehicle != null) {
      await _enterDirectMode(matchingVehicle);
    }
  }

  Future<void> _enterDirectMode(Vehicle vehicle) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<OvmsDataProvider>();
    setState(() {
      _busy = true;
      _errorText = null;
      _statusText = l10n.widget_connection_connecting;
    });

    final ok =
        await provider.enterDirectMode(vehicle, hostOverride: _chosenHost);
    if (!mounted) {
      // Swiped away while connecting: the cloud link was given up for this
      // attempt and must come back, unless a newer attempt has taken over.
      if (!ok &&
          provider.activeVehicle?.id == vehicle.id &&
          provider.connectionStatus == OvmsMqttState.reconnecting) {
        await provider.exitDirectMode(reconnectCloud: true);
      }
      return;
    }

    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(l10n.directConnection_connected(vehicle.displayName)),
        backgroundColor: AppColors.success,
      ));
    } else {
      // Initial websocket connect failed: fall back to the cloud transport.
      await provider.exitDirectMode(reconnectCloud: true);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusText = null;
        _errorText = l10n.directConnection_probeFailed;
      });
    }
  }

  Future<void> _activateApRemotely() async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<OvmsDataProvider>();
    setState(() {
      _apActivationSent = true;
      _errorText = null;
    });
    if (widget.showSettings) {
      await _saveSettingsToVehicle();
      if (!mounted) return;
    }
    // Re-enables the AP from the module's stored auto config; its ap2client
    // timeout turns it off again. A timeout is not an error here: the response
    // can get lost when the module reconfigures its own WiFi.
    await provider.sendCommand('wifi mode apclient');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(l10n.directConnection_activateApSent(_ssid)),
      backgroundColor: AppColors.info,
    ));
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    String? helper,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 2,
        suffixIcon: IconButton(
          tooltip: obscure
              ? AppLocalizations.of(context)!.a11y_showPassword
              : AppLocalizations.of(context)!.a11y_hidePassword,
          icon: Icon(obscure
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined),
          onPressed: onToggle,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final vehicle = widget.vehicle;
    final hasConfig = vehicle.hasDirectConnectionConfig;
    final homeHost = vehicle.homeNetworkHost?.trim() ?? '';
    // Remote AP activation goes over the active vehicle's cloud link, so it is
    // offered only for that vehicle while the link is up.
    final canActivateApRemotely = !_busy &&
        !_provider.isDirectMode &&
        _provider.activeVehicle?.id == vehicle.id &&
        _provider.connectionStatus == OvmsMqttState.connected;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: 20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.wifi, color: AppColors.accentPrimary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${l10n.directConnection_title} — ${vehicle.displayName}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              if (widget.showSettings) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _ssidController,
                  decoration: InputDecoration(
                    labelText: l10n.vehicleManagement_wifiApSsid,
                    hintText: vehicle.id,
                  ),
                ),
                const SizedBox(height: 10),
                _passwordField(
                  controller: _wifiPasswordController,
                  label: l10n.vehicleManagement_wifiApPassword,
                  helper: l10n.directConnection_wifiPasswordHelper,
                  obscure: _obscureWifiPassword,
                  onToggle: () => setState(
                      () => _obscureWifiPassword = !_obscureWifiPassword),
                ),
                const SizedBox(height: 10),
                _passwordField(
                  controller: _apiKeyController,
                  label: l10n.vehicleManagement_moduleApiKey,
                  helper: l10n.directConnection_apiKeyHelper,
                  obscure: _obscureApiKey,
                  onToggle: () =>
                      setState(() => _obscureApiKey = !_obscureApiKey),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _hostController,
                  decoration: InputDecoration(
                    labelText: l10n.vehicleManagement_directHost,
                    hintText: l10n.vehicleManagement_directHostHint,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _homeHostController,
                  decoration: InputDecoration(
                    labelText: l10n.vehicleManagement_homeNetworkHost,
                    hintText: l10n.vehicleManagement_homeNetworkHostHint,
                    helperText: l10n.vehicleManagement_homeNetworkHostHelper,
                    helperMaxLines: 3,
                  ),
                ),
              ] else ...[
                const SizedBox(height: 10),
                if (!hasConfig)
                  Text(l10n.directConnection_noConfigHint,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.warning))
                else
                  Text(
                    homeHost.isNotEmpty
                        ? '${l10n.directConnection_targetSummary(_ssid)} · $homeHost'
                        : l10n.directConnection_targetSummary(_ssid),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.textTertiary),
                  ),
              ],
              if (_statusText != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child:
                          Text(_statusText!, style: theme.textTheme.bodySmall),
                    ),
                  ],
                ),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Text(_errorText!,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.danger)),
                const SizedBox(height: 4),
                Text(l10n.directConnection_guidance(_ssid),
                    style: theme.textTheme.bodySmall),
              ],
              const SizedBox(height: 16),
              // Hidden while directly connected: the phone is already on that
              // hotspot, and the cloud link the request needs is down.
              if (!_provider.isDirectMode &&
                  (widget.showSettings || hasConfig)) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.wifi_tethering_outlined, size: 18),
                    label: Text(
                      _apActivationSent
                          ? l10n.directConnection_activateApSent(_ssid)
                          : l10n.directConnection_activateApButton,
                      textAlign: TextAlign.center,
                    ),
                    onPressed: (_apActivationSent || !canActivateApRemotely)
                        ? null
                        : _activateApRemotely,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi, size: 18),
                  label: Text(_busy
                      ? l10n.directConnection_probing
                      : l10n.directConnection_connectButton),
                  onPressed: (_busy || (!widget.showSettings && !hasConfig))
                      ? null
                      : _connectFlow,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
