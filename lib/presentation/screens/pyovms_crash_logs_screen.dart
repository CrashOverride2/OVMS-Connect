import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:ovms_connect/core/api/pyovms_config_api_service.dart';
import 'package:ovms_connect/core/models/pyovms_config_models.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';

/// Crash reports and debug records the module uploaded to the PyOVMS server,
/// which parses them and keeps them for 90 days at most. The backtrace is
/// copyable.
class PyovmsCrashLogsScreen extends StatefulWidget {
  const PyovmsCrashLogsScreen({super.key, required this.vehicleId});

  final String vehicleId;

  @override
  State<PyovmsCrashLogsScreen> createState() => _PyovmsCrashLogsScreenState();
}

class _PyovmsCrashLogsScreenState extends State<PyovmsCrashLogsScreen> {
  final PyovmsConfigApiService _api = PyovmsConfigApiService();

  bool _loading = true;
  Object? _error;
  VehicleLogs _logs = const VehicleLogs(crashLogs: [], debugLogs: []);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final logs = await _api.fetchLogs(widget.vehicleId);
      if (!mounted) return;
      setState(() {
        _logs = logs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.pyovmsLogs_crashTitle,
          style: theme.appBarTheme.titleTextStyle,
        ),
      ),
      // No SafeArea: the list pads itself with withBottomSystemInset, so content
      // scrolls behind a translucent navigation bar.
      body: _buildBody(context, l10n),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ApiErrorView(error: _error, onRetry: _load);

    final theme = Theme.of(context);
    if (_logs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.verified_outlined,
                  size: 44, color: AppColors.textTertiary),
              const SizedBox(height: 14),
              Text(
                l10n.pyovmsLogs_noCrashLogs,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
        children: [
          // Above both sections: the server spends the byte budget on crash
          // reports first, so either list may be cut short.
          if (_logs.truncated) _buildTruncatedNotice(theme, l10n),
          if (_logs.crashLogs.isNotEmpty) ...[
            _buildHeading(theme, l10n.pyovmsLogs_crashSection),
            ..._logs.crashLogs.map((log) => _buildCrashCard(l10n, log)),
          ],
          if (_logs.debugLogs.isNotEmpty) ...[
            _buildHeading(theme, l10n.pyovmsLogs_debugSection),
            ..._logs.debugLogs.map((log) => _buildDebugCard(log)),
          ],
        ],
      ),
    );
  }

  /// Says that the list is short because the server ran out of response budget,
  /// not because there are no more records.
  Widget _buildTruncatedNotice(ThemeData theme, AppLocalizations l10n) {
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.pyovmsLogs_truncated,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeading(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
      child: Text(
        text,
        style: theme.textTheme.titleMedium
            ?.copyWith(color: theme.colorScheme.primary),
      ),
    );
  }

  /// The V2/V3 marker the server derived from the record type: the transport that
  /// carried the report.
  Widget _buildProtocolChip(ThemeData theme, String protocol) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        protocol.toUpperCase(),
        style: theme.textTheme.labelSmall
            ?.copyWith(color: theme.colorScheme.primary),
      ),
    );
  }

  Widget _buildCrashCard(AppLocalizations l10n, CrashLogEntry log) {
    final theme = Theme.of(context);
    final timeFormat = DateFormat.yMd().add_Hms();

    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Row(
          children: [
            Expanded(
              child: Text(
                log.timestamp != null
                    ? timeFormat.format(log.timestamp!)
                    : l10n.valueNotAvailable,
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: AppColors.textPrimary),
              ),
            ),
            _buildProtocolChip(theme, log.protocol),
          ],
        ),
        subtitle: Text(
          log.reasonText ?? l10n.valueNotAvailable,
          style: theme.textTheme.bodySmall?.copyWith(
            color: log.isAbort ? AppColors.danger : AppColors.warning,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          _buildRow(theme, l10n.pyovmsLogs_firmware, log.firmware),
          _buildRow(theme, l10n.pyovmsLogs_buildId, log.buildId),
          _buildRow(
            theme,
            l10n.pyovmsLogs_reason,
            log.reasonCode == null
                ? log.reasonText
                : '${log.reasonCode} (${log.reasonText ?? ''})',
          ),
          _buildRow(theme, l10n.pyovmsLogs_abort,
              log.isAbort ? l10n.pyovmsLogs_yes : l10n.pyovmsLogs_no),
          _buildRow(theme, 'PC', log.pc),
          _buildRow(theme, l10n.pyovmsLogs_crashTask,
              _task(log.crashTaskName, log.crashTaskPrio)),
          _buildRow(theme, l10n.pyovmsLogs_runningTask,
              _task(log.runningTaskName, log.runningTaskPrio)),
          if (log.backtrace != null && log.backtrace!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(l10n.pyovmsLogs_backtrace,
                      style: theme.textTheme.titleSmall),
                ),
                IconButton(
                  tooltip: l10n.common_copy,
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () => _copy(log.backtrace!),
                ),
              ],
            ),
            _buildMonospaceBlock(theme, log.backtrace!),
          ],
        ],
      ),
    );
  }

  Widget _buildDebugCard(DebugLogEntry log) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final timeFormat = DateFormat.yMd().add_Hms();

    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Row(
          children: [
            Expanded(
              child: Text(
                log.timestamp != null
                    ? timeFormat.format(log.timestamp!)
                    : l10n.valueNotAvailable,
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: AppColors.textPrimary),
              ),
            ),
            _buildProtocolChip(theme, log.protocol),
          ],
        ),
        subtitle: Text(log.recordType, style: theme.textTheme.bodySmall),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: l10n.common_copy,
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () => _copy(log.data),
              ),
            ],
          ),
          _buildMonospaceBlock(theme, log.data),
        ],
      ),
    );
  }

  String? _task(String? name, String? prio) {
    if (name == null || name.isEmpty) return null;
    return prio == null || prio.isEmpty ? name : '$name ($prio)';
  }

  Widget _buildRow(ThemeData theme, String label, String? value) {
    if (value == null || value.trim().isEmpty || value == 'N/A') {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  /// A backtrace is one long line; it scrolls sideways in its own box so the page
  /// does not.
  Widget _buildMonospaceBlock(ThemeData theme, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceInput,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily: 'RobotoMono',
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.common_copiedToClipboard)));
  }
}
