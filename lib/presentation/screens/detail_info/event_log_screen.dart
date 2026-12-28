import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

class EventLogScreen extends StatefulWidget {
  final bool showAppBar;
  const EventLogScreen({super.key, this.showAppBar = true});

  @override
  State<EventLogScreen> createState() => _EventLogScreenState();
}

class _EventLogScreenState extends State<EventLogScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // [watchEventLog] does not cover the connection state and topic prefix the
    // empty-state text depends on, so select them too.
    final ovmsDataProvider = context.watchEventLog();
    context.select<OvmsDataProvider, (OvmsMqttState, String?, String)>((p) =>
        (p.connectionStatus, p.activeVehicle?.id, p.ovmsUsername));
    final settingsProvider = context.watch<AppSettingsProvider>();
    final DateFormat timeFormat = DateFormat.Hms(settingsProvider.localeCode);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final bool isConnected = ovmsDataProvider.connectionStatus == OvmsMqttState.connected;
    final eventLog = ovmsDataProvider.eventLog;

    Widget bodyContent;

    if (!isConnected && eventLog.isEmpty) {
      bodyContent = Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            l10n.eventLog_notConnected,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: AppColors.textTertiary),
          ),
        ),
      );
    } else if (isConnected && eventLog.isEmpty) {
      bodyContent = Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            l10n.eventLog_waiting,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: AppColors.textTertiary),
          ),
        ),
      );
    } else {
      bodyContent = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.clear_all_outlined, size: 20),
                  label: Text(l10n.eventLog_clear),
                  onPressed: () => context.read<OvmsDataProvider>().clearEventLog(),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                )
              ],
            ),
          ),
          Expanded(
            child: eventLog.isEmpty
                ? Center(
                    child: Text(isConnected ? l10n.eventLog_noEvents : l10n.eventLog_notConnected,
                        style: TextStyle(fontSize: 16, color: AppColors.textTertiary)))
                : ListView.separated(
                    controller: _scrollController,
                    reverse: false,
                    padding: const EdgeInsets.all(8.0),
                    itemCount: eventLog.length,
                    itemBuilder: (context, index) {
                      final logEntry = eventLog[index];
                      String simplifiedTopic = logEntry.topic ?? '';
                      final baseEventPath = ovmsDataProvider.activeVehicle != null
                          ? 'ovms/${ovmsDataProvider.ovmsUsername}/${ovmsDataProvider.activeVehicle!.id}/event/'
                          : 'event/';
                      if (simplifiedTopic.startsWith(baseEventPath)) {
                        simplifiedTopic = simplifiedTopic.substring(baseEventPath.length);
                      }

                      return ListTile(
                        dense: true,
                        leading: Text(
                          timeFormat.format(logEntry.timestamp.toLocal()),
                          style: TextStyle(fontSize: 12, color: theme.textTheme.labelSmall?.color),
                        ),
                        title: SelectableText(logEntry.message,
                            style: TextStyle(fontSize: 13, color: theme.textTheme.bodyMedium?.color)),
                        subtitle: simplifiedTopic.isNotEmpty
                            ? Text(
                                simplifiedTopic,
                                style: TextStyle(fontSize: 10, color: theme.hintColor, fontStyle: FontStyle.italic),
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                      );
                    },
                    separatorBuilder: (context, index) => const Divider(height: 1, thickness: 0.5),
                  ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(l10n.eventLog_title, style: theme.appBarTheme.titleTextStyle),
            )
          : null,
      body: SafeArea(
        top: false,
        child: bodyContent,
      ),
    );
  }
}