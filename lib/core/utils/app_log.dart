/// Diagnostic logging for the service layer.
///
/// Use [appLog], not `debugPrint`: the no-op `main()` installs in release builds
/// never reaches the background isolate, and it still builds its argument, while
/// [logsEnabled] is a compile-time constant that drops the interpolation too.
///
/// `OVMS_DEBUG_TOOLS=true` turns logs on in a release build, so nothing that is or
/// may contain a credential goes in without [redact] or one of its siblings.
library;

import 'dart:io' show HttpException, SocketException;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:ovms_connect/core/services/mqtt_logger.dart';

/// Whether diagnostic logging is compiled in. Same switch as
/// `OvmsMqttLogger.fileLoggingEnabled`.
const bool logsEnabled =
    kDebugMode || bool.fromEnvironment('OVMS_DEBUG_TOOLS');

/// Writes [message] to the platform log when [logsEnabled]. Pass an interpolated
/// string directly: in release it is dead code and never evaluated.
void appLog(String message) {
  if (logsEnabled) debugPrint(message);
}

/// Verbose tracing of a flow whose failures leave nothing behind, such as module
/// setup. Goes to [OvmsMqttLogger], i.e. the in-app log screen and the exportable
/// file, because `debugPrint` output cannot be read off a phone in the field.
///
/// [area] is a short uppercase tag (`SETUP`, `MODULE`) to grep for.
///
/// Not dead code in release: [message] is always built, and a store build's user
/// can export it. Nothing that may contain a credential goes in unredacted.
void traceLog(String area, String message) {
  // The developer options can enable traces in a store build. Call sites with a
  // costly message check [traceEnabled] first.
  if (!traceEnabled) return;
  OvmsMqttLogger.log('$area: $message');
}

/// Whether [traceLog] writes: in a debug or OVMS_DEBUG_TOOLS build, or while the
/// developer options are on.
bool get traceEnabled => logsEnabled || OvmsMqttLogger.developerMode.value;

/// A log-safe stand-in for a credential: at most a short prefix, which tells two
/// keys apart, and none for a value so short that it would give most of it away.
String redact(String? secret, {int keep = 6}) {
  if (secret == null) return '<null>';
  if (secret.isEmpty) return '<empty>';
  if (secret.length <= keep * 2) return '<${secret.length} chars>';
  return '${secret.substring(0, keep)}…<${secret.length} chars>';
}

/// A log-safe summary of an HTTP response body. Auth, device-token and API-key
/// endpoints answer with the credential itself, so only the length is logged; it
/// tells "empty" from "failed to parse".
String redactBody(String? body) {
  if (body == null) return '<null>';
  if (body.isEmpty) return '<empty>';
  return '<${body.length} bytes>';
}

/// A log- and screen-safe description of a transport failure. Use instead of `$e`.
///
/// The module's web server takes its password as `?apikey=…`, and
/// [HttpException.toString] and [http.ClientException] append the request URI. This
/// uses the exception's message without its URI and strips any remaining `apikey=`.
String transportErrorText(Object error) {
  final String text = switch (error) {
    HttpException(:final message) => message,
    SocketException(:final osError, :final message) =>
      osError?.message ?? message,
    http.ClientException(:final message) => message,
    _ => error.toString(),
  };
  return redactQueryCredentials(text);
}

/// [text] with the value of every `apikey=` and `password=` parameter replaced.
String redactQueryCredentials(String text) => text.replaceAllMapped(
    RegExp(r'((?:apikey|password)=)[^&\s#,]*', caseSensitive: false),
    (m) => '${m[1]}<redacted>');

/// A log-safe rendering of one module shell command. The log is exportable from a
/// release build, so nothing weaker may go into it.
///
/// Replaced by their length, which keeps the command's shape readable:
///  * every quoted run (`ModuleShell.configSet` and the setup plan quote all
///    values); an unclosed quote runs to the end of the line;
///  * the unquoted value of a `config set`;
///  * the argument of `enable`, `lock`/`unlock`, `valet`/`unvalet`, and modem
///    commands with a SIM PIN or password ([_modemSecret]).
///
/// Each line is redacted on its own, since the module runs each as a command, and
/// verbs match by prefix (`conf s`, `unl`), as the shell accepts them.
///
/// [pin] is the PIN a command surface appended (any command marked *Requires
/// PIN*); it is cut off the end and logged by its length alone.
String redactShellCommand(String command, {String? pin}) {
  if (pin != null && pin.isNotEmpty) {
    // Match as a whole word: a PIN of `1` is not every `1` in the command.
    final word = RegExp('(?<!\\S)${RegExp.escape(pin)}(?!\\S)');
    final trimmed = command.trimRight();
    final last = word.allMatches(trimmed).lastOrNull;
    if (last != null && last.end == trimmed.length) {
      final base = trimmed.substring(0, last.start);
      return '${redactShellCommand(base)}<${pin.length} chars>';
    }
    // Not at the end, where the surfaces put it: mask it wherever it is.
    return redactShellCommand(
        command.replaceAll(word, '<${pin.length} chars>'));
  }
  return command.splitMapJoin(_lineBreak,
      onMatch: (m) => m[0]!, onNonMatch: _redactShellLine);
}

final RegExp _lineBreak = RegExp(r'\r\n|\r|\n');

String _redactShellLine(String line) {
  var text = line.replaceFirstMapped(_configValue, (m) {
    final value = m[2]!;
    // A single quoted run is left to the quoted pass below; anything else after the
    // instance (`"a" b`, an unquoted value) is replaced as a whole.
    if (_singleQuotedRun.hasMatch(value)) return m[0]!;
    return '${m[1]}<${value.length} chars>';
  });
  text = text.replaceFirstMapped(
      _pinArgument, (m) => '${m[1]}<${m[2]!.length} chars>');
  text = text.replaceFirstMapped(
      _modemSecret, (m) => '${m[1]}<${m[2]!.length} chars>');
  return text.replaceAllMapped(_quotedArgument, (match) {
    final value = match.group(1) ?? match.group(2) ?? match.group(3) ?? '';
    return value.isEmpty ? '<empty>' : '<${value.length} chars>';
  });
}

/// Pattern for [word] or any prefix of it of at least [min] characters:
/// `co(?:n(?:f(?:i(?:g)?)?)?)?` for `config`.
String _abbreviation(String word, int min) {
  var tail = '';
  for (var i = word.length - 1; i >= min; i--) {
    tail = '(?:${word[i]}$tail)?';
  }
  return '${word.substring(0, min)}$tail';
}

/// A quoted run of either kind, or an unclosed quote to the end of the line.
final RegExp _quotedArgument =
    RegExp('"([^"]*)"|\'([^\']*)\'|["\']([^\\r\\n]*)\$');

/// `config set <param> <instance> <value>`: any value except the switch words
/// (`config set auto init yes`), which are worth reading. Numbers are not spared:
/// a PIN is one.
final RegExp _configValue = RegExp(
    '^(\\s*${_abbreviation('config', 2)}\\s+${_abbreviation('set', 1)}\\s+'
    r"""\S+\s+(?:"[^"]*"|'[^']*'|[^"'\s]\S*)\s+)"""
    r"""(?!(?:yes|no|true|false|on|off)\s*$)(\S.*)$""",
    caseSensitive: false,
    dotAll: true);

/// A value that is exactly one quoted run.
final RegExp _singleQuotedRun = RegExp(r"""^(?:"[^"]*"|'[^']*')\s*$""");

/// The verbs whose argument is a password or PIN, by any prefix of two or more
/// characters.
final RegExp _pinArgument = RegExp(
    '^(\\s*(?:${[
      'enable',
      'lock',
      'unlock',
      'valet',
      'unvalet'
    ].map((verb) => _abbreviation(verb, 2)).join('|')})\\s+)'
    r"""([^"'\s].*)$""",
    caseSensitive: false,
    dotAll: true);

/// Modem commands carrying the SIM PIN or a password (`cellular cmd
/// AT+CPIN=1234`): everything after the `=`; a query (`AT+CPIN?`) is not matched.
final RegExp _modemSecret = RegExp(
    r'(\bAT\+(?:CPIN|CPWD|CLCK|CGAUTH)\s*=\s*)(\S.*)$',
    caseSensitive: false,
    dotAll: true);

/// A deep link as it may be logged: PIN, shortcut signature and the like masked,
/// `command` passed through [redactShellCommand], since a link can carry any shell
/// command and the platforms log every link they open.
String redactDeepLink(Uri uri) {
  if (!uri.hasQuery) return uri.toString();
  final whole = uri.removeFragment().toString();
  final base = whole.substring(0, whole.indexOf('?'));
  final parts = <String>[];
  uri.queryParametersAll.forEach((key, values) {
    for (final value in values) {
      final shown = switch (key.toLowerCase()) {
        'pin' || 'token' || 'sig' || 'apikey' || 'password' => '***',
        'command' => redactShellCommand(value),
        _ => value,
      };
      parts.add('$key=$shown');
    }
  });
  return '$base?${parts.join('&')}';
}
