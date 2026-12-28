import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/module_setting.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_setting_tables.dart';
import 'package:ovms_connect/presentation/widgets/module_settings_form.dart';

/// The cellular modem: SIM, data connection, network type, GPS and GPS while
/// parked; `web_cfg_cellular.cpp` as a form, above the raw `cellular status`.
///
/// Only the shell's `Unrecognised command` means a build without the cellular
/// component and reduces the page to what serves the wifi too; any other
/// answer is shown and leaves the page whole.
///
/// [cellularSections] depends on the firmware: IP version and firewall exist
/// on the fork with ESP-IDF 5, the modem driver on the original. Both come from
/// the module's own `m.version` ([ModuleSettingsForm.onVersion]), never the
/// `m/version` metric, which may be absent or cached from before a reflash.
class CellularSettingsScreen extends StatefulWidget {
  const CellularSettingsScreen({
    super.key,
    @visibleForTesting this.shell,
    @visibleForTesting this.idfMajor,
    @visibleForTesting this.firmware,
  });

  final ModuleShell? shell;

  /// Stand in for the module's `m.version` in tests. Pass both: a form given
  /// its line does not ask.
  final int? idfMajor;
  final ModuleFirmware? firmware;

  @override
  State<CellularSettingsScreen> createState() => _CellularSettingsScreenState();
}

class _CellularSettingsScreenState extends State<CellularSettingsScreen> {
  final GlobalKey<ModuleSettingsFormState> _form = GlobalKey();
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());

  /// `m.version` as the module stated it to the form; null until then.
  String? _version;

  bool get _idf5 =>
      (widget.idfMajor ?? idfMajorFromVersion(_version) ?? 0) >= 5;

  // Built once, so a rebuild hands the form the same tables.
  late final _sectionsBefore5 = cellularSections(idf5: false);
  late final _sectionsOn5 = cellularSections(idf5: true);
  List<ModuleSettingSection> get _sections =>
      _idf5 ? _sectionsOn5 : _sectionsBefore5;

  void _versionStated(String version) {
    if (version == _version || !mounted) return;
    setState(() => _version = version);
  }

  String? _status;
  bool _statusLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final output = await _shell.run('cellular status');
    if (!mounted) return;
    setState(() {
      // As the module prints it, with the SIM PIN masked: the status spells it
      // out in clear while it is wrong.
      _status = output == null ? null : maskModemPin(output.trim());
      _statusLoaded = true;
    });
  }

  Future<void> _reloadAll() async {
    await Future.wait(
        [_loadStatus(), _form.currentState?.reload() ?? Future.value()]);
  }

  /// The firmware has no cellular component: the root shell's answer to an
  /// unknown command (`OvmsCommand::Execute`, same in both trees). An error or
  /// a reply cut short says nothing about the build.
  bool get _noModem =>
      _statusLoaded &&
      _status != null &&
      _status!.startsWith('Unrecognised command');

  /// Everything, or, without the cellular component, only the network settings
  /// the wifi also uses (DNS servers, IPv6 preference); nothing would read the
  /// rest.
  List<ModuleSettingSection> get _shownSections {
    if (!_noModem) return _sections;
    return [
      for (final section in _sections)
        if (section.settings.any(_servesWifi))
          ModuleSettingSection(
            title: section.title,
            intro: section.intro,
            visibleWhen: section.visibleWhen,
            settings: [
              for (final s in section.settings)
                if (_servesWifi(s)) s
            ],
          ),
    ];
  }

  static bool _servesWifi(ModuleSetting setting) =>
      setting.param == 'network' &&
      !setting.key.startsWith('modem.') &&
      !setting.key.startsWith('fw.');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final status = _status;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.moduleCellular_title),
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
        sections: _shownSections,
        firmware: widget.firmware,
        onVersion: _versionStated,
        // Shows the modem's reaction to the write, e.g. a PIN error clearing.
        onWritten: (_, __) => _loadStatus(),
        header: [
          if (_noModem)
            Container(
              margin: const EdgeInsets.fromLTRB(4, 4, 4, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 18, color: AppColors.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(l10n.moduleCellular_noModem,
                        style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
          Card(
            elevation: theme.cardTheme.elevation,
            shape: theme.cardTheme.shape,
            color: theme.cardTheme.color,
            margin: theme.cardTheme.margin,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.moduleServer_sectionStatus,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(color: AppColors.accentPrimary)),
                  const SizedBox(height: 6),
                  if (status == null)
                    Text(l10n.moduleWifi_statusUnknown,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: AppColors.textTertiary))
                  else
                    SelectableText(status,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(fontFamily: 'RobotoMono')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
