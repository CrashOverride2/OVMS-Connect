import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/module_setting.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_setting_tables.dart';
import 'package:ovms_connect/presentation/widgets/module_settings_form.dart';

/// The module's MQTT link to its server: `server v3 status` as printed, then
/// mainly the update intervals, which decide freshness and data usage.
///
/// The connection settings (host, port, user) come last: a mistake there takes
/// the module off the server the app reads it through.
class ServerV3SettingsScreen extends StatelessWidget {
  const ServerV3SettingsScreen({super.key, @visibleForTesting this.shell});

  final ModuleShell? shell;

  @override
  Widget build(BuildContext context) => ServerStatusSettingsScreen(
        title: AppLocalizations.of(context)!.moduleServer_title,
        statusCommand: 'server v3 status',
        sections: serverV3Sections,
        shell: shell,
      );
}

/// The V2 link, which the classic OVMS apps read: `server v2 status` as
/// printed, then [serverV2Sections].
class ServerV2SettingsScreen extends StatelessWidget {
  const ServerV2SettingsScreen({super.key, @visibleForTesting this.shell});

  final ModuleShell? shell;

  @override
  Widget build(BuildContext context) => ServerStatusSettingsScreen(
        title: AppLocalizations.of(context)!.moduleServerV2_title,
        statusCommand: 'server v2 status',
        sections: serverV2Sections,
        shell: shell,
      );
}

/// A server page: the module's own status output above a settings form.
class ServerStatusSettingsScreen extends StatefulWidget {
  const ServerStatusSettingsScreen({
    super.key,
    required this.title,
    required this.statusCommand,
    required this.sections,
    this.shell,
  });

  final String title;
  final String statusCommand;
  final List<ModuleSettingSection> sections;
  final ModuleShell? shell;

  @override
  State<ServerStatusSettingsScreen> createState() =>
      _ServerStatusSettingsScreenState();
}

class _ServerStatusSettingsScreenState
    extends State<ServerStatusSettingsScreen> {
  final GlobalKey<ModuleSettingsFormState> _form = GlobalKey();
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());

  String? _status;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final output = await _shell.run(widget.statusCommand);
    if (!mounted) return;
    setState(() => _status = output?.trim());
  }

  Future<void> _reloadAll() async {
    await Future.wait([_loadStatus(), _form.currentState?.reload() ?? Future.value()]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final status = _status;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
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
        sections: widget.sections,
        header: [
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
