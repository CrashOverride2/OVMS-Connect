import 'dart:io' show Platform;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/utils/formatters.dart';
import 'package:ovms_connect/core/services/pyovms_account_setup.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/presentation/screens/getting_started_screen.dart';
import 'package:ovms_connect/presentation/screens/vehicle_management_screen.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/services/predefined_services.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/services/v2/ovms_v2_connection.dart';
import 'package:ovms_connect/presentation/widgets/config_restore_dialogs.dart';
import 'package:ovms_connect/presentation/widgets/account_setup_flow.dart';

/// The protocol picked for a *custom* broker. Form state only: the app is set
/// up against [ServerProfile.kind], which only a completed setup writes.
enum ServerType { mqtt, pyovms, v2 }

class ServerSettingsScreen extends StatefulWidget {
  static const brokerSection = 'broker';
  static const customServerSection = 'custom_server';
  static const portSection = 'port';
  static const usernameSection = 'username';
  static const passwordSection = 'password';
  static const tlsSection = 'tls';
  static const ignoreTlsSection = 'ignore_tls';
  static const actionsSection = 'actions';

  final String? initialSection;

  const ServerSettingsScreen({
    super.key,
    this.initialSection,
  });

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  final _mqttSettingsFormKey = GlobalKey<FormState>();
  final GlobalKey _scrollViewKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    ServerSettingsScreen.brokerSection: GlobalKey(),
    ServerSettingsScreen.customServerSection: GlobalKey(),
    ServerSettingsScreen.portSection: GlobalKey(),
    ServerSettingsScreen.usernameSection: GlobalKey(),
    ServerSettingsScreen.passwordSection: GlobalKey(),
    ServerSettingsScreen.tlsSection: GlobalKey(),
    ServerSettingsScreen.ignoreTlsSection: GlobalKey(),
    ServerSettingsScreen.actionsSection: GlobalKey(),
  };

  final _portController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _customServerController = TextEditingController();

  bool _isLoadingConnection = false;
  String _statusMessage = '';
  bool _obscurePassword = true;
  bool _useTLS = true;
  bool _ignoreSslErrors = false;
  ServerType _customServerType = ServerType.mqtt;
  String? _highlightedSection;
  bool _detailsExpanded = false;
  bool _initialFocusApplied = false;

  String? _selectedServerValue;

  /// The dropdown's value for "another server"; never shown and never a valid
  /// hostname.
  static const String _customServerOptionIdentifier = '__custom__';

  /// The predefined service for the current selection, if any.
  PredefinedService? get _selectedService =>
      predefinedServiceFor(_selectedServerValue);

  /// True for "Other server". Only custom servers show the port, TLS and
  /// certificate controls; predefined ones are fixed to TLS with trusted
  /// certificates on 8883.
  bool get _isCustomServer =>
      _selectedServerValue == _customServerOptionIdentifier;

  /// Whether the selection speaks the PyOVMS protocol (web login + API key):
  /// a predefined PyOVMS service or a custom server tagged as PyOVMS.
  bool get _isPyOVMS =>
      (_isCustomServer && _customServerType == ServerType.pyovms) ||
      _selectedService?.kind == ServerKind.pyovms;

  /// Whether the selection speaks the original V2 TCP protocol; only a custom
  /// server can.
  bool get _isV2 => _isCustomServer && _customServerType == ServerType.v2;

  /// Bare hostname of the current selection.
  String get _resolvedServerAddress => _isCustomServer
      ? _customServerController.text.trim()
      : (_selectedServerValue ?? '');

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _scheduleInitialSectionFocus();
  }

  void _tryFocusInitialSection() {
    final target = widget.initialSection;
    if (_initialFocusApplied || target == null) return;

    final key = _sectionKeys[target];
    final targetContext = key?.currentContext;
    if (targetContext == null) return;

    _focusSection(target);
  }

  Future<void> _focusSection(String sectionId) async {
    final key = _sectionKeys[sectionId];
    final targetContext = key?.currentContext;
    if (targetContext == null) return;

    if (mounted) {
      setState(() => _highlightedSection = sectionId);
    }

    await _scrollToSection(targetContext);
    _initialFocusApplied = true;

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _highlightedSection == sectionId) {
        setState(() => _highlightedSection = null);
      }
    });
  }

  Future<void> _scrollToSection(BuildContext targetContext) async {
    if (!_scrollController.hasClients) return;
    final renderObject = targetContext.findRenderObject();
    if (renderObject == null) return;
    final viewport = RenderAbstractViewport.of(renderObject);

    final targetOffset = viewport.getOffsetToReveal(renderObject, 0.12).offset;
    final clampedOffset = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    await _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _scheduleInitialSectionFocus() {
    for (final delay in const [
      Duration(milliseconds: 0),
      Duration(milliseconds: 120),
      Duration(milliseconds: 320),
      Duration(milliseconds: 650),
      Duration(milliseconds: 1000),
      Duration(milliseconds: 1400),
    ]) {
      Future.delayed(delay, () {
        if (!mounted || _initialFocusApplied) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryFocusInitialSection();
        });
      });
    }
  }

  Widget _wrapSection({
    required String sectionId,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    final highlighted = _highlightedSection == sectionId;
    return AnimatedContainer(
      key: _sectionKeys[sectionId],
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: highlighted
            ? theme.colorScheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: highlighted
            ? Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.45),
                width: 1.3,
              )
            : null,
      ),
      child: child,
    );
  }

  Future<void> _launchUrl(String url) async {
    final Uri uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      appLog('Could not launch $url');
    }
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      final savedServer = prefs.getString('mqtt_server');
      String initialSelectedServer = _customServerOptionIdentifier;
      String initialCustomServerText = '';
      final savedCustomType = prefs.getString(ServerProfile.prefsKey);

      if (savedServer != null && savedServer.isNotEmpty) {
        if (predefinedServiceFor(savedServer) != null) {
          initialSelectedServer = savedServer;
        } else {
          initialSelectedServer = _customServerOptionIdentifier;
          initialCustomServerText = savedServer;
        }
      } else {
        initialSelectedServer = predefinedServices.first.host;
      }

      // Predefined brokers are TLS-only with trusted certificates on 8883, so
      // those values are forced. Only a custom server restores the saved
      // TLS / certificate / port choices (default: plaintext 1883); otherwise
      // the first-launch default would attempt TLS against port 1883.
      final isPredefinedServer =
          initialSelectedServer != _customServerOptionIdentifier;

      final isPyOVMS = savedCustomType == ServerType.pyovms.name ||
          predefinedServiceFor(initialSelectedServer)?.kind ==
              ServerKind.pyovms;

      setState(() {
        _customServerType = switch (savedCustomType) {
          final t when t == ServerType.pyovms.name => ServerType.pyovms,
          final t when t == ServerType.v2.name => ServerType.v2,
          _ => ServerType.mqtt,
        };
        _selectedServerValue = initialSelectedServer;
        _customServerController.text = initialCustomServerText;
        _passwordController.text = '';

        if (isPredefinedServer) {
          _useTLS = true;
          _ignoreSslErrors = false;
          _portController.text = '8883';
        } else {
          _useTLS = prefs.getBool('mqtt_use_tls') ?? false;
          _ignoreSslErrors = prefs.getBool('mqtt_ignore_ssl_errors') ?? false;
          _portController.text =
              (prefs.getInt('mqtt_port') ?? (_useTLS ? 8883 : 1883)).toString();
        }

        if (isPyOVMS) {
          _usernameController.text = prefs.getString('ovms_username') ?? '';
        } else {
          _usernameController.text = prefs.getString('mqtt_username') ?? '';
        }
        _detailsExpanded =
            !isPredefinedServer && _connectionDetailsNeedAttention();
      });

      // No server yet, but possibly vehicles restored from a backup file, which
      // never holds the connection. Prefill what they know, e.g. a V2 server.
      if (savedServer == null || savedServer.isEmpty) {
        final provider = context.read<OvmsDataProvider>();
        await provider.initializationComplete;
        if (!mounted) return;
        _prefillFromRestoredVehicles(announce: false);
      }
    }
  }

  /// Radio selection only, deliberately not persisted: writing `server_type`
  /// here would flag an install as PyOVMS when the user leaves without saving.
  /// Only a completed setup writes it: [_loginAndSetupPyOVMS],
  /// [_loginPasswordlessAndSetupPyOVMS] and [_saveAndConnect].
  void _handleCustomServerTypeChange(ServerType? value) {
    if (value == null) return;
    setState(() {
      _customServerType = value;
      _applyDefaultPort();
    });
  }

  /// Sets the port the selected protocol listens on in the selected TLS mode.
  ///
  /// Replaces only another combination's default, so a port the user typed is
  /// kept. Must be called from both switches (V2: 6867 plain, 6870 TLS).
  void _applyDefaultPort() {
    const knownPorts = {
      '1883',
      '8883',
      '$kV2DefaultPort',
      '$kV2DefaultTlsPort',
    };
    final current = _portController.text.trim();
    if (current.isEmpty || knownPorts.contains(current)) {
      _portController.text = switch (_customServerType) {
        ServerType.v2 =>
          _useTLS ? '$kV2DefaultTlsPort' : '$kV2DefaultPort',
        _ => _useTLS ? '8883' : '1883',
      };
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: AppColors.danger,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  /// A PyOVMS login on the server the form names.
  ///
  /// The login itself is [PyovmsAccountSetup], shared with the welcome flow;
  /// what follows is [continueAfterAccountLogin].
  Future<void> _loginAndSetupPyOVMS() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_mqttSettingsFormKey.currentState!.validate()) {
      _showError(l10n.serverSettings_formError);
      return;
    }
    FocusScope.of(context).unfocus();
    await _runAccountLogin(passkey: false);
  }

  Future<void> _loginPasswordlessAndSetupPyOVMS() async {
    FocusScope.of(context).unfocus();
    await _runAccountLogin(passkey: true);
  }

  Future<void> _runAccountLogin({required bool passkey}) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<OvmsDataProvider>();
    final settings = context.read<AppSettingsProvider>();
    final setup = PyovmsAccountSetup(
      host: _resolvedServerAddress,
      port: int.tryParse(_portController.text.trim()) ?? 8883,
      useTls: _useTLS,
      ignoreSslErrors: _ignoreSslErrors,
    );
    final deviceKeyName =
        '${Platform.isIOS ? "ios" : "android"}-${provider.persistentClientId}';

    setState(() {
      _isLoadingConnection = true;
      _statusMessage = passkey
          ? l10n.serverSettings_passwordlessPrompt
          : l10n.serverSettings_status_loggingIn;
    });
    void onStatus(AccountSetupPhase phase) {
      if (mounted) {
        setState(() => _statusMessage = accountSetupPhaseLabel(l10n, phase));
      }
    }

    try {
      final result = passkey
          ? await setup.loginWithPasskey(
              deviceKeyName: deviceKeyName,
              promptTotp: () => showTotpDialog(context),
              onStatus: onStatus,
              settings: settings,
            )
          : await setup.loginWithPassword(
              username: _usernameController.text.trim(),
              password: _passwordController.text,
              deviceKeyName: deviceKeyName,
              promptTotp: () => showTotpDialog(context),
              onStatus: onStatus,
              settings: settings,
            );
      if (!mounted) return;

      switch (result) {
        case AccountSetupCancelled():
          return;
        case AccountSetupFailed():
          _showError(accountSetupFailureMessage(l10n, result));
          return;
        case AccountSetupSuccess():
          // Credentials verified: commit the autofill context, so the password
          // manager offers to save them.
          if (!passkey) TextInput.finishAutofillContext();
          await continueAfterAccountLogin(
            context,
            result: result,
            connectMqtt: !passkey,
            onStatus: (status) {
              if (mounted) setState(() => _statusMessage = status);
            },
          );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingConnection = false;
          _statusMessage = '';
        });
      }
    }
  }

  /// Completes a V2 setup: stores the connection, the vehicle and its server
  /// password, then opens the TCP link.
  ///
  /// V2 authenticates a *vehicle*, not an account: the username field carries the
  /// vehicle ID, the password field its server password. The password is stored
  /// per vehicle in [SecureCredentialStore], not as the app's API key.
  Future<void> _saveAndConnectV2({
    required String host,
    required String vehicleId,
    required String serverPassword,
    required bool isFirstTimeSetup,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final ovmsProvider = Provider.of<OvmsDataProvider>(context, listen: false);
    final id = vehicleId.trim().toUpperCase();
    final port = int.parse(_portController.text.trim());

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mqtt_server', host);
    await prefs.setInt('mqtt_port', port);
    await prefs.setBool('mqtt_use_tls', _useTLS);
    await prefs.setBool('mqtt_ignore_ssl_errors', _ignoreSslErrors);
    // Only a completed setup writes the profile, see
    // [_handleCustomServerTypeChange]. `_loadSettings` reads `server_type` back
    // as form state.
    await ServerProfile.write(ServerKind.v2, prefs);
    await SecureCredentialStore.writeV2Password(id, serverPassword);

    // Drop the session first: otherwise setActiveVehicle takes its "already
    // active and connected" shortcut below, keeps the old password in use and
    // reports success for an untested one.
    if (ovmsProvider.isV2Mode) {
      await ovmsProvider.exitV2Mode();
    }

    // On V2 the typed ID is the vehicle's, so it becomes a saved vehicle. The
    // artwork is guessed from the ID only for a new one; a vehicle already saved
    // (restored from a backup, say) keeps its model and color.
    final alreadySaved = ovmsProvider.savedVehicles.any((v) => v.id == id);
    final guessedModelKey = alreadySaved ? null : guessModelKeyFromId(id);
    final visuals =
        guessedModelKey == null ? null : availableVehicleVisuals[guessedModelKey];
    await ovmsProvider.addNewVehicleToList(
      id,
      makeActive: true,
      modelKey: guessedModelKey,
      colorKey: (visuals != null && visuals.colors.isNotEmpty)
          ? visuals.colors.first
          : null,
    );
    if (!mounted) return;
    if (ovmsProvider.activeVehicle == null) {
      setState(() => _isLoadingConnection = false);
      _showError(l10n.serverSettings_formError);
      return;
    }

    // setActiveVehicle already connected, with the credentials written above and
    // any per-vehicle server; connecting again would log in twice and bypass
    // that override. It returns before the handshake is done, so wait for it
    // before judging the outcome.
    await _awaitV2Handshake(ovmsProvider);
    if (!mounted) return;
    setState(() => _isLoadingConnection = false);

    final connected =
        ovmsProvider.connectionStatus == OvmsMqttState.connected;
    final errorKind = ovmsProvider.lastConnectionErrorKind;
    final String message;
    final Color color;
    if (connected) {
      message = l10n.serverSettings_connectionSuccess;
      color = AppColors.success;
    } else if (errorKind == null) {
      // Not answered yet; the retry chain is still running. The connection state
      // alone cannot tell, since a refused handshake also sits in
      // `reconnecting` until the attempts run out.
      message = l10n.serverSettings_connectionInProgress;
      color = AppColors.info;
    } else if (errorKind == MqttErrorKind.rejected) {
      // A V2 server closes the socket silently for both a wrong vehicle ID and
      // a wrong password, so the message names both.
      message = l10n.serverSettings_v2ConnectionFailed;
      color = AppColors.danger;
    } else {
      // Only a refusal says anything about the credentials; do not blame the
      // password when the host never answered.
      message = formatConnectionError(l10n, errorKind);
      color = AppColors.danger;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
    // A V2 login is a vehicle, so it leads to the vehicle list, on the first
    // setup and on later ones.
    if (connected) {
      if (isFirstTimeSetup) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (context) => const VehicleManagementScreen()),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
              builder: (context) => const VehicleManagementScreen()),
        );
      }
    }
  }

  /// Waits for a V2 handshake to settle, or for the retry chain to report why it
  /// did not.
  ///
  /// A refusal is silent on this protocol, so only the connection state and the
  /// transport's error kind can be polled. The limit allows for a TCP connect
  /// plus TLS to a slow host; past it the caller reports "still trying".
  Future<void> _awaitV2Handshake(OvmsDataProvider provider) async {
    const step = Duration(milliseconds: 250);
    const limit = Duration(seconds: 15);
    var waited = Duration.zero;
    while (waited < limit) {
      if (!mounted) return;
      if (provider.connectionStatus == OvmsMqttState.connected) return;
      if (provider.lastConnectionErrorKind != null) return;
      await Future.delayed(step);
      waited += step;
    }
  }

  Future<void> _saveAndConnect() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_mqttSettingsFormKey.currentState!.validate()) {
      _showError(l10n.serverSettings_formError);
      return;
    }
    FocusScope.of(context).unfocus();

    if (mounted) setState(() => _isLoadingConnection = true);

    // Commit the autofill context, so the password manager offers to save the
    // credentials.
    TextInput.finishAutofillContext();

    final ovmsProvider = Provider.of<OvmsDataProvider>(context, listen: false);

    String serverToConnect;
    if (_selectedServerValue == _customServerOptionIdentifier) {
      serverToConnect = _customServerController.text.trim();
    } else {
      serverToConnect = _selectedServerValue!;
    }

    final bool isFirstTimeSetup = ovmsProvider.savedVehicles.isEmpty;
    final String topicAndMqttUsername = _usernameController.text.trim();

    if (_isV2) {
      await _saveAndConnectV2(
        host: serverToConnect,
        vehicleId: topicAndMqttUsername,
        serverPassword: _passwordController.text,
        isFirstTimeSetup: isFirstTimeSetup,
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mqtt_server', serverToConnect);
    await prefs.setInt('mqtt_port', int.parse(_portController.text.trim()));
    await prefs.setString('mqtt_username', topicAndMqttUsername);
    await SecureCredentialStore.writeApiKey(_passwordController.text);
    await prefs.setString('ovms_username', topicAndMqttUsername);
    await prefs.setBool('mqtt_use_tls', _useTLS);
    await prefs.setBool('mqtt_ignore_ssl_errors', _ignoreSslErrors);
    await ServerProfile.write(ServerKind.mqtt, prefs);

    final String? vehicleIdForConnection = ovmsProvider.activeVehicle?.id;

    await ovmsProvider.connectToServer(
      server: serverToConnect,
      port: int.parse(_portController.text.trim()),
      username: topicAndMqttUsername,
      password: _passwordController.text,
      ovmsUsername: topicAndMqttUsername,
      ovmsVehicleId: vehicleIdForConnection ?? 'setup',
      useTLS: _useTLS,
      ignoreSslErrors: _ignoreSslErrors,
    );

    if (mounted) {
      setState(() => _isLoadingConnection = false);
      final bool isNowConnected =
          ovmsProvider.connectionStatus == OvmsMqttState.connected;
      final String connError =
          formatConnectionError(l10n, ovmsProvider.lastConnectionErrorKind);

      String snackBarMessage;
      Color snackBarColor;

      if (isNowConnected) {
        snackBarMessage = l10n.serverSettings_connectionSuccess;
        snackBarColor = AppColors.success;
        if (isFirstTimeSetup) {
          Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                  builder: (context) => const VehicleManagementScreen()));
        }
      } else if (ovmsProvider.connectionStatus == OvmsMqttState.connecting) {
        snackBarMessage = l10n.serverSettings_connectionInProgress;
        snackBarColor = AppColors.info;
      } else {
        snackBarMessage = l10n.serverSettings_connectionFailed(connError);
        snackBarColor = AppColors.danger;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(snackBarMessage,
              style: TextStyle(
                  color: snackBarColor == AppColors.danger
                      ? AppColors.textPrimary
                      : AppColors.surfaceBase)),
          backgroundColor: snackBarColor,
        ),
      );
    }
  }

  void _disconnect() {
    final l10n = AppLocalizations.of(context)!;
    if (mounted) setState(() => _isLoadingConnection = true);
    context.read<OvmsDataProvider>().disconnectFromServer();
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() => _isLoadingConnection = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.serverSettings_disconnected),
            backgroundColor: AppColors.warning,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _portController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _customServerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Register and privacy links for the selected service, from the table.
  Widget _buildServerInfoBox(BuildContext context, AppLocalizations l10n) {
    final service = _selectedService;
    if (service == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final linkStyle = TextStyle(
        color: theme.colorScheme.primary, decoration: TextDecoration.underline);

    TextSpan link(String text, String url) => TextSpan(
          text: text,
          style: linkStyle,
          recognizer: TapGestureRecognizer()..onTap = () => _launchUrl(url),
        );

    final registerUrl = service.registerUrl;
    final privacyUrl = service.privacyUrl;
    final spans = <InlineSpan>[
      if (service.isOfficial)
        TextSpan(text: '${l10n.serverSettings_serviceOfficial} '),
      if (registerUrl != null) ...[
        TextSpan(text: '${l10n.serverSettings_serviceNewUser} '),
        link(l10n.serverSettings_serviceRegister, registerUrl),
        const TextSpan(text: '.'),
      ],
      if (privacyUrl != null) ...[
        const TextSpan(text: '\n'),
        link(l10n.serverSettings_servicePrivacy, privacyUrl),
      ],
    ];

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: RichText(
        text: TextSpan(style: theme.textTheme.bodySmall, children: spans),
      ),
    );
  }

  /// Entry to the beginner's guide. Also needed here, because this form is
  /// reached from Settings by users who skipped the welcome screen.
  Widget _buildGettingStartedEntry(
      BuildContext context, AppLocalizations l10n) {
    return _buildEntryLink(
      context,
      icon: Icons.school_outlined,
      label: l10n.gettingStarted_entry,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const GettingStartedScreen()),
      ),
    );
  }

  /// Restore from a backup file, offered only while nothing is set up yet.
  ///
  /// A backup never holds the connection, so the form stays on screen. Like the
  /// setup-time server offer, no reconnect and no navigator reset; the file is
  /// treated as untrusted, because files are shareable.
  Widget _buildRestoreFromFileEntry(
      BuildContext context, AppLocalizations l10n) {
    return _buildEntryLink(
      context,
      icon: Icons.settings_backup_restore_outlined,
      label: l10n.serverSettings_restoreFromFile,
      onTap: _restoreFromFile,
    );
  }

  Future<void> _restoreFromFile() async {
    final payload = await pickBackupFile(context);
    if (payload == null || !mounted) return;
    final report = await runRestoreFlow(
      context,
      payload: payload,
      trusted: false,
      reconnect: false,
      resetNavigator: false,
    );
    if (report == null || !mounted) return;
    _prefillFromRestoredVehicles();
  }

  /// Fills the form from the vehicles a setup-time restore brought back.
  ///
  /// The connection identity is never in a backup. A V2 vehicle carries its own
  /// server (`v2Host`/`v2Port`/`v2UseTls`) and its ID is the form's username, so
  /// only the server password is left to type. For a broker or a PyOVMS account
  /// the server is unknown, and the message says what is still needed.
  ///
  /// [announce] adds the snackbar; the startup path only sets the form.
  void _prefillFromRestoredVehicles({bool announce = true}) {
    final l10n = AppLocalizations.of(context)!;
    final vehicles = context.read<OvmsDataProvider>().savedVehicles;
    Vehicle? v2Vehicle;
    for (final vehicle in vehicles) {
      final host = vehicle.v2Host;
      if (host != null && host.isNotEmpty) {
        v2Vehicle = vehicle;
        break;
      }
    }
    if (!announce && v2Vehicle == null) return;

    final String message;
    if (v2Vehicle != null) {
      final useTls = v2Vehicle.v2UseTls ?? false;
      setState(() {
        _selectedServerValue = _customServerOptionIdentifier;
        _customServerType = ServerType.v2;
        _customServerController.text = v2Vehicle!.v2Host!;
        _useTLS = useTls;
        _ignoreSslErrors = false;
        _portController.text =
            (v2Vehicle.v2Port ?? (useTls ? kV2DefaultTlsPort : kV2DefaultPort))
                .toString();
        _usernameController.text = v2Vehicle.id;
        _passwordController.text = '';
        _detailsExpanded = _connectionDetailsNeedAttention();
      });
      message = l10n.serverSettings_restoredV2NeedsPassword(v2Vehicle.id);
    } else {
      setState(() {});
      message = l10n.serverSettings_restoredNeedsConnection;
    }
    if (!announce) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 6),
      ));
  }

  Widget _buildEntryLink(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.accentPrimary),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.accentPrimary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label, style: theme.textTheme.bodyMedium),
              ),
              Icon(Icons.chevron_right, color: AppColors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }

  /// Whether the port / TLS fold must open: a value that is not the protocol's
  /// default, or a settings-search link into one of its fields.
  bool _connectionDetailsNeedAttention() {
    if (const {
      ServerSettingsScreen.portSection,
      ServerSettingsScreen.tlsSection,
      ServerSettingsScreen.ignoreTlsSection,
    }.contains(widget.initialSection)) {
      return true;
    }
    if (_ignoreSslErrors || _useTLS) return true;
    final defaultPort = switch (_customServerType) {
      ServerType.v2 => '$kV2DefaultPort',
      _ => '1883',
    };
    return _portController.text.trim() != defaultPort;
  }

  Widget _buildInfoRow(ThemeData theme, String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: AppColors.info),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }

  /// The service picker: names, with the hostname small underneath.
  Widget _buildServicePicker(AppLocalizations l10n) {
    return _wrapSection(
      sectionId: ServerSettingsScreen.brokerSection,
      child: DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _selectedServerValue,
        decoration: InputDecoration(labelText: l10n.serverSettings_serviceLabel),
        items: [
          for (final service in predefinedServices)
            DropdownMenuItem<String>(
              value: service.host,
              child: Text('${service.name} (${service.host})', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          DropdownMenuItem<String>(
            value: _customServerOptionIdentifier,
            child: Text(l10n.serverSettings_otherServer, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
        onChanged: (String? newValue) {
          setState(() {
            _selectedServerValue = newValue;
            if (newValue != _customServerOptionIdentifier) {
              _useTLS = true;
              _portController.text = "8883";
              _ignoreSslErrors = false;
            } else {
              _useTLS = false;
              _portController.text = "1883";
              _detailsExpanded = false;
            }
          });
        },
        validator: (value) =>
            value == null ? l10n.serverSettings_serviceValidator : null,
      ),
    );
  }

  /// Address and protocol of a server the table does not know.
  Widget _buildCustomServerFields(
      ThemeData theme, AppLocalizations l10n, bool isV2) {
    return _wrapSection(
      sectionId: ServerSettingsScreen.customServerSection,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            controller: _customServerController,
            decoration: InputDecoration(
              labelText: l10n.serverSettings_customServerLabel,
              hintText: l10n.serverSettings_customServerHint,
            ),
            validator: (value) => (_isCustomServer &&
                    (value == null || value.trim().isEmpty))
                ? l10n.serverSettings_customServerValidator
                : null,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.serverSettings_customServerTypeLabel,
            style: theme.textTheme.titleSmall,
          ),
          RadioGroup<ServerType>(
            groupValue: _customServerType,
            onChanged: _handleCustomServerTypeChange,
            child: Column(
              children: [
                RadioListTile<ServerType>(
                  title: Text(l10n.serverSettings_customServerTypePyovms),
                  subtitle: Text(l10n.serverSettings_customServerTypePyovmsSub),
                  value: ServerType.pyovms,
                ),
                RadioListTile<ServerType>(
                  title: Text(l10n.serverSettings_customServerTypeStandard),
                  subtitle:
                      Text(l10n.serverSettings_customServerTypeStandardSub),
                  value: ServerType.mqtt,
                ),
                RadioListTile<ServerType>(
                  title: Text(l10n.serverSettings_customServerTypeV2),
                  subtitle: Text(l10n.serverSettings_customServerTypeV2Sub),
                  value: ServerType.v2,
                ),
              ],
            ),
          ),
          // State V2's limits where the choice is made; found later, the missing
          // screens look like a defect.
          if (isV2) ...[
            const SizedBox(height: 8),
            _buildInfoRow(theme, l10n.serverSettings_v2Notice),
          ],
        ],
      ),
    );
  }

  /// Port and encryption, folded: defaults for almost everyone.
  Widget _buildConnectionDetails(
      ThemeData theme, AppLocalizations l10n, bool isV2) {
    return ExpansionTile(
      // `initiallyExpanded` is read once; the key re-creates the tile when
      // the load path or a restore opens the fold.
      key: ValueKey('connection-details-$_detailsExpanded'),
      initiallyExpanded: _detailsExpanded,
      onExpansionChanged: (open) => _detailsExpanded = open,
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      leading: const Icon(Icons.tune_outlined),
      title: Text(l10n.serverSettings_connectionDetails),
      subtitle: Text(
        '${l10n.serverSettings_portLabel} ${_portController.text.trim()} · '
        '${_useTLS ? l10n.serverSettings_connectionDetailsTls : l10n.serverSettings_connectionDetailsPlain}',
        style: theme.textTheme.bodySmall,
      ),
      children: [
        _wrapSection(
          sectionId: ServerSettingsScreen.portSection,
          child: TextFormField(
            controller: _portController,
            decoration: InputDecoration(
              labelText: l10n.serverSettings_portLabel,
              hintText: l10n.serverSettings_portHint,
            ),
            keyboardType: TextInputType.number,
            validator: (value) => (value == null || value.trim().isEmpty)
                ? l10n.serverSettings_portValidator
                : (int.tryParse(value.trim()) == null
                    ? l10n.serverSettings_portInvalid
                    : null),
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: 12),
        _wrapSection(
          sectionId: ServerSettingsScreen.tlsSection,
          child: SwitchListTile(
            // The label names the protocol whose port this switch moves (V2: 6867
            // to 6870).
            title: Text(isV2
                ? l10n.serverSettings_useTlsV2
                : l10n.serverSettings_useTls),
            value: _useTLS,
            onChanged: (bool value) => setState(() {
              _useTLS = value;
              _applyDefaultPort();
              if (!_useTLS) {
                _ignoreSslErrors = false;
              }
            }),
            secondary: Icon(
                _useTLS ? Icons.lock_outline : Icons.lock_open_outlined),
            activeThumbColor: AppColors.switchActive,
          ),
        ),
        if (_useTLS)
          _wrapSection(
            sectionId: ServerSettingsScreen.ignoreTlsSection,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  title: Text(l10n.serverSettings_ignoreTlsErrors),
                  subtitle: Text(
                    l10n.serverSettings_ignoreTlsErrorsSub,
                    style: theme.textTheme.labelSmall,
                  ),
                  value: _ignoreSslErrors,
                  onChanged: (bool value) =>
                      setState(() => _ignoreSslErrors = value),
                  secondary: Icon(
                    _ignoreSslErrors
                        ? Icons.gpp_bad_outlined
                        : Icons.shield_outlined,
                    color: _ignoreSslErrors ? AppColors.warning : null,
                  ),
                  activeThumbColor: AppColors.switchActive,
                ),
                // This accepts any certificate: traffic is still encrypted, but nothing
                // proves the peer is the user's server. Say so while it applies.
                if (_ignoreSslErrors)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.warning_amber_rounded,
                            size: 18, color: AppColors.warning),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.serverSettings_ignoreTlsErrorsActiveWarning,
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: AppColors.warning),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildActions(AppLocalizations l10n, bool isPyOVMS, bool isConnected) {
    return Center(
      child: _wrapSection(
        sectionId: ServerSettingsScreen.actionsSection,
        child: Column(
          children: [
            if (isPyOVMS) ...[
              ElevatedButton.icon(
                icon: const Icon(Icons.login_outlined),
                onPressed: _loginAndSetupPyOVMS,
                label: Text(l10n.serverSettings_loginAndSetupButton),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.fingerprint),
                onPressed: _loginPasswordlessAndSetupPyOVMS,
                label: Text(l10n.serverSettings_passwordlessLoginButton),
              ),
            ] else
              ElevatedButton.icon(
                icon: Icon(isConnected
                    ? Icons.cloud_sync_outlined
                    : Icons.cloud_upload_outlined),
                onPressed: _saveAndConnect,
                label: Text(isConnected
                    ? l10n.serverSettings_saveAndReconnectButton
                    : l10n.serverSettings_saveAndConnectButton),
              ),
            if (isConnected) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.cloud_off_outlined),
                onPressed: _disconnect,
                label: Text(l10n.serverSettings_disconnectButton),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: BorderSide(
                    color: AppColors.danger.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialFocusApplied && widget.initialSection != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tryFocusInitialSection();
      });
    }
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isPyOVMS = _isPyOVMS;
    final isV2 = _isV2;
    final isCustomServer = _isCustomServer;
    // The push note recommends turboserv, so it is pointless on turboserv.
    final showPushNote = _selectedService?.host != defaultService.host;

    return Scaffold(
      appBar: AppBar(
          title: Text(l10n.serverSettings_title,
              style: theme.appBarTheme.titleTextStyle)),
      body: SafeArea(
        // Watches the connection state only, not every MQTT message.
        child: Builder(builder: (context) {
          final connectionStatus =
              context.select<OvmsDataProvider, OvmsMqttState>(
                  (p) => p.connectionStatus);
          final isConnected = connectionStatus == OvmsMqttState.connected;
          final isConnecting = connectionStatus == OvmsMqttState.connecting ||
              _isLoadingConnection;

          return SingleChildScrollView(
            key: _scrollViewKey,
            controller: _scrollController,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _mqttSettingsFormKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isV2
                            ? l10n.serverSettings_v2Hint
                            : isPyOVMS
                                ? l10n.serverSettings_turboservLoginHint
                                : l10n.serverSettings_customBrokerHint,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: AppColors.textTertiary),
                      ),
                      const SizedBox(height: 16),
                      // 1. Which service.
                      _buildServicePicker(l10n),
                      _buildServerInfoBox(context, l10n),
                      // 2. Only for another server: where, and what kind.
                      if (isCustomServer) ...[
                        const SizedBox(height: 16),
                        _buildCustomServerFields(theme, l10n, isV2),
                      ],
                      const SizedBox(height: 16),
                      // 3. Who.
                      _wrapSection(
                        sectionId: ServerSettingsScreen.usernameSection,
                        child: TextFormField(
                          controller: _usernameController,
                          autofillHints: const [AutofillHints.username],
                          decoration: InputDecoration(
                            labelText: isV2
                                ? l10n.serverSettings_v2VehicleIdLabel
                                : isPyOVMS
                                    ? l10n.serverSettings_pyovmsUsernameLabel
                                    : l10n.serverSettings_mqttUsernameLabel,
                            helperText: isV2
                                ? l10n.serverSettings_v2VehicleIdHint
                                : null,
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? l10n.serverSettings_usernameValidator
                                  : null,
                          textInputAction: TextInputAction.next,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _wrapSection(
                        sectionId: ServerSettingsScreen.passwordSection,
                        child: TextFormField(
                          controller: _passwordController,
                          autofillHints: const [AutofillHints.password],
                          decoration: InputDecoration(
                            labelText: isV2
                                ? l10n.serverSettings_v2PasswordLabel
                                : isPyOVMS
                                    ? l10n.serverSettings_pyovmsPasswordLabel
                                    : l10n.serverSettings_mqttPasswordLabel,
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? l10n.a11y_showPassword
                                  : l10n.a11y_hidePassword,
                              icon: Icon(_obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                          obscureText: _obscurePassword,
                          validator: (value) => (value == null || value.isEmpty)
                              ? l10n.serverSettings_passwordValidator
                              : null,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: isPyOVMS
                              ? (_) => _loginAndSetupPyOVMS()
                              : (_) => _saveAndConnect(),
                        ),
                      ),
                      // 4. Port and encryption, folded away.
                      if (isCustomServer) ...[
                        const SizedBox(height: 8),
                        _buildConnectionDetails(theme, l10n, isV2),
                      ],
                      const SizedBox(height: 24),
                      // 5. Connect.
                      if (isConnecting)
                        Center(
                          child: Column(
                            children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 12),
                              Text(_statusMessage,
                                  style: theme.textTheme.bodyMedium),
                            ],
                          ),
                        )
                      else
                        _buildActions(l10n, isPyOVMS, isConnected),
                      // 6. Footnotes.
                      if (showPushNote)
                        Container(
                          margin: const EdgeInsets.only(top: 24),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color:
                                AppColors.surfaceElevated.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: AppColors.warning.withValues(alpha: 0.3)),
                          ),
                          child: RichText(
                            text: TextSpan(
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: AppColors.textSecondary),
                              children: [
                                WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Icon(Icons.info_outline,
                                        size: 14, color: AppColors.warning)),
                                TextSpan(
                                    text: " ${l10n.serverSettings_pushNote}"),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      _buildGettingStartedEntry(context, l10n),
                      if (context
                          .read<OvmsDataProvider>()
                          .savedVehicles
                          .isEmpty)
                        _buildRestoreFromFileEntry(context, l10n),
                      const SizedBox(height: 280),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
