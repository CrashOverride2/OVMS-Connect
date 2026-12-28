import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:ovms_connect/core/models/ovms_notification.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/ovms_command_channel.dart';
import 'package:ovms_connect/core/services/wifi_connect_service.dart';

export 'package:ovms_connect/core/services/module_shell.dart'
    show
        parseConfigInstances,
        isPlainConfigValue,
        ModuleFirmware,
        moduleFirmwareFromVersion;

/// The module's own firmware update mechanism, driven through its shell
/// (`ota status`, `ota flash auto`, `ota boot`, `config set ota …`) and so over
/// every transport; only [OtaFirmwareUploader] needs the direct link.
///
/// `ota status` blocks on the update server
/// (`<server>/<hardware>/<tag>/ovms3.ver`) unless given `nocheck`.
/// `ota flash auto` returns at once; its task downloads, flashes, waits five
/// seconds and restarts the module (see [OtaFlashMonitor]). It quits silently
/// on cellular without `ota auto.allow.modem`, without a reachable server, or
/// without a newer version.
class OvmsOtaService {
  OvmsOtaService(this.provider, {@visibleForTesting OvmsCommandChannel? channel})
      : _overrideChannel = channel;

  final OvmsDataProvider provider;
  final OvmsCommandChannel? _overrideChannel;

  late final OvmsCommandChannel _channel = _overrideChannel ??
      OvmsCommandChannel(
        responses: provider.consoleResponses,
        send: provider.sendCommand,
        activeVehicleId: () => provider.activeVehicle?.id,
        bound: true,
        logLabel: 'OvmsOtaService',
      );

  /// Reply window for commands without a server check.
  static const Duration _timeout = Duration(seconds: 15);

  /// The update server an empty `ota server` falls back to, per firmware line
  /// (`ovms_ota.cpp`). Never show the wrong one: typed in, it would point an
  /// official module at the fork's images.
  static const String originalDefaultServer = 'api.openvehicles.com/firmware/ota';
  static const String forkDefaultServer = 'firmware.turboserv.0-c.de';

  static String defaultServerFor(ModuleFirmware firmware) =>
      firmware == ModuleFirmware.fork ? forkDefaultServer : originalDefaultServer;

  /// The server check fetches `ovms3.ver` over the module's own uplink before
  /// it answers; a DNS failure on cellular alone took 14 s.
  static const Duration serverCheckTimeout = Duration(seconds: 45);

  /// `ota status`, with or without the server check. Null when the module did
  /// not answer.
  Future<OtaStatus?> status({required bool checkServer}) async {
    final response = await _channel.send(
        checkServer ? 'ota status' : 'ota status nocheck',
        timeout: checkServer ? serverCheckTimeout : _timeout);
    if (response == null) return null;
    return parseOtaStatus(response);
  }

  /// The update source and the auto-update switches, read from `config`.
  Future<OtaSettings?> settings() async {
    final ota = await _channel.send('config list ota', timeout: _timeout);
    // A refusal is no answer; read as empty it would show the defaults.
    if (ota == null || looksLikeShellError(ota)) return null;
    final auto = await _channel.send('config list auto', timeout: _timeout);
    final otaMap = parseConfigInstances(ota);
    final autoMap = auto == null ? const <String, String>{} : parseConfigInstances(auto);
    return OtaSettings(
      server: otaMap['server'] ?? '',
      tag: otaMap['tag'] ?? '',
      autoUpdate: configBool(autoMap['ota'], fallback: true),
      allowModem: configBool(otaMap['auto.allow.modem'], fallback: false),
      autoHour: otaMap['auto.hour'] ?? '',
      fallbackEnabled: configBool(otaMap['fallback.enable'], fallback: true),
      fallbackCrashes: otaMap['fallback.crashes'] ?? '',
      fallbackValidate: otaMap['fallback.validate'] ?? '',
      rejected: otaMap['auto.rejected'] ?? '',
    );
  }

  /// Writes settings with the same quoting, removal of emptied instances and
  /// answer parsing as the other module pages.
  late final ModuleShell _shell = ModuleShell.over(_channel);

  /// Writes one `ota`/`auto` setting. An empty value removes the instance, so
  /// the firmware uses its built-in default.
  Future<bool> writeSetting(String param, String key, String value) async =>
      (await _shell.configSet(param, key, value)).ok;

  Future<bool> writeBool(String param, String key, bool value) =>
      writeSetting(param, key, value ? 'yes' : 'no');

  /// `m.version` as the module states it, which names the firmware line (the
  /// fork appends its marker, `ovms_version.cpp`); the same value as the
  /// `Firmware:` line of `ota status`. A lost reply is asked for once more;
  /// null after that, never the cached metric ([ModuleShell.version]).
  Future<String?> moduleVersion() async =>
      await _shell.version() ?? await _shell.version();

  /// `ota boot <partition>`: selects the image the module starts next time.
  Future<OtaCommandResult> selectBootPartition(String partition) async {
    final response =
        await _channel.send('ota boot $partition', timeout: _timeout);
    if (response == null) return const OtaCommandResult(false, '');
    return OtaCommandResult(!looksLikeError(response), response.trim());
  }

  /// `module reset`. The module drops every connection as it goes down, so a
  /// missing reply counts as accepted; a reset that was never sent does not.
  Future<bool> reboot() async {
    final (:sent, :reply) = await _channel.sendTracked('module reset',
        timeout: const Duration(seconds: 5));
    return sent && (reply == null || !looksLikeError(reply));
  }

  /// Starts the module's download-and-flash task and follows it to the end.
  OtaFlashMonitor autoFlash({bool force = false}) {
    final vehicleId = provider.isDirectMode ? provider.activeVehicle?.id : null;
    return OtaFlashMonitor(
        channel: _channel,
        notifications: provider.newNotificationStream,
        force: force,
        linkIsModule: () => vehicleId != null &&
            provider.isDirectMode &&
            provider.activeVehicle?.id == vehicleId,
    );
  }

  /// The firmware reports failures as an output line, not a status code.
  static bool looksLikeError(String output) => looksLikeShellError(output);
}

/// The reply to a one-shot command: whether the module accepted it, and its
/// own words.
class OtaCommandResult {
  final bool ok;
  final String output;
  const OtaCommandResult(this.ok, this.output);
}

/// One firmware image slot on the module: `factory`, `ota_0` or `ota_1`.
class OtaImage {
  final String partition;
  final String version;
  const OtaImage(this.partition, this.version);

  @override
  String toString() => '$partition: $version';
}

/// The `Status:` line `ota status` prints while a flash is in progress.
class OtaFlashProgress {
  /// The firmware's own text, e.g. `OTA Auto Flash: Downloading OTA image...`.
  final String text;

  /// The bracketed percentage, when the firmware knows the image size.
  final int? percent;

  const OtaFlashProgress(this.text, this.percent);

  @override
  String toString() => percent == null ? text : '$text ($percent%)';
}

/// The parsed answer of `ota status`.
class OtaStatus {
  final String? hardware;

  /// `m.version` in full: `3.3.006-cs24/ota_1/edge (build idf v5.0.7 …)`.
  final String? firmware;
  final String? partitionType;
  final String? runningPartition;
  final String? bootPartition;
  final List<OtaImage> images;

  /// The first line of the server's `ovms3.ver`, or null when the module did
  /// not ask (`nocheck`), has no network, or the server did not answer.
  final String? serverVersion;

  /// The firmware's own verdict (`buildverscmp`), not a string compare.
  final bool updateAvailable;

  /// The rest of `ovms3.ver`. Empty when there is none.
  final String changelog;

  /// Non-null while a flash is running.
  final OtaFlashProgress? flash;

  /// The module has no OTA component, or the command is not known.
  final bool unsupported;

  /// The update server answered, but not with a version: the firmware checks
  /// only the status code, so an HTML page sent with a 200 is reported as the
  /// available version.
  final bool serverAnswerInvalid;

  const OtaStatus({
    this.hardware,
    this.firmware,
    this.partitionType,
    this.runningPartition,
    this.bootPartition,
    this.images = const [],
    this.serverVersion,
    this.updateAvailable = false,
    this.changelog = '',
    this.flash,
    this.unsupported = false,
    this.serverAnswerInvalid = false,
  });

  /// `3.3.006-cs24` out of `3.3.006-cs24/ota_1/edge (build …)`.
  String? get shortVersion {
    final full = firmware;
    if (full == null) return null;
    final head = full.split(' ').first;
    return head.split('/').first;
  }

  /// The tag the running image was built from: the third `/` field of
  /// `m.version`, and the firmware's default for `ota tag`.
  String? get buildTag {
    final full = firmware;
    if (full == null) return null;
    final parts = full.split(' ').first.split('/');
    return parts.length >= 3 && parts[2].isNotEmpty ? parts[2] : null;
  }

  /// Whether the answer held nothing usable.
  bool get isEmpty => firmware == null && hardware == null && images.isEmpty;

  /// Whether a flashed image is waiting for a restart.
  bool get pendingReboot =>
      bootPartition != null &&
      runningPartition != null &&
      bootPartition != runningPartition;
}

/// Reads the text `ota status` prints.
///
/// Every line is `Label:<padding>value`, split at the first colon only: the
/// version carries a build time (`12:27:00`) and the flash status a second
/// label. The changelog is whatever follows the blank line after
/// `Server Available`, verbatim.
///
/// The firmware prints the second slot as `OTA_O image` (letter O); both
/// spellings are read.
OtaStatus parseOtaStatus(String output) {
  if (OvmsOtaService.looksLikeError(output) &&
      (output.contains('Unrecognised command') ||
          output.contains('Unknown command'))) {
    return const OtaStatus(unsupported: true);
  }

  final lines = const LineSplitter().convert(output);
  String? hardware, firmware, partitionType, running, boot, serverVersion;
  var updateAvailable = false;
  OtaFlashProgress? flash;
  final images = <OtaImage>[];
  var changelogStart = -1;

  final labelled = RegExp(r'^\s*([A-Za-z_][A-Za-z_0-9 ]*?):\s+(.*?)\s*$');
  for (var i = 0; i < lines.length; i++) {
    final match = labelled.firstMatch(lines[i]);
    if (match == null) continue;
    final label = match.group(1)!.trim();
    final value = match.group(2)!;
    switch (label) {
      case 'Hardware':
        hardware = value;
      case 'Firmware':
        firmware = value;
      case 'Partition type':
        partitionType = value;
      case 'Running partition':
        running = value;
      case 'Boot partition':
        boot = value;
      case 'Status':
        final pct = RegExp(r'\((\d+)%\)\s*$').firstMatch(value);
        flash = OtaFlashProgress(
          pct == null ? value : value.substring(0, pct.start).trimRight(),
          pct == null ? null : int.tryParse(pct.group(1)!),
        );
      case 'Factory image':
        images.add(OtaImage('factory', value));
      case 'OTA_O image':
      case 'OTA_0 image':
        images.add(OtaImage('ota_0', value));
      case 'OTA_1 image':
        images.add(OtaImage('ota_1', value));
      case 'Server Available':
        final paren = value.indexOf(' (');
        serverVersion = paren < 0 ? value : value.substring(0, paren);
        updateAvailable = value.contains('(is newer)');
        changelogStart = i + 1;
    }
    if (changelogStart >= 0) break;
  }

  var changelog = '';
  if (changelogStart >= 0 && changelogStart < lines.length) {
    changelog = lines.sublist(changelogStart).join('\n').trim();
  }

  // E.g. `3.3.006`, `3.3.006-cs32`, `3.3.005-12-gabcdef`. The firmware never
  // checks the shape itself.
  final serverAnswerInvalid = serverVersion != null &&
      serverVersion.isNotEmpty &&
      !isFirmwareVersion(serverVersion);

  return OtaStatus(
    hardware: hardware,
    firmware: firmware,
    partitionType: partitionType,
    runningPartition: running,
    bootPartition: boot,
    images: images,
    serverVersion:
        serverVersion == null || serverVersion.isEmpty || serverAnswerInvalid
            ? null
            : serverVersion,
    updateAvailable: updateAvailable && !serverAnswerInvalid,
    changelog: serverAnswerInvalid ? '' : changelog,
    flash: flash,
    serverAnswerInvalid: serverAnswerInvalid,
  );
}

/// Whether [value] is shaped like a firmware version.
bool isFirmwareVersion(String value) =>
    RegExp(r'^\d+\.\d+[A-Za-z0-9._+-]*$').hasMatch(value.trim());

/// The update source and switches the firmware's own setup page offers.
class OtaSettings {
  /// Empty means the firmware's built-in default ([OvmsOtaService.defaultServerFor]).
  final String server;

  /// Empty means the tag the running image was built from.
  final String tag;

  /// `auto ota`: the nightly check-and-flash.
  final bool autoUpdate;

  /// `ota auto.allow.modem`: whether a flash may run over cellular. Also gates
  /// a flash started from here.
  final bool allowModem;

  /// `ota auto.hour`: the hour the nightly update runs, in the module's local
  /// time. Empty means [defaultAutoHour].
  final String autoHour;

  /// What `OvmsOTA::Ticker600` uses when `auto.hour` is absent.
  static const int defaultAutoHour = 2;

  /// `ota fallback.enable`: the firmware trial after a flash (`ovms_boot.cpp`,
  /// only firmware with the fallback boot). A new image that crashes
  /// [fallbackCrashes] times within [fallbackValidate] seconds of uptime boots
  /// the previous one again. Default on.
  final bool fallbackEnabled;

  /// `ota fallback.crashes`; empty means [defaultFallbackCrashes], 0 or less
  /// never falls back.
  final String fallbackCrashes;

  /// `ota fallback.validate` in seconds; empty, 0 or less means
  /// [defaultFallbackValidate] (`FWTRIAL_DEF_VALIDATE`).
  final String fallbackValidate;

  /// `ota auto.rejected`: `<version>|<size>` of an image the auto update will
  /// not fetch again (refused signature, or crashed in its trial). Written by
  /// the firmware; removing it allows the image again.
  final String rejected;

  static const int defaultFallbackCrashes = 3;
  static const int defaultFallbackValidate = 600;

  /// The version part of [rejected], or null when nothing is rejected.
  String? get rejectedVersion {
    if (rejected.isEmpty) return null;
    final bar = rejected.indexOf('|');
    return bar < 0 ? rejected : rejected.substring(0, bar);
  }

  const OtaSettings({
    required this.server,
    required this.tag,
    required this.autoUpdate,
    required this.allowModem,
    this.autoHour = '',
    this.fallbackEnabled = true,
    this.fallbackCrashes = '',
    this.fallbackValidate = '',
    this.rejected = '',
  });

  OtaSettings copyWith({
    String? server,
    String? tag,
    bool? autoUpdate,
    bool? allowModem,
    String? autoHour,
    bool? fallbackEnabled,
    String? fallbackCrashes,
    String? fallbackValidate,
    String? rejected,
  }) =>
      OtaSettings(
        server: server ?? this.server,
        tag: tag ?? this.tag,
        autoUpdate: autoUpdate ?? this.autoUpdate,
        allowModem: allowModem ?? this.allowModem,
        autoHour: autoHour ?? this.autoHour,
        fallbackEnabled: fallbackEnabled ?? this.fallbackEnabled,
        fallbackCrashes: fallbackCrashes ?? this.fallbackCrashes,
        fallbackValidate: fallbackValidate ?? this.fallbackValidate,
        rejected: rejected ?? this.rejected,
      );
}

enum OtaFlashOutcomeKind {
  /// The command could not be sent, or the module refused it outright.
  notStarted,

  /// The module flashed the image and is restarting into it.
  succeeded,

  /// The task ran and gave up; see [OtaFlashOutcome.message].
  failed,

  /// The task quit before it reported progress: on cellular without
  /// permission, without a reachable server, or with nothing newer to fetch.
  neverStarted,

  /// The module stopped answering mid-flash.
  lostContact,

  /// The module kept answering but its progress did not move for
  /// [OtaFlashMonitor.stallTimeout], e.g. a download on a dead uplink. The task
  /// keeps running; no command stops it.
  stalled,

  /// [OtaFlashMonitor.cancel] was called.
  cancelled,

  /// The module downloaded the image and refused to boot it: bad signature,
  /// older than the running firmware, or without a version (the fork's
  /// `AutoFlash`). The boot partition is unchanged;
  /// [OtaFlashOutcome.rejection] says which.
  rejected,
}

/// Why the module refused an image it had already received.
enum OtaRejection {
  /// `esp_ota_end` failed the image check: unsigned, badly signed or corrupt,
  /// which the firmware cannot tell apart (`ESP_ERR_OTA_VALIDATE_FAILED`).
  /// Forcing does not help.
  signature,

  /// Older than the running firmware, or no version to compare
  /// (`ota_version_install_allowed`). Forcing installs it.
  version,
}

/// Reads the reason out of the module's words: the `ota.update` alert of
/// `AutoFlash` or the error text of the upload (`StreamFlashFinish`).
OtaRejection? otaRejectionOf(String text) {
  final t = text.toLowerCase();
  if (t.contains('signature') || t.contains('image validation failed')) {
    return OtaRejection.signature;
  }
  if (t.contains('refusing downgrade') ||
      t.contains('cannot determine the firmware version')) {
    return OtaRejection.version;
  }
  return null;
}

class OtaFlashOutcome {
  final OtaFlashOutcomeKind kind;

  /// The module's own words, if any: a notification text or the reply to the
  /// trigger command.
  final String message;

  const OtaFlashOutcome(this.kind, [this.message = '']);

  bool get succeeded => kind == OtaFlashOutcomeKind.succeeded;

  /// Why a [OtaFlashOutcomeKind.rejected] image was refused, if the module's
  /// words say so.
  OtaRejection? get rejection =>
      kind == OtaFlashOutcomeKind.rejected ? otaRejectionOf(message) : null;

  @override
  String toString() => 'OtaFlashOutcome($kind, $message)';
}

/// Follows one `ota flash auto` run from the trigger to the module's restart.
///
/// The task is autonomous and restarts the module five seconds after success.
/// This polls the `Status:` line and listens to the `ota.update`
/// notifications; the first definitive sign decides:
///
///  * The status line disappears: the task ended or is about to. `AutoFlash`
///    clears it before `esp_ota_set_boot_partition`, which validates the image
///    for seconds, so this looks like a failure at first. A moved boot
///    partition, a notification or a restart is success; nothing moved for
///    [settleTimeout] is failure.
///  * "has been updated" is success, "Connect to WIFI" the modem refusal.
///  * No status line within [startTimeout]: the task quit before the download.
///  * No answer after "Finalising" is the restart; earlier, a lost link.
///  * An unchanged status line for [stallTimeout] is a hanging download, since
///    every failure path clears the line.
class OtaFlashMonitor {
  OtaFlashMonitor({
    required OvmsCommandChannel channel,
    required this.force,
    this.linkIsModule = _never,
    Stream<OvmsNotification>? notifications,
    this.pollInterval = const Duration(seconds: 2),
    this.startTimeout = const Duration(seconds: 60),
    this.stallTimeout = const Duration(minutes: 5),
    this.settleTimeout = const Duration(seconds: 20),
    this.unansweredPolls = 3,
  })  : _channel = channel,
        _notifications = notifications;

  final OvmsCommandChannel _channel;
  final Stream<OvmsNotification>? _notifications;
  final bool force;

  /// Whether the app still talks to the module itself (direct link), so that
  /// losing the link means losing the module. A callback, because the user may
  /// switch car or transport meanwhile.
  final bool Function() linkIsModule;
  static bool _never() => false;
  final Duration pollInterval;

  /// How long the first `Status:` line may take: the task first asks the update
  /// server for its version and the image size, over the module's own uplink.
  final Duration startTimeout;

  /// How long the status line may stand still (same text and percentage) before
  /// the run counts as [OtaFlashOutcomeKind.stalled]. The longest healthy
  /// silence, the partition erase under "Preparing", is well under a minute.
  final Duration stallTimeout;

  /// How long a vanished status line with an unmoved boot partition is given
  /// before it counts as failure. A success passes through the same state for
  /// seconds: the firmware clears the line, validates the image again, and only
  /// then moves the partition.
  final Duration settleTimeout;

  /// Consecutive polls without an answer before the link counts as lost.
  final int unansweredPolls;

  static const Duration _timeout = Duration(seconds: 15);

  final _done = Completer<OtaFlashOutcome>();
  StreamSubscription<OvmsNotification>? _subscription;
  bool _cancelled = false;

  /// The last progress the module reported.
  OtaFlashProgress? lastProgress;

  /// When [lastProgress] last changed.
  DateTime? _lastProgressAt;

  /// Called on every change of [lastProgress].
  void Function(OtaFlashProgress progress)? onProgress;

  /// Stops watching. The module's task goes on; no command stops it.
  void cancel() {
    _cancelled = true;
    _finish(const OtaFlashOutcome(OtaFlashOutcomeKind.cancelled));
  }

  void _finish(OtaFlashOutcome outcome) {
    if (_done.isCompleted) return;
    _subscription?.cancel();
    _subscription = null;
    _done.complete(outcome);
  }

  /// Runs the whole flash. Resolves exactly once.
  Future<OtaFlashOutcome> run() async {
    _subscription = _notifications?.listen(_onNotification);
    unawaited(_drive());
    return _done.future;
  }

  /// Whether a notification comes from the OTA task.
  ///
  /// MQTT and the direct link carry the subtype in the topic
  /// (`notify/info/ota.update`); a V2 `P` record has none, so the text is
  /// matched too. Every `AutoFlash` message starts with "New firmware",
  /// "New OTA firmware", "OTA firmware" or "OTA update".
  static bool isOtaNotification(OvmsNotification notification) =>
      notification.fullTopic.contains('ota.update') ||
      RegExp(r'^(New (OTA )?firmware|OTA (firmware|update))\b')
          .hasMatch(notification.message.trim());

  void _onNotification(OvmsNotification notification) {
    if (!isOtaNotification(notification)) return;
    final text = notification.message.trim();
    if (text.contains('has been updated')) {
      _finish(OtaFlashOutcome(OtaFlashOutcomeKind.succeeded, text));
    } else if (text.contains('Connect to WIFI')) {
      _finish(OtaFlashOutcome(OtaFlashOutcomeKind.neverStarted, text));
    } else if (text.contains(' rejected: ')) {
      // Without this the settle window would run out on a bare "failed": the
      // status is already cleared and the boot partition stays.
      _finish(OtaFlashOutcome(OtaFlashOutcomeKind.rejected, text));
    } else if (text.contains(' failed: ')) {
      _finish(OtaFlashOutcome(OtaFlashOutcomeKind.failed, text));
    } else if (text.contains('being downloaded')) {
      _report(OtaFlashProgress(text, null));
    }
  }

  void _report(OtaFlashProgress progress) {
    final last = lastProgress;
    if (last != null &&
        last.text == progress.text &&
        last.percent == progress.percent) {
      return;
    }
    lastProgress = progress;
    _lastProgressAt = DateTime.now();
    onProgress?.call(progress);
  }

  Future<void> _drive() async {
    final trigger = await _channel.send(
        force ? 'ota flash auto force' : 'ota flash auto',
        timeout: _timeout);
    if (_done.isCompleted) return;
    if (trigger == null) {
      _finish(const OtaFlashOutcome(OtaFlashOutcomeKind.notStarted));
      return;
    }
    if (!trigger.contains('Triggering')) {
      _finish(OtaFlashOutcome(OtaFlashOutcomeKind.notStarted, trigger.trim()));
      return;
    }

    final started = DateTime.now();
    var sawStatus = false;
    var unanswered = 0;

    /// When the status line was first seen gone with the boot partition
    /// unmoved; null while it is showing.
    DateTime? settlingSince;
    while (!_done.isCompleted) {
      await Future<void>.delayed(pollInterval);
      if (_done.isCompleted || _cancelled) return;

      final (:sent, :reply) =
          await _channel.sendTracked('ota status nocheck', timeout: _timeout);
      if (_done.isCompleted || _cancelled) return;

      if (reply == null) {
        unanswered++;
        final last = lastProgress;
        // The module restarts five seconds after the flash, last reporting the
        // finalising step. Only a poll that was sent counts: an unsent one says
        // nothing about the module, except on the direct link, which the
        // restart itself ends.
        if ((sent || linkIsModule()) &&
            sawStatus &&
            last != null &&
            (last.text.contains('Finalising') ||
                last.text.contains('Setting boot') ||
                (last.percent ?? 0) >= 100)) {
          _finish(const OtaFlashOutcome(OtaFlashOutcomeKind.succeeded));
          return;
        }
        if (unanswered >= unansweredPolls) {
          _finish(const OtaFlashOutcome(OtaFlashOutcomeKind.lostContact));
          return;
        }
        continue;
      }
      unanswered = 0;

      final status = parseOtaStatus(reply);
      final flash = status.flash;
      if (flash != null) {
        sawStatus = true;
        settlingSince = null;
        _report(flash);
        final since = _lastProgressAt;
        if (since != null &&
            DateTime.now().difference(since) >= stallTimeout) {
          _finish(OtaFlashOutcome(
              OtaFlashOutcomeKind.stalled, lastProgress.toString()));
          return;
        }
        continue;
      }
      if (sawStatus) {
        // The status line is gone. A moved boot partition means success; an
        // unmoved one only counts as failure after [settleTimeout], because the
        // firmware clears the line before it validates the image and moves the
        // partition.
        if (status.pendingReboot) {
          _finish(const OtaFlashOutcome(OtaFlashOutcomeKind.succeeded));
          return;
        }
        final since = settlingSince ??= DateTime.now();
        if (DateTime.now().difference(since) >= settleTimeout) {
          _finish(const OtaFlashOutcome(OtaFlashOutcomeKind.failed));
          return;
        }
        continue;
      }
      if (DateTime.now().difference(started) >= startTimeout) {
        _finish(const OtaFlashOutcome(OtaFlashOutcomeKind.neverStarted));
        return;
      }
    }
  }
}

/// What the module answered to an upload.
class OtaUploadResult {
  final bool ok;

  /// Null when no HTTP answer arrived at all.
  final int? statusCode;

  /// The module's text, or a description of why there is none.
  final String message;

  /// [OtaFirmwareUploader.cancel] was called before an answer came.
  final bool cancelled;

  const OtaUploadResult({
    required this.ok,
    required this.statusCode,
    required this.message,
    this.cancelled = false,
  });

  /// The module answered with a login form or a 401: it wants its password.
  bool get unauthorized => statusCode == 401 || statusCode == 403;

  /// Nothing came back before the deadline: a lost link, or a firmware without
  /// the upload endpoint, which consumes the request and never answers.
  bool get noAnswer => statusCode == null && !cancelled;

  /// Why the module refused the image it received (`StreamFlashFinish` answers
  /// 500 with its reason); null for any other failure.
  OtaRejection? get rejection =>
      ok || statusCode == null ? null : otaRejectionOf(message);
}

/// Streams an `ovms3.bin` to `POST /api/firmware/upload` on the module.
///
/// The firmware writes the multipart stream straight into the next OTA
/// partition (`HttpFirmwareUpload` → `OvmsOTA::StreamFlash*`); a 200 means the
/// image is flashed and selected for the next boot.
///
///  * `?size=` is the image size: the module erases only that much, and rejects
///    at once what does not fit.
///  * The password goes as `?apikey=`: `AuthorizeMultipart` reads only the
///    query string.
///
/// Uses `dart:io`'s client, not `package:http`: a `flush` per chunk resolves
/// once it is handed to the socket, which drives the progress bar.
class OtaFirmwareUploader {
  OtaFirmwareUploader({HttpClient Function()? clientFactory})
      : _clientFactory = clientFactory ?? HttpClient.new;

  final HttpClient Function() _clientFactory;
  HttpClientRequest? _request;
  bool _cancelled = false;

  /// First byte of the ESP32 image header; any other file is no firmware image.
  static const int espImageMagic = 0xE9;

  static bool looksLikeEspImage(List<int> head) =>
      head.isNotEmpty && head.first == espImageMagic;

  /// Whether [version] (`m.version`) is a build from before `b905c13a7`
  /// (June 2026), whose firmware page ran the update-server check inside the
  /// request: [probeSupport] would block the module's web server. Such builds
  /// have no upload either (`644e94258`, July 2026), so the answer is "no".
  ///
  /// Both commits sit after the 3.3.006 tag, so the release number is not
  /// enough. The commit count of `git describe` (`3.3.006-76-gb905c13a7`)
  /// decides: below [_inRequestCheckRemovedAt] the build cannot contain the
  /// fix, on either firmware line; at or above it the module is asked.
  ///
  /// The count is only trusted on 3.3.006: a clone lacking later tags describes
  /// new commits from an old one (`3.3.002-2462-g644e94258`). Without a count
  /// the release number decides, for an exact tag (`3.3.005`,
  /// `3.3.006-dirty`) on both lines and for a self-given name
  /// (`3.3.005-cs20`) on the original only, since the fork's CI names builds
  /// itself. A fork build older than the marker (January 2026) reads as the
  /// original, which gives the right answer.
  ///
  /// [line] is the firmware line where the caller knows it apart from
  /// [version]; null reads it off [version].
  static bool predatesUpload(String? version, {ModuleFirmware? line}) {
    if (version == null) return false;
    final release = _releasePrefix.firstMatch(version);
    if (release == null) return false;
    final order = _compareRelease(_releaseOf(release), _uploadRelease);
    final counted = _describeCount.firstMatch(version);
    if (counted != null) {
      if (order != 0) return false;
      return int.parse(counted.group(1)!) < _inRequestCheckRemovedAt;
    }
    // The 3.3.006 tag itself is a count of 0.
    if (_exactTag.hasMatch(version)) return order <= 0;
    if ((line ?? moduleFirmwareFromVersion(version)) !=
        ModuleFirmware.original) {
      return false;
    }
    return order < 0;
  }

  /// The release whose tag both commits follow.
  static const List<int> _uploadRelease = [3, 3, 6];

  /// The count in `git describe --tags` of `b905c13a7`: `3.3.006-76-g…`.
  static const int _inRequestCheckRemovedAt = 76;

  /// Captures the commits since the tag, e.g. in `3.3.006-76-gb905c13a7`.
  static final RegExp _describeCount =
      RegExp(r'^\s*\d+\.\d+\.\d+-(\d+)-g[0-9a-f]+');

  /// A tag itself, `3.3.006` or `3.3.006-dirty`, then the `/partition` that
  /// `GetOVMSVersion` appends or the end.
  static final RegExp _exactTag =
      RegExp(r'^\s*\d+\.\d+\.\d+(?:-dirty)?(?=/|\s|$)');
  static final RegExp _releasePrefix = RegExp(r'^\s*(\d+)\.(\d+)\.(\d+)');

  static List<int> _releaseOf(RegExpMatch m) =>
      [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];

  static int _compareRelease(List<int> a, List<int> b) {
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i].compareTo(b[i]);
    }
    return 0;
  }

  /// Whether the firmware has `POST /api/firmware/upload`, or null when that
  /// cannot be told.
  ///
  /// Version and firmware line do not decide it, and a POST to a firmware
  /// without it is buffered whole in RAM and never answered. The firmware page
  /// carries the upload's URL exactly when the handler exists
  /// (`web_cfg_firmware.cpp`). Anything but that page (login form, error, no
  /// answer) is null, and the upload is then offered.
  Future<bool?> probeSupport({
    required String host,
    String? apiKey,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final client = _clientFactory()..connectionTimeout = timeout;
    try {
      final uri = Uri.http(host, '/cfg/firmware', {
        if (apiKey != null && apiKey.isNotEmpty) 'apikey': apiKey,
      });
      final request = await client.getUrl(uri).timeout(timeout);
      _addRelayHeaders(request, host);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        // Bounded: an error page streamed without end must not hold the probe.
        await response.drain<void>().timeout(timeout);
        return null;
      }
      final body = await response
          .transform(const Utf8Decoder(allowMalformed: true))
          .join()
          .timeout(timeout);
      if (body.contains('/api/firmware/upload')) return true;
      if (body.contains('Firmware setup')) return false;
      return null;
    } catch (e) {
      // Never `$e`: it carries the request's URI with the module password in
      // the query ([transportErrorText]).
      traceLog('OTA', 'upload probe failed: ${transportErrorText(e)}');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Aborts the request. The module discards a flash whose upload breaks off.
  void cancel() {
    _cancelled = true;
    _request?.abort();
  }

  /// The relay's secret when [host] is the loopback relay. The request must be
  /// the only one on its connection: the relay checks the first head alone.
  static void _addRelayHeaders(HttpClientRequest request, String host) {
    request.persistentConnection = false;
    WifiConnectService.relayHeadersFor(host).forEach(request.headers.set);
  }

  /// Sends [data] (exactly [size] bytes) and returns the module's answer.
  ///
  /// [fileName] only labels the multipart part and is reduced to what a header
  /// can carry; a quote or line break would end the header early.
  /// [onProgress] gets the bytes handed to the socket so far.
  /// [responseTimeout] bounds the wait after the last byte, during which the
  /// module validates the image.
  /// [stallTimeout] bounds each wait for the socket to take the next chunk: if
  /// the module stops reading, `flush()` never returns. Generous, because the
  /// module erases the partition before it reads the body.
  Future<OtaUploadResult> upload({
    required String host,
    String? apiKey,
    required Stream<List<int>> data,
    required int size,
    bool force = false,
    String fileName = 'ovms3.bin',
    void Function(int sent, int total)? onProgress,
    Duration connectTimeout = const Duration(seconds: 10),
    Duration responseTimeout = const Duration(seconds: 90),
    Duration stallTimeout = const Duration(seconds: 90),
  }) async {
    final boundary =
        '----ovmsconnect${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
    final partName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final head = utf8.encode('--$boundary\r\n'
        'Content-Disposition: form-data; name="file"; filename="$partName"\r\n'
        'Content-Type: application/octet-stream\r\n\r\n');
    final tail = utf8.encode('\r\n--$boundary--\r\n');

    final query = <String, String>{
      'size': '$size',
      // Accept an older image too (the module's "Allow downgrade").
      if (force) 'force': '1',
      if (apiKey != null && apiKey.isNotEmpty) 'apikey': apiKey,
    };
    final uri = Uri.http(host, '/api/firmware/upload', query);
    traceLog('OTA', 'POST ${uri.replace(queryParameters: {'size': '$size', if (force) 'force': '1'})} '
        '(${apiKey != null && apiKey.isNotEmpty ? 'with' : 'without'} apikey, '
        '$size bytes)');

    final client = _clientFactory()..connectionTimeout = connectTimeout;
    try {
      final request = await client.postUrl(uri);
      _request = request;
      if (_cancelled) {
        request.abort();
        return _cancelledResult;
      }
      request.headers.set(HttpHeaders.contentTypeHeader,
          'multipart/form-data; boundary=$boundary');
      request.headers.set(HttpHeaders.connectionHeader, 'close');
      _addRelayHeaders(request, host);
      request.contentLength = head.length + size + tail.length;
      request.add(head);
      var sent = 0;
      await for (final chunk in data) {
        if (_cancelled) {
          request.abort();
          return _cancelledResult;
        }
        request.add(chunk);
        try {
          await request.flush().timeout(stallTimeout);
        } on TimeoutException {
          // Aborted, because the socket is still open and the flush still
          // waiting on it.
          request.done.ignore();
          request.abort();
          traceLog('OTA',
              '  -> the module stopped taking the image at $sent of $size bytes');
          return const OtaUploadResult(
              ok: false,
              statusCode: null,
              message: 'The module stopped taking the image');
        }
        sent += chunk.length;
        onProgress?.call(sent, size);
      }
      if (sent != size) {
        request.abort();
        return OtaUploadResult(
          ok: false,
          statusCode: null,
          message: 'File changed while it was being read ($sent of $size bytes)',
        );
      }
      request.add(tail);
      final response = await request.close().timeout(responseTimeout);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(responseTimeout);
      final text = body.trim();
      traceLog('OTA', '  -> HTTP ${response.statusCode}: ${_firstLine(text)}');
      // A module that wants a password serves its login form with a 200.
      if (response.statusCode == 200 &&
          text.contains('<form') &&
          text.contains('/login')) {
        return const OtaUploadResult(
            ok: false, statusCode: 401, message: 'Unauthorized');
      }
      return OtaUploadResult(
        ok: response.statusCode == 200,
        statusCode: response.statusCode,
        message: text,
      );
    } on TimeoutException {
      traceLog('OTA', '  -> no answer from the module');
      return const OtaUploadResult(
          ok: false, statusCode: null, message: 'No answer from the module');
    } catch (e) {
      // `abort()` surfaces as an HttpException on the pending futures.
      if (_cancelled) return _cancelledResult;
      // Never the exception itself: its URI carries `?apikey=`.
      final reason = transportErrorText(e);
      traceLog('OTA', '  -> failed: $reason');
      return OtaUploadResult(ok: false, statusCode: null, message: reason);
    } finally {
      _request = null;
      client.close(force: true);
    }
  }

  static const OtaUploadResult _cancelledResult = OtaUploadResult(
      ok: false, statusCode: null, message: 'Cancelled', cancelled: true);

  static String _firstLine(String text) {
    final line = const LineSplitter().convert(text).firstWhere(
          (l) => l.trim().isNotEmpty,
          orElse: () => '<no output>',
        );
    return line.length > 120 ? '${line.substring(0, 120)}…' : line;
  }
}
