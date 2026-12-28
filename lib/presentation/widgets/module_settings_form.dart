import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/models/module_setting.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';

/// Renders a list of [ModuleSettingSection]s against a live module: reads
/// `config list`, shows tiles, edits them, writes `config set`. Shared by every
/// screen under *Module configuration*.
///
///  * **Loading:** each parameter is read once; a module that answers nothing
///    is reported as silent, not as an empty configuration.
///  * **Defaults:** an absent instance shows as *Default (value)*, and clearing
///    a field removes the instance ([ModuleShell.configSet]). A
///    [ModuleSetting.storeDefault] setting writes its default instead, because
///    the firmware only applies it while stored.
///  * **Secrets are never kept:** a secret in a reply (this page's, or one of
///    [kReadableModuleSecrets]) is dropped on arrival.
///  * **The firmware line is asked, never guessed.** Without an answer the
///    settings that differ by line are withheld: an emptied `storeDefault`
///    field would otherwise write the other line's default.
///  * **Validation** happens in the dialog, before the round trip.
///  * **Restart:** changing a [ModuleSetting.needsRestart] setting puts up a
///    banner, because the firmware reads those only at boot.
///  * **Hint:** [FeatureHint.moduleSettings] is shown on whichever form opens
///    first. A screen with a hint of its own passes [showHint] false, or two
///    overlays go up together.
///
/// Use a [GlobalKey] of [ModuleSettingsFormState] to call
/// [ModuleSettingsFormState.reload] from an app-bar button.
class ModuleSettingsForm extends StatefulWidget {
  const ModuleSettingsForm({
    super.key,
    required this.shell,
    required this.sections,
    this.header = const [],
    this.headerBuilder,
    this.footer = const [],
    this.footerBuilder,
    this.onWritten,
    this.showHint = true,
    this.firmware,
    this.onVersion,
  });

  final ModuleShell shell;
  final List<ModuleSettingSection> sections;

  /// Whether the form may put up [FeatureHint.moduleSettings] itself.
  final bool showHint;

  /// The firmware line the module runs, which decides the settings and defaults
  /// shown ([ModuleSetting.only]). Null asks the module ([ModuleShell.version])
  /// with every load, if a setting differs by line or [onVersion] is set.
  final ModuleFirmware? firmware;

  /// Called with `m.version` once the module answered, before the load that
  /// asked is shown; for a table that depends on more than the line (the
  /// ESP-IDF major). Never called with a guess.
  final void Function(String version)? onVersion;

  /// Widgets above the sections, e.g. a screen's status card.
  final List<Widget> header;

  /// Like [header], but built with the instances the form holds now, so it
  /// follows the form's own writes.
  final List<Widget> Function(
      BuildContext context, Map<String, Map<String, String>> values)? headerBuilder;

  /// Widgets below the sections.
  final List<Widget> footer;

  /// Like [headerBuilder], below the sections; for a card that edits instances
  /// the sections read but do not name (the per-component log levels).
  final List<Widget> Function(
      BuildContext context, Map<String, Map<String, String>> values)? footerBuilder;

  /// Called after a write went through, including [ModuleSetting.afterWrite] and
  /// any reload, for a header showing module state the write changes. Not called
  /// for a refused write; called when only the [ModuleSetting.afterWrite]
  /// failed, since the value is stored.
  final void Function(ModuleSetting setting, String value)? onWritten;

  @override
  State<ModuleSettingsForm> createState() => ModuleSettingsFormState();
}

class ModuleSettingsFormState extends State<ModuleSettingsForm> {
  /// `param → (key → value)` as the module reported them.
  Map<String, Map<String, String>> _values = {};
  bool _loading = true;
  bool _silent = false;
  bool _busy = false;

  /// Settings changed here that the firmware only reads at boot.
  final Set<String> _restartPending = {};

  /// Module-loaded choices, once asked for, so a tile shows the name
  /// (`Renault Zoe Ph2 (RZ2)`) instead of the stored code.
  final Map<String, List<ModuleChoice>> _loadedChoices = {};

  /// The module's last answer to which firmware line it runs. Decides which
  /// default an emptied `storeDefault` setting writes (keepalive 1740 s on the
  /// original, 120 s on a fork). Stays on screen during a re-ask; writes go by
  /// [_confirmedLine].
  ModuleFirmware? _resolvedFirmware;

  /// The line confirmed by the newest load's ask; cleared when such a load
  /// starts, as the module may have been reflashed with the page open. Until
  /// then a setting that differs by line is shown but not editable.
  ModuleFirmware? _confirmedLine;

  /// The module answered the reads but, asked twice, not its line. Settings
  /// that differ by line are withheld ([_settingsOf]) and the page says why;
  /// the next reload asks again.
  bool _lineUnknown = false;

  ModuleFirmware? get _line => widget.firmware ?? _resolvedFirmware;

  /// Whether [setting] may be written now: always when it is the same on both
  /// lines, otherwise only on the confirmed (or handed-over) line.
  bool _writableByLine(ModuleSetting setting) =>
      setting.only == null ||
      setting.only == (widget.firmware ?? _confirmedLine);

  /// `param.key` of every secret on the page and of every secret the firmware
  /// prints in a readable parameter, shown or not.
  Set<String> get _secretKeys => {
        ...kReadableModuleSecrets,
        for (final section in widget.sections)
          for (final s in section.settings)
            if (s.kind == ModuleSettingKind.secret) '${s.param}.${s.key}',
      };

  /// Whether anything on this page depends on the line.
  bool get _needsLine =>
      widget.firmware == null &&
      (widget.onVersion != null ||
          widget.sections.any((s) => s.settings.any((x) => x.only != null)));

  /// The settings of [section] for the module's line; while it is unknown, only
  /// those the same on both. The tables carry one row per line for a key whose
  /// default or bounds differ.
  List<ModuleSetting> _settingsOf(ModuleSettingSection section) {
    final line = _line;
    if (line != null) return section.settingsOn(line);
    return [for (final s in section.settings) if (s.only == null) s];
  }

  /// A section is shown when it applies to this module and has a setting that
  /// exists on its firmware.
  bool _shows(ModuleSettingSection section) =>
      section.isVisibleIn(_values) && _settingsOf(section).isNotEmpty;

  /// The instances read so far, for a screen's own code after [reload]; headers
  /// get them through [ModuleSettingsForm.headerBuilder].
  Map<String, Map<String, String>> get values => _values;

  /// The one-off hint and its target tile, decided once after the first load
  /// that got an answer.
  bool _showHint = false;
  bool _hintDecided = false;
  ModuleSetting? _hintSetting;
  final GlobalKey _hintKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// Reloads when a screen hands over sections with other parameters: an unread
  /// one would show *Default* over whatever is stored. New section objects with
  /// the same parameters do not reload.
  @override
  void didUpdateWidget(ModuleSettingsForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!setEquals(moduleParamsOf(oldWidget.sections),
        moduleParamsOf(widget.sections))) {
      reload();
    }
  }

  /// Advances with every [reload]; only the newest may write what it read.
  int _generation = 0;

  /// Advances with every successful write; [_writtenAt] holds the serial of
  /// each parameter's last one. A reload that read a parameter before a write
  /// landed keeps the written instances.
  int _writeSerial = 0;
  final Map<String, int> _writtenAt = {};

  /// Reads every parameter of the sections again.
  ///
  /// Reloads can overlap, and one that waited out its reply window can finish
  /// after a newer one. Each takes a generation and drops its result once a
  /// newer one has started, or stale data would replace fresh.
  Future<void> reload() async {
    final generation = ++_generation;
    final writesAtStart = _writeSerial;
    bool stale() => !mounted || generation != _generation;
    // Asked on every load: after a reflash with the page open, writes would
    // otherwise use the previous line's defaults.
    final asking = _needsLine;
    setState(() {
      _loading = _values.isEmpty;
      _silent = false;
      if (asking) _confirmedLine = null;
    });
    // Alongside the reads, so a silent module costs one reply window, not two.
    final versionAsked = asking ? widget.shell.version() : null;
    final loaded = <String, Map<String, String>>{};
    final secrets = _secretKeys;
    var silent = false;
    for (final param in moduleParamsOf(widget.sections)) {
      final instances = await widget.shell.configList(param);
      if (stale()) return;
      if (instances == null) {
        silent = true;
        break;
      }
      // Secrets are never shown or compared (see [_editText]), so they are not
      // kept. `config list modem` prints the PIN and APN password, as the
      // firmware cannot list one instance. A copy: the map is the reader's.
      loaded[param] = {...instances}
        ..removeWhere((key, _) => secrets.contains('$param.$key'));
    }
    var version = await versionAsked;
    if (stale()) return;
    // One lost reply is ordinary, and the reads went through: ask once more.
    // Do not fall back to the `m/version` metric, which may be cached from
    // before a reflash.
    if (asking && version == null && !silent) {
      version = await widget.shell.version();
      if (stale()) return;
    }
    if (version != null) widget.onVersion?.call(version);
    setState(() {
      if (version != null) {
        _resolvedFirmware = _confirmedLine = moduleFirmwareFromVersion(version);
      } else if (asking && !silent) {
        // Asked twice without answer: the earlier line no longer counts.
        _resolvedFirmware = null;
      }
      if (asking && !silent) _lineUnknown = version == null;
      if (!silent) {
        // Writes made during this load are newer than what it read.
        _writtenAt.forEach((param, serial) {
          final current = _values[param];
          if (serial > writesAtStart && current != null) {
            loaded[param] = current;
          }
        });
        _values = loaded;
      }
      _silent = silent;
      _loading = false;
    });
    if (!silent && widget.showHint && !_hintDecided) await _maybeShowHint();
  }

  /// The tile the hint points at: the first that shows a default, else the
  /// first. Secrets show none, and a switch not in italics.
  ModuleSetting? _hintTarget() {
    ModuleSetting? first;
    for (final section in widget.sections) {
      if (!_shows(section)) continue;
      for (final setting in _settingsOf(section)) {
        if (setting.kind == ModuleSettingKind.secret ||
            setting.kind == ModuleSettingKind.toggle) {
          continue;
        }
        first ??= setting;
        final current = setting.valueIn(_values[setting.param] ?? const {});
        if (current.isEmpty && setting.defaultValue.isNotEmpty) return setting;
      }
    }
    return first;
  }

  /// Recorded as seen when shown, not when dismissed.
  Future<void> _maybeShowHint() async {
    _hintDecided = true;
    final target = _hintTarget();
    if (target == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.moduleSettings)) return;
    setState(() {
      _hintSetting = target;
      _showHint = true;
    });
    await FeatureHintStore.markSeen(prefs, FeatureHint.moduleSettings);
  }

  Future<void> _write(ModuleSetting setting, String value) async {
    final l10n = AppLocalizations.of(context)!;
    // Checked again after the dialog: a reload may have started while it was
    // open, or the link dropped back to V2.
    if (!_writableByLine(setting)) {
      _say(l10n.moduleForm_firmwareUnknown, AppColors.warning);
      return;
    }
    if (_readOnlyOnV2(setting)) {
      _say(l10n.moduleForm_v2TextReadOnly, AppColors.warning);
      return;
    }
    // The write and its follow-up run to the end even if the page is gone:
    // skipping it leaves the log file open after `file.enable` off, or a
    // corrected SIM PIN behind `modem wrongpincode`. Only UI waits for
    // [mounted].
    final shell = widget.shell;
    setState(() => _busy = true);
    // Whatever fails below, the form must not stay disabled.
    try {
      final result = setting.writeValue != null
          ? await setting.writeValue!(shell, value)
          : await shell.configSet(setting.param, setting.key, value);
      // The value is stored either way, but a failed follow-up means the module
      // is not doing what the tile says, so it is reported as a failure.
      final applied = result.ok && setting.afterWrite != null
          ? await setting.afterWrite!(shell, value)
          : null;
      if (!mounted) return;
      if (!result.ok) {
        _say(_failureText(l10n, result), AppColors.danger);
        // A composite write may have stored some keys before one failed.
        if (setting.writeValue != null) await reload();
        return;
      }
      setState(() {
        _writtenAt[setting.param] = ++_writeSerial;
        // A fresh map: never write into one handed over by a read.
        final instances = _values[setting.param] = {
          ...?_values[setting.param],
        };
        if (setting.writeValue == null &&
            setting.kind != ModuleSettingKind.secret) {
          if (value.isEmpty) {
            instances.remove(setting.key);
          } else {
            instances[setting.key] = value;
          }
        }
        if (setting.needsRestart) {
          _restartPending.add('${setting.param}.${setting.key}');
        }
      });
      if (applied != null && !applied.ok) {
        _say(l10n.moduleForm_followUpFailed(_failureText(l10n, applied)),
            AppColors.danger);
      }
      // A composite write changed keys this form does not know one by one.
      if (setting.writeValue != null) await reload();
      if (!mounted) return;
      widget.onWritten?.call(setting, value);
    } on UnquotableValueException {
      // From a hook that builds a command from a value (module-listed vehicle
      // type).
      if (mounted) _say(l10n.moduleForm_unquotable, AppColors.danger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _failureText(AppLocalizations l10n, ModuleWrite result) =>
      result.silent
          ? l10n.moduleForm_noAnswer
          : result.unquotable
              ? l10n.moduleForm_unquotable
              : l10n.moduleForm_rejected(
                  result.output.isEmpty ? '—' : result.output);

  Future<void> _restart() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.firmware_rebootConfirmTitle),
        content: Text(l10n.firmware_rebootConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.common_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.firmware_rebootNow),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final result = await widget.shell
        .exec('module reset', timeout: const Duration(seconds: 5));
    if (!mounted) return;
    // The module goes down with the answer, so silence is fine; a restart
    // refused or never sent is still owed.
    if (!result.maybeDone) {
      _say(
          result.unsent
              ? l10n.moduleForm_noAnswer
              : l10n.moduleForm_rejected(result.output),
          AppColors.danger);
      return;
    }
    setState(_restartPending.clear);
    _say(l10n.firmware_rebootSent, AppColors.info);
  }

  /// Whether the app is on V2, where `config list` answers pass through the
  /// firmware's `mp_encode`: up to 3.3.006 it turns every `,` into `;`,
  /// irreversibly.
  bool get _onV2 => context.read<OvmsDataProvider>().isV2Mode;

  /// Free text read over V2 may have lost its commas, and editing would write
  /// the mangled copy back, so it is shown but not editable. Other kinds are
  /// unaffected (secrets are never read back).
  bool _readOnlyOnV2(ModuleSetting setting) =>
      setting.kind == ModuleSettingKind.text && _onV2;

  void _say(String message, Color color) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));

  Future<void> _editText(ModuleSetting setting, String current) async {
    final secret = setting.kind == ModuleSettingKind.secret;
    final typed = await showDialog<String>(
      context: context,
      builder: (context) => _TextValueDialog(
        setting: setting,
        initial: secret ? '' : current,
        validate: (l10n, v) => _validate(l10n, setting, v),
        helper: (l10n) => secret
            ? l10n.moduleForm_secretHelper
            : setting.defaultValue.isEmpty
                ? l10n.moduleForm_emptyClears
                : l10n.moduleForm_emptyIsDefault(
                    _shown(l10n, setting, setting.defaultValue)),
      ),
    );
    if (typed == null || !mounted) return;
    final value = setting.normalize?.call(typed) ?? typed;
    // An empty secret means "no change", never "clear".
    if (secret && value.isEmpty) return;
    // A typed secret is always written, never compared (see [reload]). Typing
    // the same PIN again is how a user retries a failed follow-up (clearing
    // `modem wrongpincode`).
    if (secret) {
      await _write(setting, value);
      return;
    }
    // `storeDefault`: write the default instead of removing the instance.
    final effective =
        value.isEmpty && setting.storeDefault && setting.defaultValue.isNotEmpty
            ? setting.defaultValue
            : value;
    if (effective == current) return;
    await _write(setting, effective);
  }

  String? _validate(AppLocalizations l10n, ModuleSetting setting, String v) {
    // Empty means the default, which must also fit beside the other instances:
    // a stored `modem.sq.bad` of -90 is above the -93 an emptied `good` gives.
    if (v.isEmpty) {
      if (setting.defaultValue.isEmpty) return null;
      return setting.crossCheck?.call(l10n, setting.defaultValue, _values);
    }
    // The field's own checks first, for the more specific message.
    switch (setting.kind) {
      // Parsed as the firmware does (`atoi`/`atof`), not as Dart: `0x3C` is 60
      // to `int.tryParse` and 0 to the module.
      case ModuleSettingKind.integer:
        final n = parseFirmwareInt(v);
        // A number, but past the firmware's `int`: report it as too large.
        if (n == null && isFirmwareIntSyntax(v)) {
          return _rangeProblem(l10n, setting, v.startsWith('-'));
        }
        if (n == null) return l10n.moduleForm_notAWholeNumber;
        final range = _checkRange(l10n, setting, n);
        if (range != null) return range;
      case ModuleSettingKind.decimal:
        final n = parseFirmwareDecimal(v);
        if (n == null) return l10n.moduleForm_notANumber;
        final range = _checkRange(l10n, setting, n);
        if (range != null) return range;
      default:
        break;
    }
    final own = setting.validate?.call(l10n, v);
    if (own != null) return own;
    // Then the shell, on what is actually sent: whitespace that
    // [ModuleSetting.normalize] turns into one space (a tab between two DNS
    // servers) is no reason to refuse.
    if (!isShellExpressible(setting.normalize?.call(v) ?? v)) {
      return l10n.moduleForm_unquotable;
    }
    return setting.crossCheck?.call(l10n, v, _values);
  }

  /// The bound broken by a number past the firmware's `int`: the setting's own
  /// where it has one, the `int`'s otherwise.
  String _rangeProblem(
      AppLocalizations l10n, ModuleSetting setting, bool negative) {
    final min = setting.min ?? kFirmwareIntMin;
    final max = setting.max ?? kFirmwareIntMax;
    if (setting.min != null && setting.max != null) {
      return l10n.moduleForm_outOfRange('$min', '$max');
    }
    return negative
        ? l10n.moduleForm_belowMinimum('$min')
        : l10n.moduleForm_aboveMaximum('$max');
  }

  String? _checkRange(AppLocalizations l10n, ModuleSetting setting, num n) {
    final min = setting.min;
    final max = setting.max;
    if (min != null && max != null && (n < min || n > max)) {
      return l10n.moduleForm_outOfRange('$min', '$max');
    }
    if (min != null && n < min) return l10n.moduleForm_belowMinimum('$min');
    if (max != null && n > max) return l10n.moduleForm_aboveMaximum('$max');
    return null;
  }

  Future<void> _editChoice(ModuleSetting setting, String current) async {
    final l10n = AppLocalizations.of(context)!;
    var choices = setting.choices ?? const <ModuleChoice>[];
    if (setting.loadChoices != null) {
      setState(() => _busy = true);
      try {
        choices = await setting.loadChoices!(widget.shell);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      if (!mounted) return;
      setState(() {
        if (choices.isNotEmpty) {
          _loadedChoices['${setting.param}.${setting.key}'] = choices;
        }
      });
      if (choices.isEmpty) {
        _say(l10n.moduleForm_noAnswer, AppColors.danger);
        return;
      }
    }
    // A listed default stands for "no instance": the tile at its default
    // preselects it, and picking it removes the instance, since writing the
    // value would pin it against a later firmware. Except with
    // `ModuleSetting.storeDefault`, where it is written like any other choice.
    final defaultListed = setting.defaultValue.isNotEmpty &&
        choices.any((c) => c.value == setting.defaultValue);
    final hasDefault = !defaultListed;
    // An absent stored-default instance preselects nothing: a radio already on
    // cannot be picked, and picking it is what writes the default.
    final String? selected = current.isEmpty
        ? (setting.storeDefault
            ? null
            : defaultListed
                ? setting.defaultValue
                : current)
        : current;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(setting.title(l10n)),
        children: [
          if (setting.help != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(setting.help!(l10n),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // An option of its own where the table does not list the
                // default as a choice; it clears the instance.
                if (hasDefault)
                  RadioListTile<String>(
                    value: '',
                    title: Text(l10n.moduleForm_defaultOption),
                  ),
                for (final choice in choices)
                  RadioListTile<String>(
                    value: choice.value,
                    title: Text(choice.label(l10n)),
                    subtitle: choice.value == setting.defaultValue
                        ? Text(l10n.moduleForm_defaultMarker)
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (value == null || !mounted) return;
    // Picking the default removes the instance, or writes it for
    // `storeDefault`, whether it is a listed choice or the *Default* option.
    final String effective;
    if (setting.storeDefault) {
      effective = value.isEmpty ? setting.defaultValue : value;
    } else {
      effective = defaultListed && value == setting.defaultValue ? '' : value;
    }
    if (effective == current) return;
    await _write(setting, effective);
  }

  /// The label of a value: a choice's name, or the raw value with its unit.
  String _shown(AppLocalizations l10n, ModuleSetting setting, String value) {
    if (setting.kind == ModuleSettingKind.choice) {
      final choices = setting.choices ??
          _loadedChoices['${setting.param}.${setting.key}'] ??
          const <ModuleChoice>[];
      for (final choice in choices) {
        if (choice.value == value) return choice.label(l10n);
      }
      return value;
    }
    if (setting.kind == ModuleSettingKind.toggle) {
      return configBool(value, fallback: false)
          ? l10n.moduleForm_on
          : l10n.moduleForm_off;
    }
    return setting.unit == null ? value : '$value ${setting.unit}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final onV2 = context.select<OvmsDataProvider, bool>((p) => p.isV2Mode);
    final enabled = connected && !_busy && !_silent;
    final hasText = widget.sections.any((section) =>
        _shows(section) &&
        _settingsOf(section).any((s) => s.kind == ModuleSettingKind.text));

    if (_loading) return const Center(child: CircularProgressIndicator());

    final body = RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: withBottomSystemInset(context, const EdgeInsets.all(8)),
        children: [
          if (!connected)
            _note(theme, l10n.firmware_notConnected, AppColors.warning),
          if (_silent) _note(theme, l10n.moduleForm_silent, AppColors.danger),
          if (_lineUnknown && !_silent)
            _note(theme, l10n.moduleForm_firmwareUnknown, AppColors.warning),
          if (onV2 && hasText)
            _note(theme, l10n.moduleForm_v2TextReadOnly, AppColors.info),
          ...widget.header,
          ...?widget.headerBuilder?.call(context, _values),
          for (final section in widget.sections)
            if (_shows(section)) _sectionCard(l10n, theme, section, enabled),
          if (_restartPending.isNotEmpty)
            Card(
              elevation: theme.cardTheme.elevation,
              shape: theme.cardTheme.shape,
              color: theme.cardTheme.color,
              margin: theme.cardTheme.margin,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    Icon(Icons.restart_alt, color: AppColors.info),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(l10n.moduleForm_restartPending,
                          style: theme.textTheme.bodySmall),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: enabled ? _restart : null,
                      child: Text(l10n.firmware_rebootNow),
                    ),
                  ],
                ),
              ),
            ),
          ...widget.footer,
          ...?widget.footerBuilder?.call(context, _values),
        ],
      ),
    );

    // Always inside this stack, hint or not, so the body keeps its state.
    return Stack(
      fit: StackFit.expand,
      children: [
        body,
        if (_showHint)
          FeatureHintOverlay(
            steps: [
              FeatureHintStep(
                target: _hintKey,
                title: l10n.moduleFormHint_title,
                text: l10n.moduleFormHint_default,
              ),
            ],
            onDismissed: () => setState(() => _showHint = false),
          ),
      ],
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

  Widget _sectionCard(AppLocalizations l10n, ThemeData theme,
      ModuleSettingSection section, bool enabled) {
    final intro = section.intro;
    return Card(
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
              child: Text(section.title(l10n),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(color: AppColors.accentPrimary)),
            ),
            if (intro != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(intro(l10n),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.textSecondary)),
              ),
            for (final setting in _settingsOf(section))
              _tile(l10n, theme, setting, enabled),
          ],
        ),
      ),
    );
  }

  Widget _tile(AppLocalizations l10n, ThemeData theme, ModuleSetting setting,
      bool enabled) {
    final instances = _values[setting.param] ?? const <String, String>{};
    final current = setting.valueIn(instances);
    enabled = enabled && _writableByLine(setting) && !_readOnlyOnV2(setting);
    final restartHint = setting.needsRestart
        ? ' · ${l10n.moduleForm_atRestart}'
        : '';

    final key = identical(setting, _hintSetting) ? _hintKey : null;
    switch (setting.kind) {
      case ModuleSettingKind.toggle:
        final fallback = configBool(setting.defaultValue, fallback: false);
        return SwitchListTile(
          key: key,
          dense: true,
          title: Text(setting.title(l10n)),
          subtitle: setting.help == null && restartHint.isEmpty
              ? null
              : Text('${setting.help?.call(l10n) ?? ''}$restartHint'.trim(),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.textTertiary)),
          value: configBool(current, fallback: fallback),
          onChanged: enabled
              ? (v) => _write(setting, v ? moduleYes : moduleNo)
              : null,
        );
      case ModuleSettingKind.secret:
        return ListTile(
          dense: true,
          enabled: enabled,
          title: Text(setting.title(l10n)),
          subtitle: Text(
            '${l10n.moduleForm_secretValue}$restartHint',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: AppColors.textTertiary),
          ),
          trailing: const Icon(Icons.edit_outlined, size: 18),
          onTap: () => _editText(setting, current),
        );
      case ModuleSettingKind.choice:
      case ModuleSettingKind.text:
      case ModuleSettingKind.integer:
      case ModuleSettingKind.decimal:
        final String shown;
        final bool isDefault = current.isEmpty;
        if (isDefault) {
          shown = setting.defaultValue.isEmpty
              ? l10n.moduleForm_notSet
              : l10n.moduleForm_default(
                  _shown(l10n, setting, setting.defaultValue));
        } else {
          shown = _shown(l10n, setting, current);
        }
        return ListTile(
          key: key,
          dense: true,
          enabled: enabled,
          title: Text(setting.title(l10n)),
          subtitle: Text(
            '$shown$restartHint',
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDefault ? AppColors.textTertiary : AppColors.textSecondary,
              fontStyle: isDefault ? FontStyle.italic : null,
            ),
          ),
          trailing: const Icon(Icons.edit_outlined, size: 18),
          onTap: () => setting.kind == ModuleSettingKind.choice
              ? _editChoice(setting, current)
              : _editText(setting, current),
        );
    }
  }
}

/// A [ModuleSettingsForm] under an app bar, for the table-only pages of
/// *Module configuration*.
class ModuleSettingsScreen extends StatefulWidget {
  const ModuleSettingsScreen({
    super.key,
    required this.title,
    required this.sections,
    this.intro,
    @visibleForTesting this.shell,
  });

  final String title;
  final List<ModuleSettingSection> sections;

  /// A sentence under the app bar on what this page configures.
  final String? intro;

  /// Stands in for the provider-backed shell in tests.
  final ModuleShell? shell;

  @override
  State<ModuleSettingsScreen> createState() => _ModuleSettingsScreenState();
}

class _ModuleSettingsScreenState extends State<ModuleSettingsScreen> {
  final GlobalKey<ModuleSettingsFormState> _form = GlobalKey();
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            icon: const Icon(Icons.refresh),
            onPressed: () => _form.currentState?.reload(),
          ),
        ],
      ),
      body: ModuleSettingsForm(
        key: _form,
        shell: _shell,
        sections: widget.sections,
        header: [
          if (widget.intro != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Text(widget.intro!,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.textSecondary)),
            ),
        ],
      ),
    );
  }
}

/// The edit dialog of a text or numeric setting.
///
/// A widget of its own so the controller is disposed with the dialog's element,
/// after its exit animation; the form rebuilds while the field still fades out.
class _TextValueDialog extends StatefulWidget {
  const _TextValueDialog({
    required this.setting,
    required this.initial,
    required this.validate,
    required this.helper,
  });

  final ModuleSetting setting;
  final String initial;
  final String? Function(AppLocalizations l10n, String value) validate;
  final String Function(AppLocalizations l10n) helper;

  @override
  State<_TextValueDialog> createState() => _TextValueDialogState();
}

class _TextValueDialogState extends State<_TextValueDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    // A secret is taken as typed: leading and trailing spaces count.
    final v = widget.setting.kind == ModuleSettingKind.secret
        ? _controller.text
        : _controller.text.trim();
    final problem = widget.validate(l10n, v);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final setting = widget.setting;
    final secret = setting.kind == ModuleSettingKind.secret;
    return AlertDialog(
      title: Text(setting.title(l10n)),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (setting.help != null) ...[
            Text(setting.help!(l10n),
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            autocorrect: false,
            obscureText: secret,
            keyboardType: setting.isNumeric
                ? const TextInputType.numberWithOptions(
                    decimal: true, signed: true)
                : TextInputType.text,
            decoration: InputDecoration(
              suffixText: setting.unit,
              helperText: widget.helper(l10n),
              helperMaxLines: 3,
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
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
