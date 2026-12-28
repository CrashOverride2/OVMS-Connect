import 'package:flutter/widgets.dart';
import 'package:ovms_connect/core/models/ovms_known_params.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// The catalog rows of [param] the generic editor may offer for writing on
/// [firmware]: pass [ModuleLineResolution.confirmedLine], never the metric's
/// provisional line.
///
/// Null yields only rows that are the same on both lines, since any other row
/// would prefill one line's default as the value to write.
List<OvmsParamInstance> knownInstancesOn(
        OvmsKnownParam param, ModuleFirmware? firmware) =>
    firmware != null
        ? param.instancesOn(firmware)
        : [
            for (final i in param.knownInstances)
              if (i.only == null) i
          ];

/// The catalog row describing [key] of [paramName] on [firmware], see
/// [OvmsKnownParams.instanceFor]. With the line unknown, only a key with a
/// single row is described; a key with a row per line would be ambiguous.
OvmsParamInstance? knownInstanceOn(
    String paramName, String key, ModuleFirmware? firmware) {
  if (firmware != null) {
    return OvmsKnownParams.instanceFor(paramName, key, firmware: firmware);
  }
  final rows = OvmsKnownParams.forName(paramName)
          ?.knownInstances
          .where((i) => i.key == key)
          .toList() ??
      const <OvmsParamInstance>[];
  return rows.length == 1 ? rows.single : null;
}

/// Whether [param] has rows an unknown line withholds.
bool hasPerLineRows(OvmsKnownParam param) =>
    param.knownInstances.any((i) => i.only != null);

/// A note that the module's firmware line never reads this stored key; null
/// when [line] reads it or is unknown. Needed because
/// [OvmsKnownParams.instanceFor] falls back to the other line's description.
String? configFirmwareNote(
    OvmsParamInstance? known, ModuleFirmware? line, AppLocalizations l10n) {
  return switch (line == null ? null : known?.readOnlyBy(line)) {
    ModuleFirmware.original => l10n.ovmsConfig_ignoredOriginalOnly,
    ModuleFirmware.fork => l10n.ovmsConfig_ignoredForkOnly,
    null => null,
  };
}

/// The firmware line for the two screens of the generic configuration editor.
///
/// It is the module's own answer on this page ([ModuleShell.firmware]), never
/// the `m/version` metric, which may be cached from before a reflash.
/// Display uses [moduleLine], which survives a re-ask. Everything that writes
/// by line uses [confirmedLine], [lineForWrite] or [confirmedModuleLine]; null
/// offers only what is the same on both lines. [resolveModuleLine] joins an
/// ask that is already out.
mixin ModuleLineResolution<T extends StatefulWidget> on State<T> {
  ModuleFirmware? moduleLine;
  bool _lineConfirmed = false;
  bool _unanswered = false;
  Future<ModuleFirmware?>? _lineAsk;

  /// True while a write waits for the ask in flight; the screen disables its
  /// write controls.
  bool awaitingModuleLine = false;

  /// The line stated on the latest ask; null while that ask is out or when the
  /// module did not say.
  ModuleFirmware? get confirmedLine => _lineConfirmed ? moduleLine : null;

  /// The latest ask went unanswered. Stays true through a re-ask until a new
  /// answer is in.
  bool get moduleLineUnanswered => _unanswered;

  void resolveModuleLine(OvmsDataProvider provider) {
    if (_lineAsk != null) return;
    // The module may have been reflashed: keep showing the last answer, but
    // let it confirm nothing until the new one is in.
    _lineConfirmed = false;
    // Set before the ask can complete: completion is always asynchronous, so
    // even an immediate failure cannot clear the marker first.
    final ask = _askModuleLine(provider);
    _lineAsk = ask;
    ask.then(_lineAnswered);
  }

  Future<ModuleFirmware?> _askModuleLine(OvmsDataProvider provider) async {
    try {
      final shell = moduleLineShell(provider);
      return await shell.firmware() ?? await shell.firmware();
    } catch (e) {
      appLog('ModuleLineResolution: asking the firmware line failed: $e');
      return null;
    }
  }

  void _lineAnswered(ModuleFirmware? line) {
    _lineAsk = null;
    _lineConfirmed = line != null;
    _unanswered = line == null;
    if (mounted) {
      setState(() => moduleLine = line);
    } else {
      moduleLine = line;
    }
  }

  /// The shell the line is asked over; overridden in tests.
  ModuleShell moduleLineShell(OvmsDataProvider provider) =>
      ModuleShell(provider);

  /// The confirmed line, waiting for an ask in flight; null when the module did
  /// not say. State is already updated when this completes.
  Future<ModuleFirmware?> confirmedModuleLine() async {
    final pending = _lineAsk;
    if (pending == null) return confirmedLine;
    // [_lineAnswered] registered on this future first, so it has already run.
    await pending;
    return confirmedLine;
  }

  /// [confirmedModuleLine] for a user's write, one at a time, with
  /// [awaitingModuleLine] raised meanwhile. `proceed` is false when another
  /// write is waiting or the page is gone.
  Future<({bool proceed, ModuleFirmware? line})> lineForWrite() async {
    if (awaitingModuleLine) return (proceed: false, line: null);
    if (_lineAsk == null) return (proceed: true, line: confirmedLine);
    setState(() => awaitingModuleLine = true);
    final line = await confirmedModuleLine();
    if (!mounted) {
      awaitingModuleLine = false;
      return (proceed: false, line: line);
    }
    setState(() => awaitingModuleLine = false);
    return (proceed: true, line: line);
  }
}
