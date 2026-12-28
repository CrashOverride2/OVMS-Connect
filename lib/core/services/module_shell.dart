import 'dart:convert';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/ovms_command_channel.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/constants.dart';

export 'package:ovms_connect/core/utils/modem_pin.dart' show maskModemPin;

/// The module's configuration store and shell, over any transport
/// ([OvmsDataProvider.sendCommand] handles the envelope). Used by every
/// module-configuration screen.
///
/// Two properties of the firmware's shell are load-bearing:
///  * Arguments can be quoted but not escaped; see [quoteShellArgument].
///  * Failures are an output line, not a status; see [looksLikeShellError].
///
/// Over V2, firmware up to 3.3.006 (or newer with `[server.v2]
/// workaround.legacy_field_enc`) turns every `,` of an answer into `;`, and the
/// app cannot detect that. A screen reading values with commas must say so or
/// stay off V2.
class ModuleShell {
  ModuleShell(OvmsDataProvider this.provider) : _overrideChannel = null;

  /// A shell over an existing channel, for a service that also sends its own
  /// commands, or a test.
  ModuleShell.over(OvmsCommandChannel channel)
      : provider = null,
        _overrideChannel = channel;

  final OvmsDataProvider? provider;
  final OvmsCommandChannel? _overrideChannel;

  late final OvmsCommandChannel _channel = _overrideChannel ??
      OvmsCommandChannel(
        responses: provider!.consoleResponses,
        send: provider!.sendCommand,
        activeVehicleId: () => provider!.activeVehicle?.id,
        bound: true,
        logLabel: 'ModuleShell',
      );

  /// The provider drops a reply after its own 15 s window, so waiting longer is
  /// useless.
  static const Duration defaultTimeout = Duration(seconds: 15);

  /// Runs one command and returns its raw output, or null when the module did
  /// not answer.
  Future<String?> run(String command, {Duration timeout = defaultTimeout}) =>
      _channel.send(command, timeout: timeout);

  /// Runs one command and reads success out of its output.
  Future<ModuleWrite> exec(String command,
      {Duration timeout = defaultTimeout}) async {
    final (:sent, reply: output) =
        await _channel.sendTracked(command, timeout: timeout);
    if (!sent) return const ModuleWrite.unsent();
    if (output == null) return const ModuleWrite.silent();
    return ModuleWrite(!looksLikeShellError(output), output.trim());
  }

  /// The instances of one readable parameter, `key → value`.
  ///
  /// Null when the module did not answer or refused (`ERROR: cannot lock config
  /// store`); never treat that as empty, or stored settings show as defaults.
  /// Empty for a parameter with no instances or unknown to the firmware
  /// (`<param> not found`).
  Future<Map<String, String>?> configList(String param) async {
    final output = await run('config list $param');
    if (output == null) return null;
    // Growable: callers filter and write into the result.
    if (_isUnknownParam(param, output)) return <String, String>{};
    if (looksLikeShellError(output)) {
      appLog('ModuleShell: config list $param refused: ${_firstLine(output)}');
      return null;
    }
    if (!_isListOf(param, output)) return null;
    return parseConfigInstances(output);
  }

  /// The instance *names* of a protected parameter (`wifi.ssid`, `wifi.ap`,
  /// `password`), whose values the firmware never prints.
  Future<List<String>?> configNames(String param) async {
    final output = await run('config list $param');
    if (output == null) return null;
    if (_isUnknownParam(param, output)) return <String>[];
    if (looksLikeShellError(output)) {
      appLog('ModuleShell: config list $param refused: ${_firstLine(output)}');
      return null;
    }
    if (!_isListOf(param, output)) return null;
    return parseConfigNames(output);
  }

  /// `<param> not found`: the firmware does not have the parameter, so nothing
  /// is stored under it.
  static bool _isUnknownParam(String param, String output) =>
      _firstLine(output).trim() == '$param not found';

  /// `config set <param> <key> <value>`, the value quoted.
  ///
  /// An empty value removes the instance instead: `GetParamValue(…, default)`
  /// applies the default only to an *absent* instance, not to an empty string.
  Future<ModuleWrite> configSet(String param, String key, String value) async {
    if (value.isEmpty) return configRm(param, key);
    final String quotedKey, quotedValue;
    try {
      quotedKey = quoteShellArgument(key);
      quotedValue = quoteShellArgument(value);
    } on UnquotableValueException {
      return const ModuleWrite.unquotable();
    }
    return _confirmed(
        await exec('config set $param $quotedKey $quotedValue'),
        (output) => output.contains('Parameter has been set'));
  }

  Future<ModuleWrite> configRm(String param, String key) async {
    final String quotedKey;
    try {
      quotedKey = quoteShellArgument(key);
    } on UnquotableValueException {
      return const ModuleWrite.unquotable();
    }
    // Removing a missing instance is answered with no text at all.
    return _confirmed(await exec('config rm $param $quotedKey'),
        (output) =>
            output.isEmpty ||
            output == kEmptyReplyText ||
            output.contains('has been removed'));
  }

  /// A write counts as done only on the firmware's own words ([says]). V2
  /// matches answers by command number, which all shell commands share, so a
  /// late answer to another command (or app) could be taken for this one's.
  static ModuleWrite _confirmed(
      ModuleWrite write, bool Function(String output) says) {
    if (!write.ok || says(write.output)) return write;
    appLog('ModuleShell: not the answer to a config write: '
        '${redactBody(write.output)}');
    return const ModuleWrite.silent();
  }

  /// Whether [output] answers `config list [param]`: its first line is the
  /// parameter's header. See [_confirmed] for why this is checked.
  static bool _isListOf(String param, String output) {
    if (_firstLine(output).trimLeft().startsWith('$param (')) return true;
    appLog('ModuleShell: not the answer to config list $param: '
        '${redactBody(output)}');
    return false;
  }

  /// `m.version` as the module states it *now*, with firmware line ([firmware])
  /// and ESP-IDF major ([idfMajorFromVersion]).
  ///
  /// Never taken from the `m/version` metric, which may be a cached value from
  /// before a reflash: the line decides which default a
  /// [ModuleSetting.storeDefault] setting writes. For display use
  /// [ModuleVersionOfProvider.moduleVersion].
  ///
  /// Null when the module gave no valid answer; the caller may retry, then must
  /// treat the line as unknown.
  Future<String?> version() async {
    final output = await run('metrics list m.version');
    return output == null ? null : parseMetricsListValue(output, 'm.version');
  }

  /// The firmware line of the module, from [version]; null when unknown.
  Future<ModuleFirmware?> firmware() async {
    final v = await version();
    return v == null ? null : moduleFirmwareFromVersion(v);
  }

  static String _firstLine(String output) {
    final line = const LineSplitter().convert(output).firstWhere(
          (l) => l.trim().isNotEmpty,
          orElse: () => '<no output>',
        );
    return line.length > 120 ? '${line.substring(0, 120)}…' : line;
  }
}

/// The outcome of one write or one-shot command.
class ModuleWrite {
  const ModuleWrite(this.ok, this.output)
      : silent = false,
        unsent = false,
        unquotable = false;

  /// The module did not answer.
  const ModuleWrite.silent()
      : ok = false,
        output = '',
        silent = true,
        unsent = false,
        unquotable = false;

  /// The command was never sent: no connection, another vehicle active, or the
  /// module too busy. Also reads as [silent]; callers that accept silence as
  /// likely success must use [maybeDone].
  const ModuleWrite.unsent()
      : ok = false,
        output = '',
        silent = true,
        unsent = true,
        unquotable = false;

  /// The value could not be expressed to the shell; nothing was sent.
  const ModuleWrite.unquotable()
      : ok = false,
        output = '',
        silent = false,
        unsent = false,
        unquotable = true;

  final bool ok;

  /// The module's own words, trimmed.
  final String output;
  final bool silent;
  final bool unsent;
  final bool unquotable;

  /// Done, or sent without an answer: for commands that take the link down
  /// (`module reset`, `wifi mode`), where silence is expected.
  bool get maybeDone => ok || (silent && !unsent);
}

/// Quotes one shell argument, always, so a leading `-` is not read as an
/// option. Throws [UnquotableValueException] for what the shell cannot express:
///  * both kinds of quote: microrl knows `'` and `"` but no escape character;
///  * a control character: built with `_ENDL_LF`, microrl ends the line at a
///    line feed even inside quotes and runs the rest as a command. Values can
///    be hostile, e.g. an SSID from `wifi scan -j` containing
///    `\nconfig rm password module\n`.
String quoteShellArgument(String value) {
  if (!isShellExpressible(value)) throw UnquotableValueException(value);
  if (!value.contains('"')) return '"$value"';
  return "'$value'";
}

/// Whether [quoteShellArgument] can pass [value] to the module shell: no
/// control character (below 0x20, or DEL), and not both kinds of quote.
bool isShellExpressible(String value) =>
    !containsShellControlCharacter(value) &&
    !(value.contains('"') && value.contains("'"));

/// Whether [value] holds a character the module's line editor would act on:
/// anything below 0x20 (a line feed ends the line even inside quotes) or DEL.
bool containsShellControlCharacter(String value) {
  for (final unit in value.codeUnits) {
    if (unit < 0x20 || unit == 0x7F) return true;
  }
  return false;
}

class UnquotableValueException implements Exception {
  UnquotableValueException(this.value);
  final String value;

  /// Never the value itself: it may be a password.
  @override
  String toString() =>
      'Value contains a control character or both quote characters and '
      'cannot be passed to the module shell';
}

/// Whether [output] contains a failure line; the firmware has no status code.
bool looksLikeShellError(String output) {
  for (final line in const LineSplitter().convert(output)) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('Error') ||
        trimmed.startsWith('ERROR') ||
        trimmed.startsWith('Unrecognised command') ||
        trimmed.startsWith('Unknown command')) {
      return true;
    }
  }
  return false;
}

/// Reads the `  key: value` lines of `config list <param>`, printed as
/// `"  %s: %s"`.
///
/// The unindented header (`ota (readable writeable)`) is skipped; a value may
/// be empty. The key is everything up to the *first* colon and may contain
/// spaces (a location `Home Garage`).
Map<String, String> parseConfigInstances(String output) {
  final result = <String, String>{};
  final line = RegExp(r'^\s+([^:]+?):\s?(.*?)\s*$');
  for (final raw in const LineSplitter().convert(output)) {
    final match = line.firstMatch(raw);
    if (match == null) continue;
    result[match.group(1)!.trim()] = match.group(2)!;
  }
  return result;
}

/// Reads the `  name` lines of `config list <param>` for a *protected*
/// parameter. The whole trimmed line is the name, as an SSID may contain
/// spaces.
List<String> parseConfigNames(String output) {
  final names = <String>[];
  var first = true;
  for (final raw in const LineSplitter().convert(output)) {
    if (first) {
      // The header, `wifi.ssid (protected writeable)`, starts in column 0.
      first = false;
      if (!raw.startsWith(' ')) continue;
    }
    if (!raw.startsWith(' ')) continue;
    final name = raw.trim();
    if (name.isNotEmpty) names.add(name);
  }
  return names;
}

/// Whether [value] can be handed to `config set` as one bare argument. For
/// forms that refuse rather than quote, such as server names and tags.
bool isPlainConfigValue(String value) =>
    !RegExp(r'''[\s"']''').hasMatch(value);

/// A whole number as the firmware's `atoi` reads it: decimal digits with an
/// optional minus. Null otherwise, since `int.tryParse` also takes `0x3C` and
/// `+5`.
///
/// Also null outside the firmware's 32-bit `int`, where `atoi` wraps; use
/// [isFirmwareIntSyntax] to tell "too large" from "not a number".
int? parseFirmwareInt(String value) {
  if (!isFirmwareIntSyntax(value)) return null;
  final n = int.tryParse(value);
  if (n == null || n < kFirmwareIntMin || n > kFirmwareIntMax) return null;
  return n;
}

/// Whether [value] is decimal digits with an optional minus, whatever its size.
bool isFirmwareIntSyntax(String value) => RegExp(r'^-?\d+$').hasMatch(value);

/// The range of the firmware's `int`.
const int kFirmwareIntMin = -2147483648;
const int kFirmwareIntMax = 2147483647;

/// A decimal in plain notation, or null. `double.tryParse` and the firmware's
/// `atof` differ on everything else (`Infinity`, `NaN`, hex floats, `1e3`).
double? parseFirmwareDecimal(String value) =>
    RegExp(r'^-?(\d+\.?\d*|\.\d+)$').hasMatch(value)
        ? double.tryParse(value)
        : null;

/// Reads the firmware's yes/no spellings.
bool configBool(String? value, {required bool fallback}) {
  if (value == null || value.isEmpty) return fallback;
  final v = value.trim().toLowerCase();
  return v == 'yes' || v == 'true' || v == '1';
}

/// Reads `vehicle list`: `code`, padded to fifteen columns, then the name.
/// Split on the first run of spaces, since a fifteen-character code leaves only
/// one.
List<(String code, String name)> parseVehicleTypes(String output) {
  final types = <(String, String)>[];
  for (final line in const LineSplitter().convert(output)) {
    final match = RegExp(r'^\s*(\S+)\s+(.+?)\s*$').firstMatch(line);
    if (match == null) continue;
    final code = match.group(1)!;
    if (code == 'Type') continue; // the header row
    types.add((code, match.group(2)!));
  }
  return types;
}

/// The value of [metric] from `metrics list <metric>`, or null when absent.
///
/// The firmware prints `%-40.40s %s`, or the bare name for a metric without a
/// value. Its filter is a substring match, so the line must start with the
/// exact name.
String? parseMetricsListValue(String output, String metric) {
  final line = RegExp('^${RegExp.escape(metric)}[ \\t]+(\\S.*?)[ \\t]*\$',
      multiLine: true);
  return line.firstMatch(output.replaceAll('\r', ''))?.group(1);
}

/// The ESP-IDF major version from `m.version`
/// (`3.3.005/factory/edge (build idf v5.0.7 …)`), or null when absent. Used by
/// `TimeZoneRegion.posixFor`.
int? idfMajorFromVersion(String? version) {
  if (version == null) return null;
  final match = RegExp(r'idf\s+v?(\d+)\.').firstMatch(version);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// Which firmware line a module runs: the original OVMS firmware
/// (openvehicles/Open-Vehicle-Monitoring-System-3) or the Crash_Override fork.
///
/// The fork adds settings (IPv6, cellular firewall, connection retry ladder),
/// lacks `modem driver`, and has some different defaults and bounds. Settings
/// and catalog entries that exist on one line only are tagged with it.
enum ModuleFirmware { original, fork }

/// What the fork appends to `m.version` (`ovms_version.cpp`, since January
/// 2026). All fork-only settings are younger, so a fork build without the
/// marker counts as original.
const String kForkVersionMarker = 'Fork by Crash_Override';

/// The firmware line from `m.version`; unknown counts as original, since a
/// fork-only setting there would write a key nothing reads.
ModuleFirmware moduleFirmwareFromVersion(String? version) =>
    version != null && version.contains(kForkVersionMarker)
        ? ModuleFirmware.fork
        : ModuleFirmware.original;

/// The module's version and firmware line as last reported by the active
/// vehicle.
extension ModuleVersionOfProvider on OvmsDataProvider {
  /// `m.version` in full: `3.3.006-…/ota_1/edge (build idf v5.0.7 …)`, with
  /// [kForkVersionMarker] appended on the fork. Null until it is reported.
  String? get moduleVersion => getMetric<String>(topicVersion);

  /// The firmware line, or null while no version is reported. For display only:
  /// it may be cached from a previous session. A page that *writes* by line
  /// asks [ModuleShell.firmware].
  ModuleFirmware? get moduleFirmware {
    final version = moduleVersion;
    return version == null ? null : moduleFirmwareFromVersion(version);
  }
}
