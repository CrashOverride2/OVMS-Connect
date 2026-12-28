import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// The headline figures of `boot status`.
class ModuleBootStatus {
  const ModuleBootStatus({
    required this.uptime,
    required this.resetCount,
    required this.bootReason,
    required this.resetReason,
    required this.crashes,
    required this.earlyCrashes,
    required this.raw,
  });

  final Duration? uptime;
  final int? resetCount;
  final String? bootReason;
  final String? resetReason;
  final int? crashes;
  final int? earlyCrashes;
  final String raw;
}

ModuleBootStatus parseBootStatus(String output) {
  String? after(String label) {
    for (final line in const LineSplitter().convert(output)) {
      final t = line.trim();
      if (t.startsWith(label)) return t.substring(label.length).trim();
    }
    return null;
  }

  final uptimeMatch = RegExp(r'Last boot was (\d+) second').firstMatch(output);
  final resetMatch = RegExp(r'reset #(\d+)').firstMatch(output);
  final crashMatch =
      RegExp(r'Crash counters: (\d+) total, (\d+) early').firstMatch(output);
  return ModuleBootStatus(
    uptime: uptimeMatch == null
        ? null
        : Duration(seconds: int.parse(uptimeMatch.group(1)!)),
    resetCount: resetMatch == null ? null : int.parse(resetMatch.group(1)!),
    bootReason: after('Detected boot reason:'),
    resetReason: after('Reset reason:'),
    crashes: crashMatch == null ? null : int.parse(crashMatch.group(1)!),
    earlyCrashes: crashMatch == null ? null : int.parse(crashMatch.group(2)!),
    raw: output.trim(),
  );
}

/// One diagnostic command and its related actions.
class _Probe {
  const _Probe(this.command, this.title,
      {this.actions = const [], this.folded = false});
  final String command;
  final String Function(AppLocalizations) title;
  final List<_Action> actions;

  /// Collapsed by default: `module summary` runs to 150 lines and repeats the
  /// wifi and modem status.
  final bool folded;
}

class _Action {
  const _Action(this.command, this.label, {this.confirm});
  final String command;
  final String Function(AppLocalizations) label;

  /// Confirmation text, for an action that takes the module down.
  final String Function(AppLocalizations)? confirm;
}

String _bootTitle(AppLocalizations l) => l.moduleDiag_boot;
String _summaryTitle(AppLocalizations l) => l.moduleDiag_summary;
String _networkTitle(AppLocalizations l) => l.moduleDiag_network;
String _cellularTitle(AppLocalizations l) => l.moduleDiag_cellular;
String _sdTitle(AppLocalizations l) => l.moduleDiag_sd;
String _restart(AppLocalizations l) => l.firmware_rebootNow;
String _restartConfirm(AppLocalizations l) => l.firmware_rebootConfirmBody;
String _bootClear(AppLocalizations l) => l.moduleDiag_bootClear;
String _sdMount(AppLocalizations l) => l.moduleDiag_sdMount;
String _sdUnmount(AppLocalizations l) => l.moduleDiag_sdUnmount;

/// The probes, in display order. Output is shown as printed, since users are
/// asked to paste it into support threads.
const List<_Probe> _probes = [
  _Probe('boot status', _bootTitle, actions: [
    _Action('module reset', _restart, confirm: _restartConfirm),
    _Action('boot clear', _bootClear),
  ]),
  _Probe('module summary', _summaryTitle, folded: true),
  _Probe('network status', _networkTitle),
  _Probe('cellular status', _cellularTitle),
  _Probe('sd status', _sdTitle, actions: [
    _Action('sd mount', _sdMount),
    _Action('sd unmount', _sdUnmount),
  ]),
];

/// The module's own diagnostics: boots and crashes, memory and storage,
/// network, modem, SD card, each with its few actions. Raw output below the
/// headline figures of `boot status`; otherwise read-only.
class ModuleDiagnosticsScreen extends StatefulWidget {
  const ModuleDiagnosticsScreen({super.key, @visibleForTesting this.shell});

  final ModuleShell? shell;

  @override
  State<ModuleDiagnosticsScreen> createState() =>
      _ModuleDiagnosticsScreenState();
}

class _ModuleDiagnosticsScreenState extends State<ModuleDiagnosticsScreen> {
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());

  /// Command to output; absent while loading, empty when the module was silent.
  final Map<String, String> _outputs = {};
  bool _loading = true;
  bool _silent = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Runs the probes one after the other, since parallel ones would queue on a
  /// V2 link and crowd a modem. The first unanswered one ends the round: the
  /// others would only time out too.
  Future<void> _load() async {
    setState(() {
      _loading = _outputs.isEmpty;
      _silent = false;
    });
    for (final probe in _probes) {
      final output = await _shell.run(probe.command);
      if (!mounted) return;
      if (output == null) {
        setState(() {
          _silent = true;
          _loading = false;
        });
        return;
      }
      setState(() => _outputs[probe.command] = _shown(output));
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// The module's text with the SIM PIN masked, which `cellular status` and
  /// `module summary` spell out while it is wrong.
  static String _shown(String output) => maskModemPin(output.trim());

  Future<void> _act(_Probe probe, _Action action) async {
    final l10n = AppLocalizations.of(context)!;
    if (action.confirm != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(action.label(l10n)),
          content: Text(action.confirm!(l10n)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.common_cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action.label(l10n)),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _busy = true);
    final result =
        await _shell.exec(action.command, timeout: const Duration(seconds: 8));
    if (!mounted) return;
    setState(() => _busy = false);
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    if (result.ok ||
        (result.maybeDone && action.command == 'module reset')) {
      messenger.showSnackBar(SnackBar(
        content: Text(action.command == 'module reset'
            ? l10n.firmware_rebootSent
            : result.output.isEmpty
                ? l10n.moduleDiag_done
                : result.output),
        backgroundColor: AppColors.info,
      ));
      if (action.command != 'module reset') {
        final output = await _shell.run(probe.command);
        if (!mounted) return;
        setState(() => _outputs[probe.command] =
            output == null ? '' : _shown(output));
      }
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(result.silent
            ? l10n.moduleForm_noAnswer
            : l10n.moduleForm_rejected(result.output)),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  String _uptime(AppLocalizations l10n, Duration d) {
    final days = d.inDays;
    final hours = d.inHours % 24;
    final minutes = d.inMinutes % 60;
    if (days > 0) return l10n.moduleDiag_uptimeDays(days, hours);
    if (hours > 0) return l10n.moduleDiag_uptimeHours(hours, minutes);
    return l10n.moduleDiag_uptimeMinutes(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final enabled = connected && !_busy;
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'RobotoMono');

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.moduleDiag_title),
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
                padding:
                    withBottomSystemInset(context, const EdgeInsets.all(8)),
                children: [
                  if (!connected)
                    _note(theme, l10n.firmware_notConnected, AppColors.warning),
                  if (_silent)
                    _note(theme, l10n.moduleForm_silent, AppColors.danger),
                  // Hide probes this build answers with "Unrecognised command"
                  // (no `module summary` upstream, no modem on a wifi-only
                  // board): their buttons would do nothing.
                  for (final probe in _probes)
                    if (!_unsupported(probe))
                      Card(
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
                                padding:
                                    const EdgeInsets.fromLTRB(16, 8, 16, 4),
                                child: Text(probe.title(l10n),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                        color: AppColors.accentPrimary)),
                              ),
                              if (probe.command == 'boot status')
                                ..._bootRows(
                                    l10n, theme, _outputs[probe.command]),
                              _outputBlock(l10n, theme, mono, probe),
                              if (probe.actions.isNotEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 4, 16, 4),
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final action in probe.actions)
                                        OutlinedButton(
                                          onPressed: enabled
                                              ? () => _act(probe, action)
                                              : null,
                                          child: Text(action.label(l10n)),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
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

  bool _unsupported(_Probe probe) {
    final output = _outputs[probe.command];
    return output != null &&
        output.isNotEmpty &&
        output.trimLeft().startsWith('Unrecognised command');
  }

  List<Widget> _bootRows(
      AppLocalizations l10n, ThemeData theme, String? output) {
    if (output == null || output.isEmpty) return const [];
    final boot = parseBootStatus(output);
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
          child: Row(
            children: [
              SizedBox(
                width: 120,
                child: Text(label,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: AppColors.textSecondary)),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
            ],
          ),
        );
    return [
      if (boot.uptime != null)
        row(l10n.moduleDiag_uptime, _uptime(l10n, boot.uptime!)),
      if (boot.resetCount != null)
        row(l10n.moduleDiag_resets, '${boot.resetCount}'),
      if (boot.crashes != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
          child: Row(
            children: [
              SizedBox(
                width: 120,
                child: Text(l10n.moduleDiag_crashes,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: AppColors.textSecondary)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.moduleDiag_crashCount(
                      boot.crashes!, boot.earlyCrashes ?? 0),
                  style: theme.textTheme.bodyMedium?.copyWith(
                      color: boot.crashes! > 0 ? AppColors.warning : null),
                ),
              ),
            ],
          ),
        ),
      if (boot.bootReason != null)
        row(l10n.moduleDiag_bootReason, boot.bootReason!),
      if (boot.resetReason != null)
        row(l10n.moduleDiag_resetReason, boot.resetReason!),
    ];
  }

  Widget _outputBlock(
      AppLocalizations l10n, ThemeData theme, TextStyle? mono, _Probe probe) {
    final output = _outputs[probe.command];
    if (output == null || output.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Text(l10n.moduleWifi_statusUnknown,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: AppColors.textTertiary)),
      );
    }
    // `boot status` has its figures above, so its raw output is folded.
    final folded = probe.command == 'boot status' || probe.folded;
    if (!folded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: SelectableText(output, style: mono),
      );
    }
    return ExpansionTile(
      title: Text(l10n.moduleWifi_details, style: theme.textTheme.bodyMedium),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [SelectableText(output, style: mono)],
    );
  }
}
