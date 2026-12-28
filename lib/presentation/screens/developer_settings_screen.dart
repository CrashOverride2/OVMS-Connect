import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/services/mqtt_logger.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/developer_mode.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/mqtt_log_screen.dart';

/// Developer options: the switch that records the MQTT log and the traces
/// (`traceLog`) in a store build, and the entry to the log.
///
/// The switch is in every build, for users asked to send a log. A debug or
/// OVMS_DEBUG_TOOLS build always records and says so instead.
class DeveloperSettingsScreen extends StatelessWidget {
  const DeveloperSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings_developer,
            style: theme.appBarTheme.titleTextStyle),
      ),
      body: ValueListenableBuilder<bool>(
        valueListenable: OvmsMqttLogger.developerMode,
        builder: (context, developerMode, _) {
          const buildAlwaysOn = OvmsMqttLogger.fileLoggingEnabled;
          final recording = buildAlwaysOn || developerMode;
          return ListView(
            children: [
              Card(
                margin: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        secondary: const Icon(Icons.bug_report_outlined),
                        title: Text(l10n.developer_modeTitle),
                        subtitle: Text(buildAlwaysOn
                            ? '${l10n.developer_modeDesc}\n${l10n.developer_alwaysOn}'
                            : l10n.developer_modeDesc),
                        value: recording,
                        onChanged: buildAlwaysOn
                            ? null
                            : (value) =>
                                unawaited(setDeveloperModeEnabled(value)),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.terminal_outlined),
                        title: Text(l10n.developer_logTitle),
                        subtitle: Text(recording
                            ? l10n.developer_logDesc
                            : l10n.developer_logOff),
                        trailing: const Icon(Icons.chevron_right),
                        enabled: recording,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const MqttLogScreen()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.privacy_tip_outlined,
                        size: 18, color: AppColors.textTertiary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.developer_privacyNote,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: AppColors.textTertiary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
