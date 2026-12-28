import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/posix_timezone.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/core/utils/timezone_regions.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/timezone_picker_sheet.dart';

/// Parsed `time status` output.
class ModuleTimeStatus {
  const ModuleTimeStatus({
    required this.timeZone,
    required this.utc,
    required this.local,
    required this.provider,
    required this.raw,
  });

  /// The POSIX rule in force, or `Not defined`.
  final String timeZone;
  final String utc;
  final String local;

  /// `ntp`, `gsm`, `gps`, …, or `None` for a module with no clock.
  final String provider;
  final String raw;
}

ModuleTimeStatus parseTimeStatus(String output) {
  String field(String label) {
    for (final line in const LineSplitter().convert(output)) {
      if (line.startsWith(label)) return line.substring(label.length).trim();
    }
    return '';
  }

  return ModuleTimeStatus(
    timeZone: field('Time Zone:'),
    utc: field('UTC Time:'),
    local: field('Local Time:'),
    provider: field('Provider:'),
    raw: output.trim(),
  );
}

/// The module's time zone: the POSIX rule (`vehicle timezone`) and the region
/// name the firmware's UI shows for it. The clock itself comes from NTP,
/// cellular or GPS; `time status` names which.
///
/// The ESP-IDF version decides how the rule is spelled
/// (`TimeZoneRegion.posixFor`). It is the module's own answer
/// ([ModuleShell.version]), never the `m/version` metric: a cached "v5" on a
/// 3.3 build writes a bracket form that parser reads hours off. Without an
/// answer, `posixFor(null)` gives the form every parser reads.
class TimeSettingsScreen extends StatefulWidget {
  const TimeSettingsScreen({super.key, @visibleForTesting this.shell});

  final ModuleShell? shell;

  @override
  State<TimeSettingsScreen> createState() => _TimeSettingsScreenState();
}

class _TimeSettingsScreenState extends State<TimeSettingsScreen> {
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());

  ModuleTimeStatus? _status;
  String _timezone = '';
  String _region = '';
  bool _loading = true;
  bool _silent = false;
  bool _busy = false;

  /// `m.version` as the module stated it on this visit; null until then or
  /// without an answer.
  String? _version;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _status == null;
      _silent = false;
    });
    // Parallel to the reads, so a silent module costs one reply window.
    final versionAsked = _version == null ? _shell.version() : null;
    final status = await _shell.run('time status');
    if (!mounted) return;
    final vehicle = await _shell.configList('vehicle');
    if (!mounted) return;
    var version = await versionAsked;
    if (!mounted) return;
    // Ask once more if only this reply was lost, before falling back to the form
    // every parser reads.
    if (versionAsked != null &&
        version == null &&
        status != null &&
        vehicle != null) {
      version = await _shell.version();
      if (!mounted) return;
    }
    setState(() {
      if (version != null) _version = version;
      _silent = status == null || vehicle == null;
      if (status != null && !looksLikeShellError(status)) {
        _status = parseTimeStatus(status);
      }
      if (vehicle != null) {
        _timezone = vehicle['timezone'] ?? '';
        _region = vehicle['timezone_region'] ?? '';
      }
      _loading = false;
    });
  }

  int? get _idfMajor => idfMajorFromVersion(_version);

  Future<void> _pickZone() async {
    final l10n = AppLocalizations.of(context)!;
    final idf = _idfMajor;
    final phoneRule = posixTimeZoneForLocal(null, (idf ?? 0) >= 5);
    final chosen = await showTimeZonePicker(
      context,
      selected: _region.isEmpty ? null : _region,
      phoneTimezone: phoneRule,
      idfMajor: idf,
    );
    if (chosen == null || !mounted) return;

    final String rule;
    final String region;
    if (chosen.isEmpty) {
      rule = phoneRule;
      // Preselect the phone's zone if the table knows its rule; the country
      // breaks ties, as half of Europe shares one.
      region = timeZoneRegionForPosix(posixTimeZoneForLocal(),
                  country: WidgetsBinding
                      .instance.platformDispatcher.locale.countryCode)
              ?.name ??
          '';
    } else {
      final entry = timeZoneRegionNamed(chosen);
      if (entry == null) return;
      rule = entry.posixFor(idf);
      region = entry.name;
    }

    setState(() => _busy = true);
    // The rule first, since it sets the local time; the name is only a label
    // for the firmware's web UI. A failed rule fails the write, a failed label
    // is only a warning.
    final ruleWrite = await _shell.configSet('vehicle', 'timezone', rule);
    ModuleWrite? label;
    if (ruleWrite.ok) {
      label = await _shell.configSet('vehicle', 'timezone_region', region);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ruleWrite.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ruleWrite.silent
            ? l10n.moduleForm_noAnswer
            : l10n.moduleForm_rejected(ruleWrite.output)),
        backgroundColor: AppColors.danger,
      ));
      return;
    }
    if (label != null && !label.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(l10n.moduleTime_regionLabelFailed(
            label.silent ? l10n.moduleForm_noAnswer : label.output)),
        backgroundColor: AppColors.warning,
      ));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final enabled = connected && !_busy;
    final status = _status;
    final mono = theme.textTheme.bodySmall
        ?.copyWith(color: AppColors.textTertiary, fontFamily: 'RobotoMono');

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.moduleTime_title),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: withBottomSystemInset(context, const EdgeInsets.all(8)),
                children: [
                  if (!connected)
                    _note(theme, l10n.firmware_notConnected, AppColors.warning),
                  if (_silent)
                    _note(theme, l10n.moduleForm_silent, AppColors.danger),
                  _card(theme, l10n.moduleTime_sectionClock, [
                    if (status == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Text('—', style: theme.textTheme.bodyMedium),
                      )
                    else ...[
                      _row(theme, l10n.moduleTime_local, status.local.isEmpty ? '—' : status.local),
                      _row(theme, l10n.moduleTime_utc, status.utc.isEmpty ? '—' : status.utc),
                      _row(
                        theme,
                        l10n.moduleTime_provider,
                        status.provider == 'None' || status.provider.isEmpty
                            ? l10n.moduleTime_noProvider
                            : status.provider,
                      ),
                      if (status.provider == 'None' || status.provider.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                          child: Text(l10n.moduleTime_noProviderHelp,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: AppColors.warning)),
                        ),
                    ],
                  ]),
                  _card(theme, l10n.moduleTime_sectionZone, [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Text(l10n.moduleTime_zoneIntro,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppColors.textSecondary)),
                    ),
                    ListTile(
                      dense: true,
                      enabled: enabled,
                      title: Text(_region.isNotEmpty
                          ? _region
                          : _timezone.isEmpty
                              ? l10n.moduleTime_zoneUnset
                              : l10n.moduleTime_zoneRuleOnly),
                      subtitle: Text(
                        _timezone.isEmpty ? 'UTC0' : _timezone,
                        style: mono,
                      ),
                      trailing: const Icon(Icons.edit_outlined, size: 18),
                      onTap: enabled ? _pickZone : null,
                    ),
                    if (status != null &&
                        status.timeZone != 'Not defined' &&
                        status.timeZone.isNotEmpty &&
                        status.timeZone != _timezone)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Text(l10n.moduleTime_zonePending(status.timeZone),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: AppColors.info)),
                      ),
                  ]),
                ],
              ),
            ),
    );
  }

  Widget _note(ThemeData theme, String text, Color color) => Container(
        margin: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
          ],
        ),
      );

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
}
