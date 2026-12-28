import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/wifi_connect_service.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

export 'package:ovms_connect/core/services/module_shell.dart'
    show UnquotableValueException;

/// Talks to an OVMS module over its own access point, which has no internet:
/// everything server-side must be done before (see `ModuleSetupWizardScreen`).
///
/// Auth is per request (`ovms_webserver.cpp`): a factory module answers
/// `/api/execute` without any, one with a password wants it as an `apikey` form
/// field; no session or cookie. `HttpCommandStream` is a secure shell, so
/// `config set` works without an `enable`.
///
/// On Android the AP is joined with a `WifiNetworkSpecifier`, which does not
/// make it the default route. [endpoint] must then be the loopback relay
/// (`WifiConnectService.relayEndpointFor`), or requests leave over mobile data
/// and time out.
class OvmsModuleService {
  OvmsModuleService({
    String host = kModuleApAddress,
    String? password,
    http.Client? client,
  })  : _base = 'http://$host',
        _password = password,
        _client = client ?? http.Client(),
        _ownsClient = client == null;

  /// The address a factory-reset module serves its web interface on.
  static const String kModuleApAddress = '192.168.4.1';

  /// SSID and initial password of a factory-reset module, both firmware
  /// constants, so the wizard can join the network itself.
  static const String kFactoryApSsid = 'OVMS';
  static const String kFactoryApPassword = 'OVMSinit';

  /// `http://<host>[:<port>]`. Not final: see [endpoint].
  String _base;
  final http.Client _client;
  final bool _ownsClient;

  /// The module's admin password, empty or null on a factory module. By
  /// firmware convention also the access point password and the `apikey` of
  /// every request here.
  String? _password;

  /// Set by [dispose]. A request made after it or cut off by it is
  /// [ModuleCommandOutcome.cancelled], never `unreachable`, or the reboot that
  /// ends the setup would report "sent" for a command that never left.
  bool _disposed = false;

  /// The abort triggers of the requests in flight, so [dispose] can end them.
  final Set<Completer<void>> _inFlight = {};

  /// The `host[:port]` every request goes to: the loopback relay after an
  /// app-scoped join on Android, [kModuleApAddress] when the process is bound
  /// to the AP network. Safe to change mid-run; affects the next request.
  set endpoint(String value) => _base = 'http://$value';
  String get endpoint => _base.substring('http://'.length);

  /// The password to authenticate with from now on. Set it as soon as the
  /// wizard writes one: every later command, the final reboot included, needs
  /// it.
  set password(String? value) => _password = value;

  /// Short: the module is one hop away on a link-local network.
  static const Duration _timeout = Duration(seconds: 12);

  /// A wifi scan takes the radio several seconds per channel.
  static const Duration _scanTimeout = Duration(seconds: 40);

  /// Whether a module answers at all, without touching its configuration.
  /// Gates the wizard's "I have joined the module's wifi" step.
  ///
  /// Pass a shorter [timeout] when polling right after a join, while the
  /// module's DHCP is still coming up.
  Future<bool> isReachable(
      {Duration timeout = const Duration(seconds: 6)}) async {
    final started = DateTime.now();
    try {
      final response = await _send('GET', Uri.parse('$_base/'), timeout);
      // Any answer proves a module is there: the login page is a 200, a
      // protected page a 403.
      traceLog('MODULE',
          'GET $_base/ -> ${response.statusCode} in ${_msSince(started)} ms');
      return response.statusCode < 500;
    } catch (e) {
      appLog('OvmsModuleService: not reachable: $e');
      traceLog('MODULE',
          'GET $_base/ failed after ${_msSince(started)} ms: ${_reasonOf(e)}');
      return false;
    }
  }

  static int _msSince(DateTime started) =>
      DateTime.now().difference(started).inMilliseconds;

  /// The kind of a transport failure. Refused: the relay is not listening;
  /// timeout: the link carries nothing; reset: the module went away
  /// mid-request.
  static String _reasonOf(Object e) {
    if (e is TimeoutException) return 'timeout';
    final text = e.toString();
    return text.length > 160 ? '${text.substring(0, 160)}…' : text;
  }

  /// Whether this service can drive the module now: nothing there (wrong
  /// network), a module wanting a password it was not given, or one ready to
  /// be configured.
  Future<ModuleCommandOutcome> probe() async {
    // `boot status` is read-only and exists on every build.
    final result = await execute('boot status');
    return result.outcome;
  }

  /// Runs one command in the module's shell and returns its output.
  ///
  /// The firmware answers 200 whether or not the command succeeded, so success
  /// is read out of the output by [_looksLikeError].
  Future<ModuleCommandResult> execute(
    String command, {
    Duration? timeout,
  }) async {
    if (_disposed) return _cancelled();
    final password = _password;
    final started = DateTime.now();
    traceLog(
        'MODULE',
        'POST $_base/api/execute ${redactCommand(command)}'
            '${password != null && password.isNotEmpty ? ' (with apikey)' : ''}');
    try {
      final response = await _send(
        'POST',
        Uri.parse('$_base/api/execute'),
        timeout ?? _timeout,
        fields: {
          'command': command,
          'output': 'text',
          // The whole authentication; ignored by a module with no password.
          if (password != null && password.isNotEmpty) 'apikey': password,
        },
      );
      if (response.statusCode == 403) {
        traceLog('MODULE',
            '  -> 403, module wants its password (${_msSince(started)} ms)');
        return const ModuleCommandResult(
            false, '', ModuleCommandOutcome.authRequired);
      }
      if (response.statusCode != 200) {
        appLog('OvmsModuleService: execute status ${response.statusCode}');
        traceLog('MODULE',
            '  -> HTTP ${response.statusCode} (${_msSince(started)} ms)');
        return ModuleCommandResult(
            false, response.body, ModuleCommandOutcome.failed);
      }
      final output = response.body.trim();
      final failed = _looksLikeError(output);
      // On failure the module's words, which name the rejected parameter; on
      // success only the size, since a `config list` answers with kilobytes.
      traceLog(
          'MODULE',
          failed
              ? '  -> rejected in ${_msSince(started)} ms: ${_firstLine(output)}'
              : '  -> ok in ${_msSince(started)} ms, ${output.length} bytes');
      return ModuleCommandResult(!failed, output,
          failed ? ModuleCommandOutcome.failed : ModuleCommandOutcome.ok);
    } on TimeoutException {
      if (_disposed) return _cancelled();
      // The endpoint tells a relay timeout from one of the module's own
      // address. Never log the command: it carries credentials.
      appLog('OvmsModuleService: no answer from $_base');
      traceLog('MODULE', '  -> no answer in ${_msSince(started)} ms');
      return const ModuleCommandResult(
          false, '', ModuleCommandOutcome.unreachable);
    } catch (e) {
      if (_disposed) return _cancelled();
      appLog('OvmsModuleService: execute failed via $_base: $e');
      traceLog('MODULE',
          '  -> failed after ${_msSince(started)} ms: ${_reasonOf(e)}');
      return const ModuleCommandResult(
          false, '', ModuleCommandOutcome.unreachable);
    }
  }

  static ModuleCommandResult _cancelled() {
    traceLog('MODULE', '  -> cancelled: the service was disposed');
    return const ModuleCommandResult(
        false, '', ModuleCommandOutcome.cancelled);
  }

  /// Sends one request on a connection of its own, within [timeout] end to
  /// end, body included: `send` returns at the response line, and a module can
  /// stop mid-answer.
  ///
  /// `persistentConnection = false` keeps the socket out of the pool, so no
  /// request is written into a connection already torn down. A timed-out
  /// request is aborted: `Future.timeout` alone leaves its socket open on the
  /// relay, one per polling attempt.
  Future<http.Response> _send(String method, Uri url, Duration timeout,
      {Map<String, String>? fields}) async {
    final abort = Completer<void>();
    final request =
        http.AbortableRequest(method, url, abortTrigger: abort.future)
          ..persistentConnection = false
          // The relay closes a connection that does not carry its secret.
          ..headers.addAll(WifiConnectService.relayHeadersFor(endpoint));
    if (fields != null) request.bodyFields = fields;
    _inFlight.add(abort);
    Future<http.Response> exchange() async =>
        http.Response.fromStream(await _client.send(request));
    try {
      return await exchange().timeout(timeout);
    } on TimeoutException {
      if (!abort.isCompleted) abort.complete();
      rethrow;
    } finally {
      _inFlight.remove(abort);
    }
  }

  /// The first line of output, for the log.
  static String _firstLine(String output) {
    final line = const LineSplitter().convert(output).firstWhere(
          (l) => l.trim().isNotEmpty,
          orElse: () => '<no output>',
        );
    return line.length > 120 ? '${line.substring(0, 120)}…' : line;
  }

  /// The firmware reports failures as an output line, not a status code:
  /// "Error: …" or "ERROR: …", also for a rejected secure or unknown command;
  /// `config set` succeeds with "Parameter has been set."
  static bool _looksLikeError(String output) {
    for (final line in const LineSplitter().convert(output)) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('Error') ||
          trimmed.startsWith('ERROR') ||
          trimmed.startsWith('Unrecognised command')) {
        return true;
      }
    }
    return false;
  }

  /// Whether this firmware build has the cellular modem component, or null
  /// when the module did not say.
  ///
  /// Only the shell's own `Unrecognised command` means "no"; every build with
  /// the component prints `MODEM Status`, fitted or not. A lost answer, a 403
  /// or any other text is "unknown", so a dropped reply does not take the
  /// cellular setup away. A missing reply is asked once more.
  Future<bool?> hasModem() async {
    var result = await execute('cellular status');
    if (result.outcome == ModuleCommandOutcome.unreachable) {
      traceLog('MODULE', 'cellular status did not answer — asking again');
      result = await execute('cellular status');
    }
    if (result.output.contains('MODEM Status')) {
      traceLog('MODULE', 'modem component present');
      return true;
    }
    if (result.output.contains('Unrecognised command')) {
      traceLog('MODULE', 'no modem component in this build');
      return false;
    }
    traceLog('MODULE',
        'cellular status gave no verdict (${result.outcome.name}) — modem unknown');
    return null;
  }

  /// The ESP-IDF major version of the firmware build, or null when the module
  /// did not say. From `m.version`:
  /// `3.3.005/factory/edge (build idf v5.0.7 …)`.
  ///
  /// The newlib of ESP-IDF 3.3 misreads a POSIX zone with a bracketed name
  /// (`<+04>-4`): wrong sign and American DST dates. ESP-IDF 5.x reads it
  /// properly. [TimeZoneRegion.posixFor] picks the string to write; unknown
  /// means the form both understand.
  Future<int?> idfMajorVersion() async {
    final result = await execute('metrics list m.version');
    if (!result.ok) {
      traceLog('MODULE', 'm.version did not answer — assuming an old build');
      return null;
    }
    final major = idfMajorFromVersion(result.output);
    traceLog('MODULE', 'firmware built with esp-idf ${major ?? '<unknown>'}');
    return major;
  }

  /// The vehicle types this firmware build carries. Asked, not hardcoded: the
  /// list depends on the components compiled in.
  Future<List<ModuleVehicleType>> vehicleTypes() async {
    final result = await execute('vehicle list');
    if (!result.ok) return const [];
    final types = [
      for (final (code, name) in parseVehicleTypes(result.output))
        ModuleVehicleType(code, name),
    ];
    traceLog('MODULE', 'firmware carries ${types.length} vehicle types');
    return types;
  }

  /// The wifi networks the module can see, strongest first (the phone may see
  /// others).
  ///
  /// The scan holds the radio for several seconds and stalls the phone's
  /// connection to the module, so run it only on an explicit user action.
  ///
  /// `-j` asks for JSON: the column format truncates an SSID at 32 characters
  /// and is ambiguous for names with runs of spaces.
  Future<List<String>> scanWifi() async {
    final result = await execute('wifi scan -j', timeout: _scanTimeout);
    if (!result.ok) return const [];
    try {
      final decoded = jsonDecode(result.output);
      if (decoded is! Map || decoded['list'] is! List) return const [];
      final seen = <String>{};
      for (final entry in decoded['list'] as List) {
        if (entry is! Map) continue;
        final ssid = entry['ssid'];
        // Hidden networks all share one placeholder and cannot be joined by
        // name.
        if (ssid is! String || ssid.isEmpty || ssid == '<HIDDEN>') continue;
        // A line break in a name would end the `config set` it is written with
        // and run the rest as a command (see [quoteShellArgument]).
        if (!isShellExpressible(ssid)) continue;
        seen.add(ssid);
      }
      // Count only: the names of the networks around the user's car are
      // private.
      traceLog('MODULE', 'wifi scan found ${seen.length} networks');
      return seen.toList();
    } catch (e) {
      appLog('OvmsModuleService: could not parse scan result: $e');
      return const [];
    }
  }

  /// Quotes one `config set` argument.
  ///
  /// microrl understands `'` and `"` but has no escape character, so a value
  /// containing both is rejected rather than mangled. So is a control
  /// character: a line break ends the line even inside quotes, and the rest
  /// would run as a command.
  static String _quote(String value) => quoteShellArgument(value);

  /// A log-safe rendering of one shell command ([redactShellCommand]).
  ///
  /// [ModuleSetupPlan] quotes every value that could be a secret, and each
  /// quoted run is replaced by its length. This log can be exported from a
  /// release build, so nothing weaker may go into it.
  static String redactCommand(String command) => redactShellCommand(command);

  /// The access point SSID the module is configured to bring up at boot.
  ///
  /// Must be known before `auto wifi.mode` is set to `apclient`: a module that
  /// boots into that mode without an AP SSID has no maintenance access point
  /// and needs a factory reset.
  ///
  /// Falls back to the first configured AP. `wifi.ap` is registered
  /// non-readable, so `config list` prints the SSIDs without the passwords.
  Future<String?> configuredApSsid() async {
    final auto = await execute('config list auto');
    if (auto.ok) {
      final match = RegExp(r'^\s*wifi\.ssid\.ap:\s*(.+?)\s*$', multiLine: true)
          .firstMatch(auto.output);
      final ssid = match?.group(1);
      if (ssid != null && ssid.isNotEmpty) return ssid;
    }

    final aps = await execute('config list wifi.ap');
    if (!aps.ok) return null;
    for (final line in const LineSplitter().convert(aps.output)) {
      if (!line.startsWith('  ')) continue; // the parameter's header line
      final ssid = line.trim().split(':').first.trim();
      if (ssid.isNotEmpty) return ssid;
    }
    traceLog('MODULE', 'no access point SSID configured');
    return null;
  }

  /// Applies [plan], reporting each step as it completes.
  ///
  /// Stops at the first rejected setting: a module connecting with half a
  /// configuration looks like a wrong password everywhere in the app.
  ///
  /// A command without an answer is no rejection: the module's network stack
  /// may stall while it is being written to. It is retried [retries] times,
  /// after [recover] (the wizard's rejoin) had a chance to restore the link.
  /// Every step is a `config set`, so repeating one is safe.
  Future<List<ModuleSetupStepResult>> apply(
    ModuleSetupPlan plan, {
    void Function(ModuleSetupStepResult result)? onStep,
    Future<bool> Function()? recover,
    int retries = 2,
  }) async {
    final results = <ModuleSetupStepResult>[];

    // Building the step list applies the quoting rules, so a value the shell
    // cannot express fails here, before anything was written.
    final List<ModuleSetupStep> steps;
    try {
      steps = plan.steps;
    } on UnquotableValueException {
      traceLog(
          'MODULE', 'plan rejected: a value the module shell cannot quote');
      final result = ModuleSetupStepResult(
          const ModuleSetupStep(ModuleSetupStepId.wifiCredentials, ''),
          false,
          ModuleCommandOutcome.unquotable,
          '');
      onStep?.call(result);
      return [result];
    }

    traceLog('MODULE', 'applying ${steps.length} settings');
    for (final step in steps) {
      // `execute` logs the command, redacted; the step id is logged only for a
      // retry or a stop.
      var outcome = await execute(step.command);

      for (var attempt = 0;
          attempt < retries &&
              outcome.outcome == ModuleCommandOutcome.unreachable;
          attempt++) {
        traceLog(
            'MODULE',
            'no answer for ${step.id.name}, recovering and retrying '
                '(${attempt + 1} of $retries)');
        if (recover != null && !await recover()) break;
        outcome = await execute(step.command);

        // If the module set the password and the answer was lost, the retry is
        // the first request that needs it.
        if (outcome.outcome == ModuleCommandOutcome.authRequired &&
            step.id == ModuleSetupStepId.modulePassword &&
            plan.modulePassword != null) {
          _password = plan.modulePassword;
          outcome = await execute(step.command);
        }
      }

      final result = ModuleSetupStepResult(
          step, outcome.ok, outcome.outcome, outcome.output);
      results.add(result);
      onStep?.call(result);
      if (!outcome.ok) {
        traceLog(
            'MODULE', 'stopped at ${step.id.name}: ${outcome.outcome.name}');
        return results;
      }
    }
    traceLog('MODULE', 'all settings written');
    return results;
  }

  /// Wipes the module's configuration store and reboots it: access point
  /// `OVMS`, password `OVMSinit`, no module password.
  ///
  /// Needs the module password like any secure command. `-noconfirm` is
  /// required: the interactive form waits for a console confirmation HTTP
  /// cannot give.
  Future<bool> factoryReset() async {
    traceLog('MODULE', 'factory reset requested');
    final result = await execute('module factory reset -noconfirm');
    // The module drops the connection as it reboots, so a timeout is the
    // expected outcome. A cancelled request may never have left the phone.
    final sent =
        result.ok || result.outcome == ModuleCommandOutcome.unreachable;
    traceLog('MODULE', 'factory reset ${sent ? 'accepted' : 'refused'}');
    return sent;
  }

  /// Restarts the module so the `auto` settings written by [apply] take effect.
  ///
  /// The AP drops for roughly twenty seconds.
  Future<bool> reboot() async {
    traceLog('MODULE', 'reboot requested');
    final result = await execute('module reset');
    // The module drops the connection as it reboots, so a timeout is the
    // expected outcome. A cancelled request may never have left the phone.
    final sent =
        result.ok || result.outcome == ModuleCommandOutcome.unreachable;
    traceLog('MODULE', 'reboot ${sent ? 'accepted' : 'refused'}');
    return sent;
  }

  /// Ends every request in flight and refuses every later one
  /// ([ModuleCommandOutcome.cancelled]).
  void dispose() {
    _disposed = true;
    for (final abort in _inFlight.toList()) {
      if (!abort.isCompleted) abort.complete();
    }
    if (_ownsClient) _client.close();
  }
}

/// What the app writes to a module, in the order it must be written:
///
///  1. Server V3. V2 is not configured; PyOVMS needs V3 for the full feature
///     set.
///  2. Vehicle type (decides which metrics exist), timezone and units.
///  3. The module's identity and access point, as the firmware's own wizard
///     does (`web_cfg_init.cpp`, step 1): the AP is named after the vehicle ID
///     and uses the module password, which lets the app fill in its
///     WiFi-direct settings. Then the vehicle PIN.
///  4. Modem and GPS, then the wifi client, with `apclient` at boot so the
///     module keeps a maintenance access point.
///  5. The module password, last: from there every request must carry an
///     `apikey`.
///
/// Nothing takes effect while it is written: `esp32wifi::ConfigChanged` only
/// re-reads the `network` parameter, so step 3 does not drop the phone; the
/// new AP lands at the final reboot.
class ModuleSetupPlan {
  ModuleSetupPlan({
    required this.mqttHost,
    required this.vehicleId,
    required this.serverPassword,
    required this.mqttUsername,
    this.vehicleType,
    this.timezone,
    this.timezoneRegion,
    this.units,
    this.wifiSsid,
    this.wifiPassword,
    this.apSsid,
    this.modulePassword,
    this.vehiclePin,
    this.useModem = false,
    this.modemApn,
    this.modemApnUser,
    this.modemApnPassword,
    this.modemPin,
    this.enableGps = false,
  });

  final String mqttHost;
  final String vehicleId;
  final String serverPassword;

  /// The PyOVMS account name, the middle segment of every topic the module
  /// publishes on. On a mismatch with what the app subscribes to, the module
  /// connects but is never heard.
  final String mqttUsername;

  final String? vehicleType;

  /// The module's clock zone as a POSIX TZ string
  /// (`CET-1CEST,M3.5.0,M10.5.0/3`); there is no tzdata on an ESP32.
  ///
  /// The module timestamps its logs and notifications with it, and reports UTC
  /// without it. Derived from the phone by [posixTimeZoneForLocal], or taken
  /// from [timeZoneRegions] when the user names a zone.
  final String? timezone;

  /// The IANA name of [timezone], e.g. `Europe/Berlin`, or null when the app's
  /// table does not list the zone.
  ///
  /// Written to `vehicle timezone_region`, only a label for the web UI's
  /// dropdown ("Custom" without it); the clock is set by [timezone].
  final String? timezoneRegion;

  /// The units the module should report in, or null to leave them alone.
  ///
  /// They govern the module's own output: its shell, its web UI and the V2
  /// stream (`OvmsServerV2` converts by `units.distance`). MQTT and the
  /// module's websocket always carry native values (kilometres, Celsius), and
  /// the app converts for display itself.
  final ModuleUnitPreferences? units;

  final String? wifiSsid;
  final String? wifiPassword;

  /// The module's existing AP SSID, from
  /// [OvmsModuleService.configuredApSsid]; only consulted when this plan does
  /// not set up the access point itself. When neither is known the boot wifi
  /// mode is left alone: `apclient` without an AP SSID costs a factory reset.
  final String? apSsid;

  /// Doubles as the access point password, as in the firmware's own wizard.
  final String? modulePassword;

  /// The vehicle PIN (`password pin`) that lock, unlock and valet ask for.
  /// Without one `OvmsVehicle::PinCheck` refuses every PIN. Must match
  /// [vehiclePinPattern].
  final String? vehiclePin;

  /// What the app's PIN prompt can enter: digits only, at least four. Any other
  /// PIN could be written here and never be typed again.
  static final RegExp vehiclePinPattern = RegExp(r'^\d{4,}$');

  /// Whether to bring the cellular modem up at boot. Separate from [modemApn],
  /// which is optional.
  final bool useModem;

  /// The cellular access point name, or null to accept [defaultApn].
  final String? modemApn;

  /// Used when the user leaves the APN empty. `internet` fits most European
  /// consumer SIMs; with no APN the modem registers but holds in `NetHold`
  /// with PPP down.
  static const String defaultApn = 'internet';

  /// The APN this plan will write.
  String get effectiveApn =>
      (modemApn != null && modemApn!.isNotEmpty) ? modemApn! : defaultApn;
  final String? modemApnUser;
  final String? modemApnPassword;

  /// The SIM's PIN, if the card has one. Written before the rest of the
  /// cellular block: a locked SIM never gets as far as the APN.
  final String? modemPin;

  /// Whether to switch on the modem's GPS receiver and let it set the clock.
  ///
  /// The wizard sets it for every board with a modem, without asking: map,
  /// trips and geofences need the position, and both settings default to off
  /// (`ovms_cellular.cpp`). The receiver only runs while the modem is powered
  /// (`auto modem`); on a wifi-only board the setting is written and waits.
  final bool enableGps;

  bool get configuresModem => useModem;

  /// Whether this plan gives the module a way to reach the internet. Wifi or
  /// cellular alone is enough; with neither, the vehicle is registered on the
  /// server but can never talk to it.
  bool get configuresTransport =>
      configuresModem || (wifiSsid != null && wifiSsid!.isNotEmpty);

  /// Whether this plan gives the module its conventional identity: an access
  /// point named after the vehicle, secured with the module password.
  bool get configuresAccessPoint =>
      modulePassword != null && modulePassword!.isNotEmpty;

  /// The AP SSID the module will be running after this plan is applied.
  String? get resultingApSsid =>
      configuresAccessPoint ? vehicleId.toUpperCase() : apSsid;

  List<ModuleSetupStep> get steps {
    final id = vehicleId.toUpperCase();
    final q = OvmsModuleService._quote;
    final bootApSsid = resultingApSsid;
    return [
      // Defaults to "yes", but a module configured before may have it off, and
      // then nothing else in this list runs at boot.
      ModuleSetupStep(ModuleSetupStepId.autoInit, 'config set auto init yes'),
      ModuleSetupStep(ModuleSetupStepId.serverHost,
          'config set server.v3 server ${q(mqttHost)}'),
      ModuleSetupStep(
          ModuleSetupStepId.serverPort, 'config set server.v3 port 8883'),
      ModuleSetupStep(
          ModuleSetupStepId.serverTls, 'config set server.v3 tls yes'),
      ModuleSetupStep(
          ModuleSetupStepId.serverUser, 'config set server.v3 user ${q(id)}'),
      ModuleSetupStep(ModuleSetupStepId.serverTopicPrefix,
          'config set server.v3 topic.prefix ${q('ovms/$mqttUsername/$id/')}'),
      ModuleSetupStep(ModuleSetupStepId.serverPassword,
          'config set password server.v3 ${q(serverPassword)}'),
      ModuleSetupStep(
          ModuleSetupStepId.serverAutostart, 'config set auto server.v3 yes'),
      if (vehicleType != null && vehicleType!.isNotEmpty)
        ModuleSetupStep(ModuleSetupStepId.vehicleType,
            'config set auto vehicle.type ${q(vehicleType!)}'),
      if (timezone != null && timezone!.isNotEmpty) ...[
        ModuleSetupStep(ModuleSetupStepId.timezone,
            'config set vehicle timezone ${q(timezone!)}'),
        // Only the label the web UI reads back: skipped when there is no name.
        if (timezoneRegion != null && timezoneRegion!.isNotEmpty)
          ModuleSetupStep(ModuleSetupStepId.timezone,
              'config set vehicle timezone_region ${q(timezoneRegion!)}'),
      ],
      if (units != null)
        for (final entry in units!.settings.entries)
          ModuleSetupStep(ModuleSetupStepId.units,
              'config set vehicle ${entry.key} ${q(entry.value)}'),
      if (configuresAccessPoint) ...[
        ModuleSetupStep(ModuleSetupStepId.vehicleIdentity,
            'config set vehicle id ${q(id)}'),
        ModuleSetupStep(ModuleSetupStepId.accessPoint,
            'config set wifi.ap ${q(id)} ${q(modulePassword!)}'),
        ModuleSetupStep(ModuleSetupStepId.accessPointBoot,
            'config set auto wifi.ssid.ap ${q(id)}'),
      ],
      if (vehiclePin != null && vehiclePin!.isNotEmpty)
        ModuleSetupStep(ModuleSetupStepId.vehiclePin,
            'config set password pin ${q(vehiclePin!)}'),
      if (configuresModem) ...[
        if (modemPin != null && modemPin!.isNotEmpty) ...[
          ModuleSetupStep(ModuleSetupStepId.modemPin,
              'config set modem pincode ${q(modemPin!)}'),
          // After a rejected PIN the firmware sets this flag and stops trying;
          // while it stands a corrected PIN is never tried.
          ModuleSetupStep(ModuleSetupStepId.modemPin,
              'config set modem wrongpincode no'),
        ],
        ModuleSetupStep(ModuleSetupStepId.modemApn,
            'config set modem apn ${q(effectiveApn)}'),
        if (modemApnUser != null && modemApnUser!.isNotEmpty)
          ModuleSetupStep(ModuleSetupStepId.modemCredentials,
              'config set modem apn.user ${q(modemApnUser!)}'),
        if (modemApnPassword != null && modemApnPassword!.isNotEmpty)
          ModuleSetupStep(ModuleSetupStepId.modemCredentials,
              'config set modem apn.password ${q(modemApnPassword!)}'),
        ModuleSetupStep(
            ModuleSetupStepId.modemAutostart, 'config set auto modem yes'),
      ],
      if (enableGps) ...[
        ModuleSetupStep(
            ModuleSetupStepId.modemGps, 'config set modem enable.gps yes'),
        // A cellular-only module has no other time source until the network
        // hands one out, and logs its first minutes in 1970.
        ModuleSetupStep(
            ModuleSetupStepId.modemGps, 'config set modem enable.gpstime yes'),
      ],
      if (wifiSsid != null && wifiSsid!.isNotEmpty) ...[
        ModuleSetupStep(ModuleSetupStepId.wifiCredentials,
            'config set wifi.ssid ${q(wifiSsid!)} ${q(wifiPassword ?? '')}'),
        ModuleSetupStep(ModuleSetupStepId.wifiClient,
            'config set auto wifi.ssid.client ${q(wifiSsid!)}'),
        if (bootApSsid != null && bootApSsid.isNotEmpty)
          ModuleSetupStep(
              ModuleSetupStepId.wifiMode, 'config set auto wifi.mode apclient'),
      ],
      if (configuresAccessPoint)
        ModuleSetupStep(ModuleSetupStepId.modulePassword,
            'config set password module ${q(modulePassword!)}'),
    ];
  }
}

enum ModuleSetupStepId {
  autoInit,
  serverHost,
  serverPort,
  serverTls,
  serverUser,
  serverTopicPrefix,
  serverPassword,
  serverAutostart,
  vehicleType,
  timezone,
  units,
  modemPin,
  modemApn,
  modemCredentials,
  modemAutostart,
  modemGps,
  vehiclePin,
  vehicleIdentity,
  accessPoint,
  accessPointBoot,
  wifiCredentials,
  wifiClient,
  wifiMode,
  modulePassword,
}

/// Which units the module renders its own readings in: a choice of distance
/// family and temperature; the rest is pinned to SI.
///
/// They affect the module's shell, its web UI and the V2 wire, not this app:
/// `decodeV2` normalises the V2 stream back to metric, and MQTT and the
/// websocket publish native values.
///
/// Written even when equal to the firmware default, because a module somebody
/// else configured may hold other values.
class ModuleUnitPreferences {
  const ModuleUnitPreferences({
    this.imperial = false,
    this.fahrenheit = false,
  });

  /// Distances, speeds and accelerations in miles rather than kilometres.
  final bool imperial;

  /// Temperatures in Fahrenheit rather than Celsius.
  final bool fahrenheit;

  /// The `vehicle` parameter instances to write, in a fixed order.
  /// `celcius` is the firmware's spelling.
  Map<String, String> get settings => {
        'units.distance': imperial ? 'miles' : 'km',
        'units.distanceshort': imperial ? 'feet' : 'meters',
        'units.speed': imperial ? 'miph' : 'kmph',
        'units.accel': imperial ? 'miphps' : 'kmphps',
        'units.accelshort': imperial ? 'ftpss' : 'mpss',
        'units.consumption': imperial ? 'whpmi' : 'whpkm',
        'units.temp': fahrenheit ? 'fahrenheit' : 'celcius',
        // Fixed, not offered as a choice.
        'units.pressure': 'kpa',
        'units.power': 'kw',
        'units.energy': 'kwh',
      };

  @override
  bool operator ==(Object other) =>
      other is ModuleUnitPreferences &&
      other.imperial == imperial &&
      other.fahrenheit == fahrenheit;

  @override
  int get hashCode => Object.hash(imperial, fahrenheit);
}

class ModuleSetupStep {
  const ModuleSetupStep(this.id, this.command);
  final ModuleSetupStepId id;

  /// The shell line sent to the module. It carries credentials: never log or
  /// show it unredacted.
  final String command;
}

class ModuleSetupStepResult {
  const ModuleSetupStepResult(this.step, this.ok, this.outcome, this.output);
  final ModuleSetupStep step;
  final bool ok;
  final ModuleCommandOutcome outcome;
  final String output;
}

/// Outcome of a single [OvmsModuleService.execute].
enum ModuleCommandOutcome {
  ok,

  /// The module answered with an error; the output says why.
  failed,

  /// The module has a password and the request carried none or a wrong one.
  authRequired,

  /// Nothing answered, mostly because the phone left the module's AP.
  unreachable,

  /// A value the module's line editor cannot express (both quote characters or
  /// a control character). Nothing was written.
  unquotable,

  /// The service was disposed before an answer came. Says nothing about the
  /// module and is never retried.
  cancelled,
}

class ModuleCommandResult {
  const ModuleCommandResult(this.ok, this.output,
      [this.outcome = ModuleCommandOutcome.failed]);

  final bool ok;
  final String output;
  final ModuleCommandOutcome outcome;
}

/// One entry of `vehicle list`: the code `config set auto vehicle.type` wants,
/// and its display name.
class ModuleVehicleType {
  const ModuleVehicleType(this.code, this.name);
  final String code;
  final String name;
}

