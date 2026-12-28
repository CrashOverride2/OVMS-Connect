import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// A localised string as a tear-off, so a table of settings can be `const`.
typedef ModuleText = String Function(AppLocalizations l10n);

/// How one module setting is edited.
enum ModuleSettingKind {
  /// Free text.
  text,

  /// Write-only: the firmware never prints the parameter back, so the tile shows
  /// nothing and the dialog starts empty.
  secret,

  /// `yes`/`no`, as a switch.
  toggle,

  /// A whole number, checked against [ModuleSetting.min]/[ModuleSetting.max].
  integer,

  /// A number with decimals, checked the same way.
  decimal,

  /// One of [ModuleSetting.choices], or one listed at run time through
  /// [ModuleSetting.loadChoices].
  choice,
}

/// One option of a [ModuleSettingKind.choice] setting.
class ModuleChoice {
  const ModuleChoice(this.value, this.label);

  /// The value written to the module.
  final String value;

  /// The displayed name.
  final ModuleText label;
}

/// One entry of a module settings form: a `config` instance and how to show and
/// edit it. A table row; reading, rendering, validating and writing live in
/// `ModuleSettingsForm`.
///
/// Defaults are taken from the firmware source and shown, never written: an absent
/// instance *is* the default, and storing it would pin a value a later firmware
/// may change.
class ModuleSetting {
  const ModuleSetting({
    required this.param,
    required this.key,
    required this.kind,
    required this.title,
    this.help,
    this.defaultValue = '',
    this.min,
    this.max,
    this.unit,
    this.choices,
    this.loadChoices,
    this.needsRestart = false,
    this.storeDefault = false,
    this.validate,
    this.normalize,
    this.crossCheck,
    this.readValue,
    this.writeValue,
    this.afterWrite,
    this.only,
  });

  /// The `config` parameter, e.g. `auto`.
  final String param;

  /// The instance, e.g. `server.v3`.
  final String key;
  final ModuleSettingKind kind;
  final ModuleText title;

  /// One or two sentences on what the setting does and when it matters.
  final ModuleText? help;

  /// The firmware's value when the instance is absent, in the module's spelling
  /// (`yes`, `12.6`, `ap`). Empty when there is none.
  final String defaultValue;

  /// Bounds for the numeric kinds, in the value's own unit.
  final num? min;
  final num? max;

  /// Shown after the value: `V`, `s`, `%`, `dBm`.
  final String? unit;

  /// The fixed options of a [ModuleSettingKind.choice].
  final List<ModuleChoice>? choices;

  /// Options only the module knows: the vehicle types of this build, its wifi
  /// networks.
  final Future<List<ModuleChoice>> Function(ModuleShell shell)? loadChoices;

  /// Whether a change takes effect only after a restart, which the form offers.
  final bool needsRestart;

  /// Whether going back to the default *stores* it instead of removing the
  /// instance, for settings the firmware applies only when stored. Removing them
  /// keeps the old value in force until the next boot: `ReadConfig` skips an empty
  /// `log level`, and `OvmsServerV3::ConfigChanged` reads its intervals with
  /// `GetValueInt(key, <current value>)` on both firmware lines. The tile still
  /// shows *Default (…)* while the instance is absent.
  final bool storeDefault;

  /// Checks the typed value beyond the numeric bounds, e.g. a path that must be on
  /// one of two file systems. Returns the problem to show, or null. Never called
  /// with an empty value, which clears the instance.
  final String? Function(AppLocalizations l10n, String value)? validate;

  /// Rewrites the typed value before it is compared and written, e.g. for a list
  /// the firmware splits on exactly one separator, where a doubled space would
  /// become an empty entry.
  final String Function(String value)? normalize;

  /// Checks the typed value against the other instances the form has read, for
  /// settings the firmware uses as a pair without checking their order (bad and
  /// good signal level, a hysteresis). Returns the problem to show, or null.
  final String? Function(AppLocalizations l10n, String value,
      Map<String, Map<String, String>> values)? crossCheck;

  /// Reads the value from the loaded instances of [param] when it is not one stored
  /// key. Defaults to the instance named [key].
  final String Function(Map<String, String> instances)? readValue;

  /// Writes a setting that is really several keys. Defaults to
  /// `config set param key value`.
  final Future<ModuleWrite> Function(ModuleShell shell, String value)?
      writeValue;

  /// Runs after a successful write: a command that applies the value without a
  /// restart (`vehicle module <type>`), or a second key that must move with this
  /// one (the PIN's lock-out flag).
  ///
  /// If it fails or stays silent, the form reports the whole write as failed: the
  /// value is stored but the module does not act on it.
  final Future<ModuleWrite> Function(ModuleShell shell, String value)?
      afterWrite;

  /// The firmware line this setting exists on, or null for both. Where the lines
  /// disagree on default or bounds, the table has one tagged entry per line.
  final ModuleFirmware? only;

  bool availableOn(ModuleFirmware firmware) => only == null || only == firmware;

  /// The stored value, or empty when the instance is absent.
  String valueIn(Map<String, String> instances) =>
      readValue?.call(instances) ?? instances[key] ?? '';

  bool get isNumeric =>
      kind == ModuleSettingKind.integer || kind == ModuleSettingKind.decimal;
}

/// A titled group of settings, one card on the form.
class ModuleSettingSection {
  const ModuleSettingSection({
    required this.title,
    required this.settings,
    this.intro,
    this.visibleWhen,
  });

  final ModuleText title;

  /// An optional note above the settings, e.g. what "auto init" means or that a
  /// change costs data.
  final ModuleText? intro;
  final List<ModuleSetting> settings;

  /// Whether the card is shown, given the instances the form has read; null is
  /// always. For groups the firmware offers only on some modules (TPMS sensor
  /// mapping: two vehicle types). The section's parameters are read either way, so
  /// the card appears as soon as another write makes it apply.
  final bool Function(Map<String, Map<String, String>> values)? visibleWhen;

  bool isVisibleIn(Map<String, Map<String, String>> values) =>
      visibleWhen?.call(values) ?? true;

  /// The settings of this section that exist on [firmware].
  List<ModuleSetting> settingsOn(ModuleFirmware firmware) =>
      [for (final s in settings) if (s.availableOn(firmware)) s];
}

/// The `config` parameters a list of sections reads, each once.
Set<String> moduleParamsOf(List<ModuleSettingSection> sections) => {
      for (final section in sections)
        for (final setting in section.settings) setting.param,
    };

/// `param.key` of instances holding a secret in a parameter the firmware lets
/// anyone *read*: `config list modem` prints the SIM PIN and APN password in clear
/// and cannot list one instance alone. Every form must drop these from what it
/// keeps, whichever page reads the parameter.
const Set<String> kReadableModuleSecrets = {
  'modem.pincode',
  'modem.apn.password',
};

/// The firmware's yes/no choice, for a [ModuleSettingKind.toggle].
const String moduleYes = 'yes';
const String moduleNo = 'no';
