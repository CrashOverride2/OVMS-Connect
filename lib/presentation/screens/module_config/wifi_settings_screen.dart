import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/models/module_setting.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/services/wifi_module_status.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_setting_tables.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:ovms_connect/presentation/widgets/module_settings_form.dart';

/// The module's wifi: its live mode, the networks it knows, and how it comes up
/// at boot.
///
/// - Now: `wifi status` and `wifi mode …`. On the direct connection the phone is
///   on the module's access point, so a switch can cut the link; the screen
///   warns first.
/// - Known networks: `wifi.ssid` (client) and `wifi.ap` are protected, so
///   `config list` prints names only. Adding an existing name again changes its
///   password.
/// - At boot: `auto wifi.mode` and its two SSIDs. An unknown SSID inhibits that
///   mode at the next start (`esp32wifi::AutoInit`), so removing a network named
///   there is refused.
class WifiSettingsScreen extends StatefulWidget {
  const WifiSettingsScreen({super.key, @visibleForTesting this.shell});

  final ModuleShell? shell;

  @override
  State<WifiSettingsScreen> createState() => _WifiSettingsScreenState();
}

String _sectionBoot(AppLocalizations l) => l.moduleWifi_sectionBoot;
String _sectionBootIntro(AppLocalizations l) => l.moduleWifi_sectionBootIntro;
String _sectionAdvanced(AppLocalizations l) => l.moduleWifi_sectionAdvanced;
String _sqGood(AppLocalizations l) => l.moduleWifi_sqGood;
String _sqGoodHelp(AppLocalizations l) => l.moduleWifi_sqGoodHelp;
String _sqBad(AppLocalizations l) => l.moduleWifi_sqBad;
String _sqBadHelp(AppLocalizations l) => l.moduleWifi_sqBadHelp;
String _badReconnect(AppLocalizations l) => l.moduleWifi_badReconnect;
String _badReconnectHelp(AppLocalizations l) => l.moduleWifi_badReconnectHelp;
String _rebootNoIp(AppLocalizations l) => l.moduleWifi_rebootNoIp;
String _rebootNoIpHelp(AppLocalizations l) => l.moduleWifi_rebootNoIpHelp;
String _ap2client(AppLocalizations l) => l.moduleWifi_ap2client;
String _ap2clientHelp(AppLocalizations l) => l.moduleWifi_ap2clientHelp;
String _ap2clientTimeout(AppLocalizations l) => l.moduleWifi_ap2clientTimeout;
String _ap2clientNotify(AppLocalizations l) => l.moduleWifi_ap2clientNotify;

/// Client-side thresholds and the AP+client timeout, from `web_cfg_wifi.cpp`.
const List<ModuleSetting> _advancedSettings = [
  ModuleSetting(
    param: 'network',
    key: 'wifi.sq.good',
    kind: ModuleSettingKind.decimal,
    title: _sqGood,
    help: _sqGoodHelp,
    defaultValue: '-87',
    min: -128,
    max: 0,
    unit: 'dBm',
  ),
  ModuleSetting(
    param: 'network',
    key: 'wifi.sq.bad',
    kind: ModuleSettingKind.decimal,
    title: _sqBad,
    help: _sqBadHelp,
    defaultValue: '-89',
    min: -128,
    max: 0,
    unit: 'dBm',
  ),
  ModuleSetting(
    param: 'network',
    key: 'wifi.bad.reconnect',
    kind: ModuleSettingKind.toggle,
    title: _badReconnect,
    help: _badReconnectHelp,
    defaultValue: moduleNo,
  ),
  ModuleSetting(
    param: 'network',
    key: 'reboot.no.ip',
    kind: ModuleSettingKind.toggle,
    title: _rebootNoIp,
    help: _rebootNoIpHelp,
    defaultValue: moduleNo,
  ),
  ModuleSetting(
    param: 'network',
    key: 'wifi.ap2client.enable',
    kind: ModuleSettingKind.toggle,
    title: _ap2client,
    help: _ap2clientHelp,
    defaultValue: moduleNo,
  ),
  ModuleSetting(
    param: 'network',
    key: 'wifi.ap2client.timeout',
    kind: ModuleSettingKind.integer,
    title: _ap2clientTimeout,
    defaultValue: '30',
    min: 1,
    max: 120,
    unit: 'min',
  ),
  ModuleSetting(
    param: 'network',
    key: 'wifi.ap2client.notify',
    kind: ModuleSettingKind.toggle,
    title: _ap2clientNotify,
    defaultValue: moduleNo,
  ),
  networkModemPreferOnSetting,
  networkConnCheckSetting,
];

class _WifiSettingsScreenState extends State<WifiSettingsScreen> {
  final GlobalKey<ModuleSettingsFormState> _form = GlobalKey();
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());

  late final List<ModuleSettingSection> _sections = [
    ModuleSettingSection(
      title: _sectionBoot,
      intro: _sectionBootIntro,
      settings: wifiBootSettings,
    ),
    const ModuleSettingSection(
      title: _sectionAdvanced,
      settings: _advancedSettings,
    ),
  ];

  WifiModuleStatus? _status;
  /// The names in `wifi.ssid`: client networks and their side entries.
  WifiClientNetworks _clients = const WifiClientNetworks();
  List<String> get _clientNetworks => _clients.networks;
  List<String> _apNetworks = const [];
  bool _loadingLists = true;
  bool _busy = false;

  /// Whether the one-off hint at a network row (tap changes its password) is
  /// up. Needs a row, so it waits while both lists are empty. The form's own
  /// hint is off on this page, or two would show at once.
  bool _showHint = false;
  final GlobalKey _hintRowKey = GlobalKey();
  ({bool accessPoint, String ssid})? _hintRow;

  /// The `auto` instances as the form holds them. Null until the form has read
  /// `config list auto`, or without an answer: unknown, which is not the same as
  /// no boot networks.
  Map<String, String>? get _bootSettings => _form.currentState?.values['auto'];

  @override
  void initState() {
    super.initState();
    _loadOwn();
  }

  /// Loads the status and the network lists, which the form does not.
  Future<void> _loadOwn() async {
    setState(() => _loadingLists = _clientNetworks.isEmpty && _apNetworks.isEmpty);
    final status = await _shell.run('wifi status');
    if (!mounted) return;
    final clients = await _shell.configNames('wifi.ssid');
    if (!mounted) return;
    final aps = await _shell.configNames('wifi.ap');
    if (!mounted) return;
    setState(() {
      if (status != null && !looksLikeShellError(status)) {
        _status = parseWifiStatus(status);
      }
      if (clients != null) _clients = parseWifiClientNames(clients);
      if (aps != null) _apNetworks = aps;
      _loadingLists = false;
    });
    await _maybeShowHint();
  }

  /// Recorded as seen when shown, not when dismissed.
  Future<void> _maybeShowHint() async {
    if (_showHint) return;
    final row = _clientNetworks.isNotEmpty
        ? (accessPoint: false, ssid: _clientNetworks.first)
        : _apNetworks.isNotEmpty
            ? (accessPoint: true, ssid: _apNetworks.first)
            : null;
    if (row == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.moduleWifi)) return;
    setState(() {
      _hintRow = row;
      _showHint = true;
    });
    await FeatureHintStore.markSeen(prefs, FeatureHint.moduleWifi);
  }

  Future<void> _reloadAll() async {
    await Future.wait([_loadOwn(), _form.currentState?.reload() ?? Future.value()]);
  }

  Future<void> _reloadStatusSoon() async {
    // A mode switch takes the radio a few seconds to settle.
    await Future<void>.delayed(const Duration(seconds: 4));
    if (!mounted) return;
    await _loadOwn();
  }

  void _say(String message, Color color) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));


  Future<void> _switchMode() async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<OvmsDataProvider>();
    final bootSettings = _bootSettings;
    // The dialog preselects the boot mode and networks; without them it would
    // offer `ap` and no SSIDs as if configured so.
    if (bootSettings == null) {
      _say(l10n.moduleWifi_bootUnknown, AppColors.warning);
      return;
    }
    final choice = await showDialog<_ModeChoice>(
      context: context,
      builder: (context) => _ModeDialog(
        clientNetworks: _clientNetworks,
        apNetworks: _apNetworks,
        bootSettings: bootSettings,
        onDirectLink: provider.isDirectMode,
      ),
    );
    if (choice == null || !mounted) return;

    final args = <String>[choice.mode];
    try {
      switch (choice.mode) {
        case 'client':
          if (choice.clientSsid.isNotEmpty) {
            args.add(quoteShellArgument(choice.clientSsid));
          }
        case 'ap':
          if (choice.apSsid.isNotEmpty) {
            args.add(quoteShellArgument(choice.apSsid));
          }
        case 'apclient':
          // Positional: the firmware reads `""` for the AP SSID as the boot
          // default.
          args.add(quoteShellArgument(choice.apSsid));
          if (choice.clientSsid.isNotEmpty) {
            args.add(quoteShellArgument(choice.clientSsid));
          }
      }
    } on UnquotableValueException {
      // A stored name the shell cannot take (written by other means).
      _say(l10n.moduleForm_unquotable, AppColors.danger);
      return;
    }
    setState(() => _busy = true);
    final result = await _shell.exec('wifi mode ${args.join(' ')}');
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.maybeDone) {
      // Silence is expected when the switch took the link down.
      _say(l10n.moduleWifi_switching, AppColors.info);
      unawaited(_reloadStatusSoon());
    } else {
      _say(
          result.unsent
              ? l10n.moduleForm_noAnswer
              : l10n.moduleForm_rejected(result.output),
          AppColors.danger);
    }
  }

  Future<void> _reconnect() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    final result = await _shell.exec('wifi reconnect');
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.maybeDone) {
      _say(l10n.moduleWifi_reconnecting, AppColors.info);
      unawaited(_reloadStatusSoon());
    } else {
      _say(
          result.unsent
              ? l10n.moduleForm_noAnswer
              : l10n.moduleForm_rejected(result.output),
          AppColors.danger);
    }
  }


  Future<void> _addNetwork({required bool accessPoint, String? ssid}) async {
    final l10n = AppLocalizations.of(context)!;
    final param = accessPoint ? 'wifi.ap' : 'wifi.ssid';
    final entry = await showDialog<_NetworkEntry>(
      context: context,
      builder: (context) => _NetworkDialog(
        shell: _shell,
        accessPoint: accessPoint,
        initialSsid: ssid,
        hasCustomMac: ssid != null && _clients.withMac.contains(ssid),
      ),
    );
    if (entry == null || !mounted) return;
    setState(() => _busy = true);
    // The password first: a MAC entry means nothing without its network.
    final writes = <Future<ModuleWrite> Function()>[
      if (entry.password != null)
        () => _shell.configSet(param, entry.ssid, entry.password!),
      if (entry.mac case final mac?)
        mac.isEmpty
            ? () => _shell.configRm(param, '${entry.ssid}$kWifiMacSuffix')
            : () => _shell.configSet(param, '${entry.ssid}$kWifiMacSuffix', mac),
    ];
    ModuleWrite? failed;
    for (final write in writes) {
      final result = await write();
      if (!result.ok) {
        failed = result;
        break;
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (failed != null) {
      _say(
        failed.silent
            ? l10n.moduleForm_noAnswer
            : failed.unquotable
                ? l10n.moduleForm_unquotable
                : l10n.moduleForm_rejected(failed.output),
        AppColors.danger,
      );
      await _loadOwn();
      return;
    }
    if (writes.isNotEmpty) {
      _say(l10n.moduleWifi_networkSaved(entry.ssid), AppColors.success);
    }
    await _loadOwn();
  }

  Future<void> _removeNetwork({required bool accessPoint, required String ssid}) async {
    final l10n = AppLocalizations.of(context)!;
    // A boot mode whose SSID is gone is silently inhibited at the next start.
    final bootKey = accessPoint ? 'wifi.ssid.ap' : 'wifi.ssid.client';
    final bootSettings = _bootSettings;
    // Unread does not mean unnamed: no removal until the module has answered.
    final bootUnknown = bootSettings == null;
    final namedAtBoot = bootSettings != null &&
        (bootSettings[bootKey] == ssid ||
            (accessPoint &&
                ssid == 'OVMS' &&
                (bootSettings[bootKey] ?? '').isEmpty));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.moduleWifi_removeTitle(ssid)),
        content: Text(bootUnknown
            ? l10n.moduleWifi_bootUnknown
            : namedAtBoot
                ? l10n.moduleWifi_removeNamedAtBoot
                : l10n.moduleWifi_removeBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.common_cancel),
          ),
          if (!namedAtBoot && !bootUnknown)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.moduleWifi_removeAction),
            ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final param = accessPoint ? 'wifi.ap' : 'wifi.ssid';
    var result = await _shell.configRm(param, ssid);
    // Its static address and MAC go too, as on the firmware's page; they would
    // apply again to a network added later under the same name.
    if (result.ok && !accessPoint) {
      for (final side in _clients.sideEntriesOf(ssid)) {
        result = await _shell.configRm(param, side);
        if (!result.ok) break;
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.ok) {
      _say(l10n.moduleForm_rejected(result.output), AppColors.danger);
      await _loadOwn();
      return;
    }
    await _loadOwn();
  }


  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final enabled = connected && !_busy;

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(l10n.moduleWifi_title),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            icon: const Icon(Icons.refresh),
            onPressed: _reloadAll,
          ),
        ],
      ),
      body: ModuleSettingsForm(
        key: _form,
        shell: _shell,
        sections: _sections,
        showHint: false,
        headerBuilder: (context, values) => [
          _statusCard(l10n, theme, enabled),
          _networksCard(l10n, theme, enabled,
              accessPoint: false, boot: values['auto'] ?? const {}),
          _networksCard(l10n, theme, enabled,
              accessPoint: true, boot: values['auto'] ?? const {}),
        ],
      ),
    );

    // The scaffold is always a child of this stack, with or without a hint.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_showHint)
          FeatureHintOverlay(
            steps: [
              FeatureHintStep(
                target: _hintRowKey,
                title: (_hintRow?.accessPoint ?? false)
                    ? l10n.moduleWifi_sectionApNetworks
                    : l10n.moduleWifi_sectionClientNetworks,
                text: l10n.wifiHint_network,
              ),
            ],
            onDismissed: () => setState(() => _showHint = false),
          ),
      ],
    );
  }

  Widget _card(ThemeData theme, String title, List<Widget> children) => Card(
        elevation: theme.cardTheme.elevation,
        shape: theme.cardTheme.shape,
        color: theme.cardTheme.color,
        margin: theme.cardTheme.margin,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(title,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: AppColors.accentPrimary)),
              ),
              ...children,
            ],
          ),
        ),
      );

  Widget _row(ThemeData theme, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 110,
              child: Text(label,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: AppColors.textSecondary)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
          ],
        ),
      );

  String _modeName(AppLocalizations l10n, WifiModuleMode mode) =>
      switch (mode) {
        WifiModuleMode.off => l10n.moduleWifi_modeOff,
        WifiModuleMode.client => l10n.moduleWifi_modeClient,
        WifiModuleMode.ap => l10n.moduleWifi_modeAp,
        WifiModuleMode.apClient => l10n.moduleWifi_modeApClient,
        WifiModuleMode.scan => l10n.moduleWifi_modeScan,
        WifiModuleMode.unknown => '—',
      };

  Widget _statusCard(AppLocalizations l10n, ThemeData theme, bool enabled) {
    final status = _status;
    return _card(theme, l10n.moduleWifi_sectionNow, [
      if (status == null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(l10n.moduleWifi_statusUnknown,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textTertiary)),
        )
      else ...[
        _row(theme, l10n.moduleWifi_mode, _modeName(l10n, status.mode)),
        if (status.hasClient)
          _row(
            theme,
            l10n.moduleWifi_clientNetwork,
            [
              status.staSsid ?? '—',
              if (status.staRssi != null) '(${status.staRssi!.round()} dBm)',
              if (status.staBinding == 'scanning') '· ${l10n.moduleWifi_scanning}',
            ].join(' '),
          ),
        if (status.hasClient && status.staIp != null)
          _row(theme, l10n.moduleWifi_ip, status.staIp!),
        if (status.hasAp)
          _row(
            theme,
            l10n.moduleWifi_accessPoint,
            [
              status.apSsid ?? '—',
              if (status.apStations != null)
                '· ${l10n.moduleWifi_stations(status.apStations!)}',
            ].join(' '),
          ),
        ExpansionTile(
          title: Text(l10n.moduleWifi_details, style: theme.textTheme.bodyMedium),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          shape: const Border(),
          collapsedShape: const Border(),
          children: [
            SelectableText(status.raw,
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontFamily: 'RobotoMono')),
          ],
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: enabled ? _switchMode : null,
              icon: const Icon(Icons.swap_horiz),
              label: Text(l10n.moduleWifi_switchMode),
            ),
            OutlinedButton.icon(
              onPressed: enabled ? _reconnect : null,
              icon: const Icon(Icons.wifi_find),
              label: Text(l10n.moduleWifi_reconnect),
            ),
          ],
        ),
      ),
    ]);
  }

  /// Notes under a network's name: used at boot, and a client network's side
  /// entries.
  Widget? _networkNotes(AppLocalizations l10n, String ssid,
      {required bool accessPoint,
      required String atBoot,
      required ThemeData theme}) {
    final notes = [
      if (ssid == atBoot || (accessPoint && atBoot.isEmpty && ssid == 'OVMS'))
        l10n.moduleWifi_usedAtBoot,
      if (!accessPoint && _clients.withMac.contains(ssid))
        l10n.moduleWifi_customMac,
      if (!accessPoint && _clients.withStaticIp.contains(ssid))
        l10n.moduleWifi_staticIp,
    ];
    if (notes.isEmpty) return null;
    return Text(notes.join(' · '),
        style: theme.textTheme.bodySmall
            ?.copyWith(color: AppColors.textTertiary));
  }

  Widget _networksCard(AppLocalizations l10n, ThemeData theme, bool enabled,
      {required bool accessPoint, required Map<String, String> boot}) {
    final networks = accessPoint ? _apNetworks : _clientNetworks;
    final bootKey = accessPoint ? 'wifi.ssid.ap' : 'wifi.ssid.client';
    final atBoot = boot[bootKey] ?? '';
    return _card(
      theme,
      accessPoint ? l10n.moduleWifi_sectionApNetworks : l10n.moduleWifi_sectionClientNetworks,
      [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text(
            accessPoint
                ? l10n.moduleWifi_apNetworksIntro
                : l10n.moduleWifi_clientNetworksIntro,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary),
          ),
        ),
        if (_loadingLists)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
                child: SizedBox(
                    width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
          )
        else if (networks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(l10n.moduleWifi_noNetworks,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textTertiary)),
          )
        else
          for (final ssid in networks)
            ListTile(
              key: _hintRow != null &&
                      _hintRow!.accessPoint == accessPoint &&
                      _hintRow!.ssid == ssid
                  ? _hintRowKey
                  : null,
              dense: true,
              leading: Icon(
                accessPoint ? Icons.router_outlined : Icons.wifi,
                color: AppColors.iconSecondary,
              ),
              title: Text(ssid),
              subtitle: _networkNotes(l10n, ssid,
                  accessPoint: accessPoint, atBoot: atBoot, theme: theme),
              trailing: IconButton(
                tooltip: l10n.moduleWifi_removeAction,
                icon: Icon(Icons.delete_outline, color: AppColors.danger),
                onPressed: enabled
                    ? () => _removeNetwork(accessPoint: accessPoint, ssid: ssid)
                    : null,
              ),
              onTap: enabled
                  ? () => _addNetwork(accessPoint: accessPoint, ssid: ssid)
                  : null,
            ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: enabled ? () => _addNetwork(accessPoint: accessPoint) : null,
              icon: const Icon(Icons.add),
              label: Text(accessPoint
                  ? l10n.moduleWifi_addApNetwork
                  : l10n.moduleWifi_addClientNetwork),
            ),
          ),
        ),
      ],
    );
  }
}


class _ModeChoice {
  const _ModeChoice(this.mode, {this.clientSsid = '', this.apSsid = ''});
  final String mode;
  final String clientSsid;
  final String apSsid;
}

/// Picks a live mode and the networks it needs, starting on the boot settings.
class _ModeDialog extends StatefulWidget {
  const _ModeDialog({
    required this.clientNetworks,
    required this.apNetworks,
    required this.bootSettings,
    required this.onDirectLink,
  });

  final List<String> clientNetworks;
  final List<String> apNetworks;
  final Map<String, String> bootSettings;
  final bool onDirectLink;

  @override
  State<_ModeDialog> createState() => _ModeDialogState();
}

class _ModeDialogState extends State<_ModeDialog> {
  late String _mode = widget.bootSettings['wifi.mode'] ?? 'ap';
  late String _clientSsid = widget.bootSettings['wifi.ssid.client'] ?? '';
  late String _apSsid = widget.bootSettings['wifi.ssid.ap'] ?? '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final wantsClient = _mode == 'client' || _mode == 'apclient';
    final wantsAp = _mode == 'ap' || _mode == 'apclient';
    return AlertDialog(
      title: Text(l10n.moduleWifi_switchMode),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.onDirectLink)
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(l10n.moduleWifi_switchWarningDirect,
                    style: theme.textTheme.bodySmall),
              ),
            RadioGroup<String>(
              groupValue: _mode,
              onChanged: (v) => setState(() => _mode = v ?? _mode),
              child: Column(
                children: [
                  for (final choice in wifiModeChoices)
                    RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: choice.value,
                      title: Text(choice.label(l10n)),
                    ),
                ],
              ),
            ),
            if (wantsClient) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                // Otherwise the button sizes to its widest item and a long
                // label overflows the field.
                isExpanded: true,
                initialValue: widget.clientNetworks.contains(_clientSsid)
                    ? _clientSsid
                    : '',
                decoration: InputDecoration(
                    labelText: l10n.moduleWifi_bootClientSsid, isDense: true),
                items: [
                  DropdownMenuItem(
                      value: '',
                      child: Text(l10n.moduleWifi_anyKnownNetwork, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  for (final ssid in widget.clientNetworks)
                    DropdownMenuItem(
                        value: ssid, child: Text(ssid, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _clientSsid = v ?? ''),
              ),
            ],
            if (wantsAp) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue:
                    widget.apNetworks.contains(_apSsid) ? _apSsid : '',
                decoration: InputDecoration(
                    labelText: l10n.moduleWifi_bootApSsid, isDense: true),
                items: [
                  DropdownMenuItem(
                      value: '',
                      child: Text(l10n.moduleWifi_bootDefaultAp, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  for (final ssid in widget.apNetworks)
                    DropdownMenuItem(
                        value: ssid, child: Text(ssid, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _apSsid = v ?? ''),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.common_cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _ModeChoice(_mode, clientSsid: _clientSsid, apSsid: _apSsid),
          ),
          child: Text(l10n.moduleWifi_switchAction),
        ),
      ],
    );
  }
}

/// The network dialog's result. A null [password] keeps the stored one. A null
/// [mac] leaves the MAC entry as it is, an empty one removes it.
class _NetworkEntry {
  const _NetworkEntry(this.ssid, {this.password, this.mac});
  final String ssid;
  final String? password;
  final String? mac;
}

/// SSID and password of one network, with a scan for the SSID. A client network
/// can be open (password `-`) and have its own MAC address (`<ssid>.ovms.mac`).
/// `wifi.ssid` is protected, so neither can be read back: an existing network's
/// fields start empty, and empty keeps what is stored.
class _NetworkDialog extends StatefulWidget {
  const _NetworkDialog({
    required this.shell,
    required this.accessPoint,
    this.initialSsid,
    this.hasCustomMac = false,
  });

  final ModuleShell shell;
  final bool accessPoint;
  final String? initialSsid;

  /// Whether the edited network has a `.ovms.mac` entry.
  final bool hasCustomMac;

  @override
  State<_NetworkDialog> createState() => _NetworkDialogState();
}

class _NetworkDialogState extends State<_NetworkDialog> {
  late final TextEditingController _ssid =
      TextEditingController(text: widget.initialSsid ?? '');
  final TextEditingController _password = TextEditingController();
  final TextEditingController _mac = TextEditingController();
  bool _showPassword = false;
  bool _open = false;
  bool _removeMac = false;
  String? _ssidError;
  String? _passwordError;
  String? _macError;

  @override
  void dispose() {
    _ssid.dispose();
    _password.dispose();
    _mac.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final ssid = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _ScanSheet(shell: widget.shell),
    );
    if (ssid == null || !mounted) return;
    setState(() {
      _ssid.text = ssid;
      _ssidError = null;
    });
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    // Not trimmed: leading and trailing spaces are part of an SSID.
    final ssid = _ssid.text;
    final password = _password.text;
    final mac = _mac.text.trim();
    // Only the unchanged SSID may keep its password; a renamed one is a new
    // network.
    final existing = widget.initialSsid != null && ssid == widget.initialSsid;
    setState(() {
      // `wifi_config_t` limits: SSID 32 bytes, passphrase 63. Beyond them
      // `esp_wifi_set_config` refuses and `AutoInit` silently inhibits the mode.
      _ssidError = ssid.trim().isEmpty
          ? l10n.moduleWifi_ssidRequired
          : utf8.encode(ssid).length > 32
              ? l10n.moduleWifi_ssidTooLong
              : null;
      // WPA2 needs eight characters; less is refused and inhibited the same way.
      _passwordError = _open
          ? null
          : password.isEmpty
              ? (existing ? null : l10n.moduleWifi_passwordRequired)
              : widget.accessPoint && password.length < 8
                  ? l10n.moduleWifi_apPasswordTooShort
                  : utf8.encode(password).length > 63
                      ? l10n.moduleWifi_passwordTooLong
                      : null;
      _macError = _removeMac || mac.isEmpty
          ? null
          : switch (wifiMacProblem(mac)) {
              WifiMacProblem.format => l10n.moduleWifi_macInvalid,
              WifiMacProblem.multicast => l10n.moduleWifi_macMulticast,
              null => null,
            };
    });
    if (_ssidError != null || _passwordError != null || _macError != null) {
      return;
    }
    Navigator.pop(
      context,
      _NetworkEntry(
        ssid,
        password: _open
            ? kWifiOpenNetworkPassword
            : password.isEmpty
                ? null
                : password,
        mac: widget.accessPoint
            ? null
            : _removeMac
                ? ''
                : mac.isEmpty
                    ? null
                    : mac.toLowerCase(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final client = !widget.accessPoint;
    return AlertDialog(
      title: Text(widget.accessPoint
          ? l10n.moduleWifi_addApNetwork
          : l10n.moduleWifi_addClientNetwork),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _ssid,
              autofocus: widget.initialSsid == null,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'SSID',
                errorText: _ssidError,
                suffixIcon: widget.accessPoint
                    ? null
                    : IconButton(
                        tooltip: l10n.moduleWifi_scan,
                        icon: const Icon(Icons.radar),
                        onPressed: _scan,
                      ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              enabled: !_open,
              autofocus: widget.initialSsid != null,
              autocorrect: false,
              obscureText: !_showPassword,
              decoration: InputDecoration(
                labelText: l10n.moduleWifi_password,
                helperText: widget.initialSsid != null
                    ? l10n.moduleWifi_passwordReplaces
                    : widget.accessPoint
                        ? l10n.moduleWifi_apPasswordHelp
                        : null,
                helperMaxLines: 3,
                errorText: _passwordError,
                suffixIcon: IconButton(
                  icon: Icon(
                      _showPassword ? Icons.visibility_off : Icons.visibility),
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (client) ...[
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l10n.moduleWifi_openNetwork),
                value: _open,
                onChanged: (v) => setState(() {
                  _open = v ?? false;
                  _passwordError = null;
                }),
              ),
              TextField(
                controller: _mac,
                enabled: !_removeMac,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l10n.moduleWifi_mac,
                  hintText: '02:11:22:33:44:55',
                  helperText: widget.hasCustomMac
                      ? l10n.moduleWifi_macKeep
                      : l10n.moduleWifi_macHelp,
                  helperMaxLines: 4,
                  errorText: _macError,
                ),
                onSubmitted: (_) => _submit(),
              ),
              if (widget.hasCustomMac)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(l10n.moduleWifi_macRemove),
                  value: _removeMac,
                  onChanged: (v) => setState(() {
                    _removeMac = v ?? false;
                    _macError = null;
                  }),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.common_cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.common_save)),
      ],
    );
  }
}

/// `wifi scan -j`, strongest first. Pops the tapped SSID. A scan takes the
/// radio, so a wifi-client module briefly loses its uplink; the sheet says so.
class _ScanSheet extends StatefulWidget {
  const _ScanSheet({required this.shell});
  final ModuleShell shell;

  @override
  State<_ScanSheet> createState() => _ScanSheetState();
}

class _ScanSheetState extends State<_ScanSheet> {
  List<WifiScanEntry>? _entries;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _entries = null;
      _failed = false;
    });
    // A scan dwells on every channel, so allow more than the default window.
    final output = await widget.shell
        .run('wifi scan -j', timeout: const Duration(seconds: 40));
    if (!mounted) return;
    final entries = output == null ? null : parseWifiScan(output);
    setState(() {
      _entries = entries ?? const [];
      _failed = entries == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final entries = _entries;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(l10n.moduleWifi_scanIntro,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.textSecondary)),
              ),
              IconButton(
                tooltip: l10n.apiError_retry,
                icon: const Icon(Icons.refresh),
                onPressed: entries == null ? null : _scan,
              ),
            ],
          ),
        ),
        // The list below pads itself for the navigation bar; these three
        // placeholders must do it themselves.
        if (entries == null)
          Padding(
            padding: withBottomSystemInset(context, const EdgeInsets.all(32)),
            child: const CircularProgressIndicator(),
          )
        else if (_failed)
          Padding(
            padding: withBottomSystemInset(
                context, const EdgeInsets.fromLTRB(16, 8, 16, 24)),
            child: Text(l10n.moduleWifi_scanFailed,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.danger)),
          )
        else if (entries.isEmpty)
          Padding(
            padding: withBottomSystemInset(
                context, const EdgeInsets.fromLTRB(16, 8, 16, 24)),
            child: Text(l10n.moduleWifi_scanEmpty,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textTertiary)),
          )
        else
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final e = entries[index];
                return ListTile(
                  leading: Icon(
                    e.rssi > -67
                        ? Icons.network_wifi
                        : e.rssi > -80
                            ? Icons.network_wifi_3_bar
                            : Icons.network_wifi_1_bar,
                    color: AppColors.iconSecondary,
                  ),
                  title: Text(e.ssid),
                  subtitle: Text(
                      '${e.rssi} dBm · ${l10n.moduleWifi_channel(e.channel)} · ${e.isOpen ? l10n.moduleWifi_open : e.auth}'),
                  onTap: () => Navigator.of(context).pop(e.ssid),
                );
              },
            ),
          ),
      ],
    );
  }
}
