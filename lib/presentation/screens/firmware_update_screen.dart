import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/direct_connection_service.dart';
import 'package:ovms_connect/core/services/module_shell.dart'
    show idfMajorFromVersion, parseFirmwareInt;
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/services/ovms_ota_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';

/// The module's firmware: what is installed, what the update server offers,
/// and the three ways of changing it.
///
/// Two go through the module's own OTA task and work on every transport, since
/// the module downloads over its own uplink. The third uploads a file from the
/// phone to the module's web server and needs the direct link; elsewhere the
/// section says so instead of being hidden.
///
/// After an auto-flash the module restarts by itself five seconds after writing
/// the image; after an upload it keeps running until told to restart, so only
/// that card ends in a restart button.
class FirmwareUpdateScreen extends StatefulWidget {
  const FirmwareUpdateScreen({
    super.key,
    @visibleForTesting this.service,
    @visibleForTesting this.uploaderFactory,
  });

  /// Replaces the provider-backed service in tests.
  final OvmsOtaService? service;

  /// Replaces the real HTTP client in tests.
  final OtaFirmwareUploader Function()? uploaderFactory;

  @override
  State<FirmwareUpdateScreen> createState() => _FirmwareUpdateScreenState();
}

enum _JobKind { autoFlash, upload }

/// One flash in progress or just finished, as the progress card shows it.
class _FlashJob {
  _FlashJob(this.kind);

  final _JobKind kind;
  String text = '';

  /// Null draws an indeterminate bar.
  double? fraction;
  bool done = false;
  bool ok = false;
  String? outcome;

  /// The module's own words about the outcome, when it had any.
  String? detail;

  /// An upload the module refused as older than the running firmware, or as
  /// having no version; it may be sent again with `force=1`.
  XFile? forceRetry;

  /// An uploaded image waits for a restart; a downloaded one does not.
  bool get offersReboot => done && ok && kind == _JobKind.upload;
  bool get isUploading => kind == _JobKind.upload && !done;
}

class _FirmwareUpdateScreenState extends State<FirmwareUpdateScreen> {
  late final OvmsOtaService _service =
      widget.service ?? OvmsOtaService(context.read<OvmsDataProvider>());

  OtaStatus? _status;
  OtaSettings? _settings;
  bool _loading = true;
  bool _checking = false;

  /// Whether a server check has run since the screen opened; until then the
  /// "available" row says "not checked", not "unreachable".
  bool _checked = false;

  /// Whether the firmware has the upload endpoint. Asked on the direct link
  /// only; null until answered or when it cannot be told
  /// ([OtaFirmwareUploader.probeSupport]).
  bool? _uploadSupported;
  bool _moduleSilent = false;

  /// `m.version` as stated by the module on this visit; null until it answers.
  String? _statedVersion;

  _FlashJob? _job;
  OtaFlashMonitor? _monitor;
  OtaFirmwareUploader? _uploader;

  /// Whether the one-off hint is up: the image list, and the upload button or
  /// the sentence that replaces it off the direct link. Decided after the first
  /// status; a module that does not answer leaves the hint for later.
  bool _showHint = false;
  final GlobalKey _imagesKey = GlobalKey();
  final GlobalKey _uploadCardKey = GlobalKey();
  final GlobalKey _uploadButtonKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Marked as seen when shown, not when dismissed.
  Future<void> _maybeShowHint() async {
    final status = _status;
    if (status == null || status.unsupported || _job != null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.firmwareUpdate)) return;
    setState(() => _showHint = true);
    await FeatureHintStore.markSeen(prefs, FeatureHint.firmwareUpdate);
  }

  List<FeatureHintStep> _hintSteps(AppLocalizations l10n, bool direct) => [
        if (_status?.images.isNotEmpty ?? false)
          FeatureHintStep(
            target: _imagesKey,
            title: l10n.firmware_sectionImages,
            text: l10n.firmwareHint_images,
          ),
        // Without upload support there is no button, so the step points at the
        // card that explains why.
        if (!direct)
          FeatureHintStep(
            target: _uploadCardKey,
            title: l10n.firmware_sectionUpload,
            text: l10n.firmwareHint_uploadNeedsDirect,
          )
        else if (_uploadSupported == false)
          FeatureHintStep(
            target: _uploadCardKey,
            title: l10n.firmware_sectionUpload,
            text: l10n.firmware_uploadUnsupported,
          )
        else
          FeatureHintStep(
            target: _uploadButtonKey,
            title: l10n.firmware_sectionUpload,
            text: l10n.firmwareHint_uploadDirect,
          ),
      ];

  @override
  void dispose() {
    _monitor?.cancel();
    _uploader?.cancel();
    super.dispose();
  }

  /// Loads the quick status first (`nocheck` does not touch the network), then
  /// the settings, then the server check.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _moduleSilent = false;
    });
    final status = await _service.status(checkServer: false);
    if (!mounted) return;
    final settings = status == null ? null : await _service.settings();
    if (!mounted) return;
    setState(() {
      _status = status;
      _settings = settings ?? _settings;
      _moduleSilent = status == null;
      _loading = false;
    });
    // Not awaited here: the server check below can already take most of a
    // minute.
    final versionAsked = status != null && _statedVersion == null
        ? _askVersion()
        : Future<void>.value();
    unawaited(versionAsked.then((_) => _probeUpload()));
    // Before the server check, which can take most of a minute.
    await _maybeShowHint();
    if (!mounted) return;
    if (status != null && !status.unsupported) await _check();
  }

  /// The firmware line, which decides the default update server and the tags.
  ///
  /// Read from [_runningVersion], never from the `m/version` metric, which may
  /// be cached from before a reflash. Null while the module has not answered;
  /// then neither line's server is named.
  ModuleFirmware? get _firmware {
    final version = _runningVersion;
    return version == null ? null : moduleFirmwareFromVersion(version);
  }

  /// The running version: the `Firmware:` line of the newest `ota status`
  /// (`m.version` in full, fork marker included; `OvmsOTA::GetStatus`), else the
  /// `m.version` stated on this visit. Never the cached metric.
  String? get _runningVersion => _status?.firmware ?? _statedVersion;

  /// Whether the running firmware has the fallback boot (`ota fallback.*`,
  /// `ovms_boot.cpp`): the fork's ESP-IDF 5 builds. False while unknown.
  bool get _hasFallbackBoot =>
      _firmware == ModuleFirmware.fork &&
      (idfMajorFromVersion(_runningVersion) ?? 0) >= 5;

  Future<void> _askVersion() async {
    final version = await _service.moduleVersion();
    if (!mounted || version == null) return;
    setState(() => _statedVersion = version);
  }

  Future<void> _probeUpload() async {
    if (!mounted) return;
    final provider = context.read<OvmsDataProvider>();
    if (!provider.isDirectMode || _uploadSupported != null) return;
    if (OtaFirmwareUploader.predatesUpload(_runningVersion, line: _firmware)) {
      setState(() => _uploadSupported = false);
      return;
    }
    final host = provider.directService.currentHost ??
        DirectConnectionService.defaultHost;
    final supported = await (widget.uploaderFactory ??
            OtaFirmwareUploader.new)()
        .probeSupport(host: host, apiKey: provider.activeVehicle?.moduleApiKey);
    if (!mounted) return;
    setState(() => _uploadSupported = supported);
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final status = await _service.status(checkServer: true);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _checked = true;
      if (status != null) {
        _status = status;
        _moduleSilent = false;
      } else {
        _moduleSilent = true;
      }
    });
  }

  Future<void> _install({required bool force}) async {
    final l10n = AppLocalizations.of(context)!;
    final version = _status?.serverVersion ?? '';
    final confirmed = await _confirm(
      title: l10n.firmware_installConfirmTitle(version),
      body: l10n.firmware_installConfirmBody,
      action: l10n.firmware_install,
    );
    if (!confirmed || !mounted) return;

    final job = _FlashJob(_JobKind.autoFlash)
      ..text = l10n.firmware_progressStarting;
    final monitor = _service.autoFlash(force: force)
      ..onProgress = (progress) {
        if (!mounted) return;
        setState(() {
          job.text = progress.toString();
          job.fraction =
              progress.percent == null ? null : progress.percent! / 100;
        });
      };
    _monitor?.cancel();
    setState(() {
      _job = job;
      _monitor = monitor;
    });

    final outcome = await monitor.run();
    if (!mounted || _job != job) return;
    // Without force, `AutoFlash` silently skips an image it refused before
    // (`ota auto.rejected`), which looks like a run that never started.
    final skippedAsRejected = !force &&
        version.isNotEmpty &&
        _settings?.rejectedVersion == version;
    setState(() {
      job.done = true;
      job.ok = outcome.succeeded;
      job.fraction = outcome.succeeded ? 1 : job.fraction ?? 0;
      job.outcome = switch (outcome.kind) {
        OtaFlashOutcomeKind.succeeded => l10n.firmware_outcomeSucceeded,
        OtaFlashOutcomeKind.notStarted => l10n.firmware_outcomeNotStarted,
        OtaFlashOutcomeKind.neverStarted when skippedAsRejected =>
          l10n.firmware_outcomeAlreadyRejected(version),
        OtaFlashOutcomeKind.neverStarted => l10n.firmware_outcomeNeverStarted,
        OtaFlashOutcomeKind.rejected
            when outcome.rejection == OtaRejection.version =>
          l10n.firmware_outcomeRejectedVersion,
        OtaFlashOutcomeKind.rejected => l10n.firmware_outcomeRejectedSignature,
        OtaFlashOutcomeKind.failed => l10n.firmware_outcomeFailed,
        OtaFlashOutcomeKind.lostContact => l10n.firmware_outcomeLostContact,
        OtaFlashOutcomeKind.stalled => l10n.firmware_outcomeStalled,
        OtaFlashOutcomeKind.cancelled => l10n.firmware_outcomeCancelled,
      };
      job.detail = outcome.message.isEmpty ? null : outcome.message;
      _monitor = null;
    });
    // The module enters a refused image into `ota auto.rejected`; show it.
    if (outcome.kind == OtaFlashOutcomeKind.rejected) {
      final settings = await _service.settings();
      if (!mounted || settings == null) return;
      setState(() => _settings = settings);
    }
  }

  /// Picks an image and sends it. [retry] sends the same file again with
  /// `force=1` after the module refused it, without picker or confirmation.
  Future<void> _upload({XFile? retry}) async {
    if (retry != null) return _sendUpload(retry, force: true);
    final l10n = AppLocalizations.of(context)!;
    final XFile? file;
    try {
      // Android filters by MIME type, desktop by extension, and iOS refuses a
      // group without uniform type identifiers. `.bin` is reported under
      // several MIME types, so all are listed.
      file = await openFile(acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Firmware',
          extensions: ['bin'],
          mimeTypes: [
            'application/octet-stream',
            'application/x-binary',
            'application/macbinary',
          ],
          uniformTypeIdentifiers: ['public.data'],
        ),
      ]);
    } catch (e) {
      appLog('FirmwareUpdateScreen: file picker failed: $e');
      return;
    }
    if (file == null || !mounted) return;

    final int size;
    final List<int> head;
    try {
      size = await file.length();
      head = await file
          .openRead(0, 4)
          .fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));
    } catch (e) {
      // A cloud file not on the phone, or one removed meanwhile.
      appLog('FirmwareUpdateScreen: ${file.name} unreadable: $e');
      if (mounted) _say(l10n.firmware_uploadFileGone(file.name), AppColors.danger);
      return;
    }
    if (!mounted) return;
    // The firmware's own size threshold for "an error page, not an image", and
    // the ESP image magic, which `esp_ota_write` would only reject after the
    // whole transfer.
    if (size < 1024 || !OtaFirmwareUploader.looksLikeEspImage(head)) {
      _say(l10n.firmware_uploadNotImage(file.name), AppColors.danger);
      return;
    }

    final confirmed = await _confirm(
      title: l10n.firmware_uploadConfirmTitle(file.name),
      body: l10n.firmware_uploadConfirmBody(
          (size / (1024 * 1024)).toStringAsFixed(1)),
      action: l10n.firmware_uploadAction,
    );
    if (!confirmed || !mounted) return;
    await _sendUpload(file, force: false);
  }

  Future<void> _sendUpload(XFile file, {required bool force}) async {
    final l10n = AppLocalizations.of(context)!;
    final int size;
    try {
      // A forced resend reads the file again; the picker's temporary copy may
      // be gone by then.
      size = await file.length();
    } catch (e) {
      appLog('FirmwareUpdateScreen: ${file.name} unreadable: $e');
      if (!mounted) return;
      setState(() => _job?.forceRetry = null);
      _say(l10n.firmware_uploadFileGone(file.name), AppColors.danger);
      return;
    }
    if (!mounted) return;
    final provider = context.read<OvmsDataProvider>();
    final host = provider.directService.currentHost ??
        DirectConnectionService.defaultHost;
    final apiKey = provider.activeVehicle?.moduleApiKey;

    final job = _FlashJob(_JobKind.upload)
      ..text = l10n.firmware_uploading
      ..fraction = 0;
    final uploader = (widget.uploaderFactory ?? OtaFirmwareUploader.new)();
    _uploader?.cancel();
    setState(() {
      _job = job;
      _uploader = uploader;
    });

    final result = await uploader.upload(
      host: host,
      apiKey: apiKey,
      data: file.openRead(),
      size: size,
      force: force,
      onProgress: (sent, total) {
        if (!mounted || _job != job) return;
        setState(() {
          if (sent >= total) {
            // Everything is sent; the module is validating the image.
            job.text = l10n.firmware_uploadFinalising;
            job.fraction = null;
          } else {
            job.fraction = sent / total;
            job.text =
                '${l10n.firmware_uploading} ${(sent * 100 / total).round()}%';
          }
        });
      },
    );
    if (!mounted || _job != job) return;
    setState(() {
      job.done = true;
      job.ok = result.ok;
      job.fraction = result.ok ? 1 : 0;
      if (result.ok) {
        job.outcome = l10n.firmware_uploadSucceeded;
      } else if (result.cancelled) {
        job.outcome = l10n.firmware_uploadCancelled;
      } else if (result.unauthorized) {
        job.outcome = l10n.firmware_uploadUnauthorized;
      } else if (result.noAnswer) {
        job.outcome = l10n.firmware_uploadNoAnswer;
      } else if (result.rejection == OtaRejection.signature) {
        job.outcome = l10n.firmware_uploadRejectedSignature;
      } else if (result.rejection == OtaRejection.version) {
        job.outcome = l10n.firmware_uploadRejectedVersion;
        // A forced send that is refused again offers no further retry.
        if (!force) job.forceRetry = file;
      } else {
        job.outcome = l10n.firmware_uploadFailed(result.message);
      }
      job.detail = result.ok || result.rejection != null
          ? result.message.trim()
          : null;
      _uploader = null;
    });
    // The image list has changed.
    if (result.ok) unawaited(_reloadStatus());
  }

  Future<void> _reloadStatus() async {
    final status = await _service.status(checkServer: false);
    if (!mounted || status == null) return;
    setState(() => _status = status);
  }

  Future<void> _reboot() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await _confirm(
      title: l10n.firmware_rebootConfirmTitle,
      body: l10n.firmware_rebootConfirmBody,
      action: l10n.firmware_rebootNow,
    );
    if (!confirmed || !mounted) return;
    final accepted = await _service.reboot();
    if (!mounted) return;
    if (accepted) {
      _say(l10n.firmware_rebootSent, AppColors.info);
    } else {
      _say(l10n.moduleForm_noAnswer, AppColors.danger);
    }
  }

  Future<void> _selectBoot(OtaImage image) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await _confirm(
      title: l10n.firmware_bootFromTitle(image.partition),
      body: l10n.firmware_bootFromBody(image.version),
      action: l10n.firmware_bootFromAction,
    );
    if (!confirmed || !mounted) return;
    final result = await _service.selectBootPartition(image.partition);
    if (!mounted) return;
    if (result.ok) {
      _say(l10n.firmware_bootFromDone(image.partition), AppColors.success);
      await _reloadStatus();
    } else {
      _say(l10n.firmware_bootFromFailed(result.output), AppColors.danger);
    }
  }

  Future<void> _editSetting({
    required String title,
    required String current,
    required String hint,
    required String key,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => _SourceValueDialog(
        title: title,
        initial: current,
        hint: hint,
        helper: l10n.firmware_settingEmptyIsDefault,
        invalid: l10n.firmware_valueInvalid,
      ),
    );
    if (value == null || !mounted || value == current) return;
    final ok = await _service.writeSetting('ota', key, value);
    if (!mounted) return;
    if (!ok) {
      _say(l10n.firmware_settingRejected, AppColors.danger);
      return;
    }
    setState(() {
      _settings = switch (key) {
        'server' => _settings?.copyWith(server: value),
        'tag' => _settings?.copyWith(tag: value),
        _ => _settings,
      };
    });
    // A new source may hold a different version.
    unawaited(_check());
  }

  /// Edits `ota auto.hour`, picked rather than typed: the firmware compares it
  /// with `tm_hour`, so an hour outside 0…23 would never come. The default entry
  /// removes the instance.
  Future<void> _editAutoHour() async {
    final l10n = AppLocalizations.of(context)!;
    final current = _settings?.autoHour ?? '';
    String label(int h) => '${h.toString().padLeft(2, '0')}:00';
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.firmware_autoHour),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(l10n.firmware_autoHourHelp,
                style: Theme.of(context).textTheme.bodySmall),
          ),
          RadioGroup<String>(
            groupValue: current.isEmpty
                ? '${OtaSettings.defaultAutoHour}'
                : (int.tryParse(current)?.toString() ?? current),
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var h = 0; h < 24; h++)
                  RadioListTile<String>(
                    dense: true,
                    value: '$h',
                    title: Text(label(h)),
                    subtitle: h == OtaSettings.defaultAutoHour
                        ? Text(l10n.moduleForm_defaultMarker)
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final value = picked == '${OtaSettings.defaultAutoHour}' ? '' : picked;
    if (value == current) return;
    final ok = await _service.writeSetting('ota', 'auto.hour', value);
    if (!mounted) return;
    if (!ok) {
      _say(l10n.firmware_settingRejected, AppColors.danger);
      return;
    }
    setState(() => _settings = _settings?.copyWith(autoHour: value));
  }

  /// Edits `ota fallback.crashes` / `fallback.validate`: whole numbers as `atoi`
  /// reads them; empty removes the instance (the firmware's default).
  Future<void> _editFallbackNumber({
    required String key,
    required String title,
    required String help,
    required String current,
    required int defaultValue,
    required int min,
    required int max,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => _SourceValueDialog(
        title: title,
        initial: current,
        hint: '$defaultValue',
        helper: '$help ${l10n.firmware_settingEmptyIsDefault}',
        invalid: l10n.firmware_numberInvalid(min, max),
        keyboardType: const TextInputType.numberWithOptions(signed: false),
        accept: (v) {
          if (v.isEmpty) return true;
          final n = parseFirmwareInt(v);
          return n != null && n >= min && n <= max;
        },
      ),
    );
    if (value == null || !mounted || value == current) return;
    final ok = await _service.writeSetting('ota', key, value);
    if (!mounted) return;
    if (!ok) {
      _say(l10n.firmware_settingRejected, AppColors.danger);
      return;
    }
    setState(() {
      _settings = key == 'fallback.crashes'
          ? _settings?.copyWith(fallbackCrashes: value)
          : _settings?.copyWith(fallbackValidate: value);
    });
  }

  /// Removes `ota auto.rejected`, so the auto update may fetch that image again.
  /// The firmware sets it after a refused signature or a crashed trial.
  Future<void> _clearRejected() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await _service.writeSetting('ota', 'auto.rejected', '');
    if (!mounted) return;
    if (!ok) {
      _say(l10n.firmware_settingRejected, AppColors.danger);
      return;
    }
    setState(() => _settings = _settings?.copyWith(rejected: ''));
  }

  Future<void> _toggle({
    required String param,
    required String key,
    required bool value,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final before = _settings;
    if (before == null) return;
    setState(() {
      _settings = switch (key) {
        'ota' => before.copyWith(autoUpdate: value),
        'fallback.enable' => before.copyWith(fallbackEnabled: value),
        _ => before.copyWith(allowModem: value),
      };
    });
    final ok = await _service.writeBool(param, key, value);
    if (!mounted) return;
    if (!ok) {
      setState(() => _settings = before);
      _say(l10n.firmware_settingRejected, AppColors.danger);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.common_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _say(String message, Color color) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));

  /// Leaving mid-upload aborts it, and the module discards what it got. The auto
  /// flash is the module's own task and continues.
  Future<void> _onPopAttempt() async {
    final l10n = AppLocalizations.of(context)!;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.firmware_uploadLeaveTitle),
        content: Text(l10n.firmware_uploadLeaveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.firmware_uploadLeaveStay),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.firmware_uploadLeaveCancel,
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) return;
    _uploader?.cancel();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final direct =
        context.select<OvmsDataProvider, bool>((p) => p.isDirectMode);
    final uploading = _job?.isUploading ?? false;

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(l10n.firmware_title),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            icon: const Icon(Icons.refresh),
            onPressed: _loading || _checking ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: withBottomSystemInset(context, const EdgeInsets.all(8)),
              children: [
                if (!connected)
                  _note(theme, l10n.firmware_notConnected, AppColors.warning),
                if (_moduleSilent)
                  _note(theme, l10n.firmware_loadFailed, AppColors.danger),
                if (_status?.unsupported ?? false)
                  _note(theme, l10n.firmware_unsupported, AppColors.danger)
                else ...[
                  _moduleCard(context, l10n, theme, connected),
                  if (_job != null)
                    _progressCard(l10n, theme,
                        canUpload: connected && direct),
                  if (_status?.images.isNotEmpty ?? false)
                    _imagesCard(l10n, theme, connected),
                  if (_settings != null) _sourceCard(l10n, theme, connected),
                  if (_settings != null && _hasFallbackBoot)
                    _fallbackCard(l10n, theme, connected),
                  _uploadCard(l10n, theme,
                      connected: connected, direct: direct),
                ],
              ],
            ),
    );

    return PopScope(
      canPop: !uploading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onPopAttempt();
      },
      // The scaffold is always a child of this stack, hint or no hint.
      child: Stack(
        fit: StackFit.expand,
        children: [
          scaffold,
          if (_showHint)
            FeatureHintOverlay(
              steps: _hintSteps(l10n, direct),
              onDismissed: () => setState(() => _showHint = false),
            ),
        ],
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

  Widget _row(ThemeData theme, String label, Widget value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 104,
              child: Text(label,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: AppColors.textSecondary)),
            ),
            const SizedBox(width: 8),
            Expanded(child: value),
          ],
        ),
      );

  Widget _moduleCard(BuildContext context, AppLocalizations l10n,
      ThemeData theme, bool connected) {
    final status = _status;
    final settings = _settings;
    final busy = _monitor != null || _uploader != null;
    // Watched, not read: the warning must go when the car reaches wifi.
    final netType = context.watchMetric('m/net/type');
    final onModemWithoutPermission =
        netType == 'modem' && settings != null && !settings.allowModem;

    Widget available;
    if (_checking) {
      available = Row(children: [
        const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 8),
        Text(l10n.firmware_checking, style: theme.textTheme.bodyMedium),
      ]);
    } else if (status?.serverVersion != null) {
      final newer = status!.updateAvailable;
      available =
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(status.serverVersion!, style: theme.textTheme.bodyMedium),
        Text(
          newer ? l10n.firmware_updateAvailable : l10n.firmware_upToDate,
          style: theme.textTheme.bodySmall?.copyWith(
              color: newer ? AppColors.success : AppColors.textTertiary),
        ),
      ]);
    } else if (status?.serverAnswerInvalid ?? false) {
      available = Text(
        l10n.firmware_serverGarbled,
        style: theme.textTheme.bodySmall?.copyWith(color: AppColors.warning),
      );
    } else {
      available = Text(
        _checked ? l10n.firmware_serverUnreachable : l10n.firmware_notChecked,
        style: theme.textTheme.bodySmall?.copyWith(
            color: _checked ? AppColors.warning : AppColors.textTertiary),
      );
    }

    return _card(theme, l10n.firmware_sectionModule, [
      if (status?.hardware != null)
        _row(theme, l10n.firmware_hardware,
            Text(status!.hardware!, style: theme.textTheme.bodyMedium)),
      _row(
        theme,
        l10n.firmware_installed,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(status?.shortVersion ?? '—', style: theme.textTheme.bodyMedium),
          if (status?.firmware != null)
            Text(status!.firmware!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textTertiary)),
          if (status?.runningPartition != null)
            Text(l10n.firmware_runningFrom(status!.runningPartition!),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textTertiary)),
        ]),
      ),
      _row(theme, l10n.firmware_available, available),
      if (status != null && status.pendingReboot && _job == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: _note(
              theme,
              l10n.firmware_pendingReboot(status.bootPartition!),
              AppColors.info),
        ),
      if (status != null && status.serverVersion != null)
        ExpansionTile(
          title: Text(l10n.firmware_releaseNotes,
              style: theme.textTheme.bodyMedium),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          // No divider lines: the tile sits inside a card with its own edge.
          shape: const Border(),
          collapsedShape: const Border(),
          children: [
            SelectableText(
              status.changelog.isEmpty
                  ? l10n.firmware_noReleaseNotes
                  : status.changelog,
              style:
                  theme.textTheme.bodySmall?.copyWith(fontFamily: 'RobotoMono'),
            ),
          ],
        ),
      if (status?.serverVersion != null &&
          _settings?.rejectedVersion == status!.serverVersion)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: _note(
              theme,
              l10n.firmware_rejectedNote(status.serverVersion!),
              AppColors.warning),
        ),
      if (onModemWithoutPermission)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: _note(theme, l10n.firmware_modemWarning, AppColors.warning),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: connected && !_checking && !busy ? _check : null,
              icon: const Icon(Icons.search),
              label: Text(l10n.firmware_check),
            ),
            if (status?.updateAvailable ?? false)
              FilledButton.icon(
                onPressed:
                    connected && !busy ? () => _install(force: false) : null,
                icon: const Icon(Icons.system_update_alt),
                label: Text(l10n.firmware_install),
              )
            else if (status?.serverVersion != null)
              OutlinedButton.icon(
                onPressed:
                    connected && !busy ? () => _install(force: true) : null,
                icon: const Icon(Icons.system_update_alt),
                label:
                    Text(l10n.firmware_installAnyway(status!.serverVersion!)),
              ),
            if (status != null && status.pendingReboot && _job == null)
              OutlinedButton.icon(
                onPressed: connected && !busy ? _reboot : null,
                icon: const Icon(Icons.restart_alt),
                label: Text(l10n.firmware_rebootNow),
              ),
          ],
        ),
      ),
    ]);
  }

  /// [canUpload] is the upload button's own condition; a forced resend needs the
  /// same link.
  Widget _progressCard(AppLocalizations l10n, ThemeData theme,
      {required bool canUpload}) {
    final job = _job!;
    final title = job.kind == _JobKind.upload
        ? l10n.firmware_uploading
        : l10n.firmware_installing;
    final color = !job.done
        ? AppColors.accentPrimary
        : job.ok
            ? AppColors.success
            : AppColors.danger;
    return _card(theme, title, [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: job.fraction,
            minHeight: 8,
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
      ),
      if (!job.done) ...[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(job.text, style: theme.textTheme.bodyMedium),
        ),
        if (job.kind == _JobKind.autoFlash)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(l10n.firmware_installingHint,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textTertiary)),
          ),
      ] else ...[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(job.ok ? Icons.check_circle_outline : Icons.error_outline,
                  size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child:
                    Text(job.outcome ?? '', style: theme.textTheme.bodyMedium),
              ),
            ],
          ),
        ),
        if (job.detail != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(l10n.firmware_moduleSaid(job.detail!),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textTertiary)),
          ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!job.done && job.kind == _JobKind.upload)
              OutlinedButton(
                onPressed: () => _uploader?.cancel(),
                child: Text(l10n.firmware_cancelUpload),
              ),
            if (!job.done && job.kind == _JobKind.autoFlash)
              OutlinedButton(
                onPressed: () => _monitor?.cancel(),
                child: Text(l10n.firmware_stopWatching),
              ),
            if (job.done && job.forceRetry != null)
              OutlinedButton.icon(
                onPressed:
                    canUpload && _monitor == null && _uploader == null
                        ? () => _upload(retry: job.forceRetry)
                    : null,
                icon: const Icon(Icons.history),
                label: Text(l10n.firmware_uploadForce),
              ),
            if (job.offersReboot)
              FilledButton.icon(
                onPressed: _reboot,
                icon: const Icon(Icons.restart_alt),
                label: Text(l10n.firmware_rebootNow),
              ),
            if (job.done)
              TextButton(
                onPressed: () => setState(() => _job = null),
                child: Text(l10n.a11y_close),
              ),
          ],
        ),
      ),
    ]);
  }

  Widget _imagesCard(AppLocalizations l10n, ThemeData theme, bool connected) {
    final status = _status!;
    final busy = _monitor != null || _uploader != null;
    return KeyedSubtree(
      key: _imagesKey,
      child: _card(theme, l10n.firmware_sectionImages, [
        for (final image in status.images)
          ListTile(
            dense: true,
            title: Text(image.partition),
            subtitle: Text(
              image.version.isEmpty ? l10n.firmware_imageEmpty : image.version,
              style: TextStyle(
                  color: image.version.isEmpty ? AppColors.textTertiary : null),
            ),
            trailing: Wrap(
              spacing: 6,
              children: [
                if (image.partition == status.runningPartition)
                  _chip(theme, l10n.firmware_imageRunning, AppColors.success),
                if (image.partition == status.bootPartition)
                  _chip(theme, l10n.firmware_imageBoot, AppColors.info),
              ],
            ),
            onTap: connected &&
                    !busy &&
                    image.version.isNotEmpty &&
                    image.partition != status.bootPartition
                ? () => _selectBoot(image)
                : null,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text(l10n.firmware_imagesHint,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textTertiary)),
        ),
      ]),
    );
  }

  Widget _chip(ThemeData theme, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(text,
            style: theme.textTheme.labelSmall?.copyWith(color: color)),
      );

  Widget _sourceCard(AppLocalizations l10n, ThemeData theme, bool connected) {
    final settings = _settings!;
    final busy = _monitor != null || _uploader != null;
    final enabled = connected && !busy;
    final tagDefault = _status?.buildTag;
    final firmware = _firmware;
    return _card(theme, l10n.firmware_sectionSource, [
      ListTile(
        dense: true,
        title: Text(l10n.firmware_server),
        subtitle: Text(settings.server.isEmpty
            ? (firmware == null
                ? l10n.firmware_defaultUnknown
                : l10n.firmware_default(OvmsOtaService.defaultServerFor(firmware)))
            : settings.server),
        trailing: const Icon(Icons.edit_outlined, size: 18),
        enabled: enabled,
        onTap: () => _editSetting(
          title: l10n.firmware_server,
          current: settings.server,
          hint: firmware == null ? '' : OvmsOtaService.defaultServerFor(firmware),
          key: 'server',
        ),
      ),
      ListTile(
        dense: true,
        title: Text(l10n.firmware_tag),
        subtitle: Text(settings.tag.isEmpty
            ? (tagDefault == null
                ? l10n.firmware_defaultUnknown
                : l10n.firmware_default(tagDefault))
            : settings.tag),
        trailing: const Icon(Icons.edit_outlined, size: 18),
        enabled: enabled,
        onTap: () => _editSetting(
          title: l10n.firmware_tag,
          current: settings.tag,
          // Only the original has an early-access line; with the line unknown,
          // only the tags both have.
          hint: firmware == ModuleFirmware.original
              ? l10n.firmware_tagHintOriginal
              : l10n.firmware_tagHint,
          key: 'tag',
        ),
      ),
      SwitchListTile(
        dense: true,
        title: Text(l10n.firmware_autoUpdate),
        subtitle: Text(l10n.firmware_autoUpdateSub),
        value: settings.autoUpdate,
        onChanged: enabled
            ? (v) => _toggle(param: 'auto', key: 'ota', value: v)
            : null,
      ),
      ListTile(
        dense: true,
        title: Text(l10n.firmware_autoHour),
        subtitle: Text(settings.autoHour.isEmpty
            ? l10n.firmware_default(
                '${OtaSettings.defaultAutoHour.toString().padLeft(2, '0')}:00')
            : '${settings.autoHour.padLeft(2, '0')}:00'),
        trailing: const Icon(Icons.edit_outlined, size: 18),
        enabled: enabled && settings.autoUpdate,
        onTap: _editAutoHour,
      ),
      SwitchListTile(
        dense: true,
        title: Text(l10n.firmware_allowModem),
        subtitle: Text(l10n.firmware_allowModemSub),
        value: settings.allowModem,
        onChanged: enabled
            ? (v) => _toggle(param: 'ota', key: 'auto.allow.modem', value: v)
            : null,
      ),
    ]);
  }

  Widget _fallbackCard(
      AppLocalizations l10n, ThemeData theme, bool connected) {
    final settings = _settings!;
    final busy = _monitor != null || _uploader != null;
    final enabled = connected && !busy;
    final rejected = settings.rejectedVersion;
    String orDefault(String value, int def, String Function(String) show) =>
        value.isEmpty ? l10n.firmware_default(show('$def')) : show(value);
    return _card(theme, l10n.firmware_sectionFallback, [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Text(l10n.firmware_fallbackIntro,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary)),
      ),
      SwitchListTile(
        dense: true,
        title: Text(l10n.firmware_fallbackEnable),
        subtitle: Text(l10n.firmware_fallbackEnableSub),
        value: settings.fallbackEnabled,
        onChanged: enabled
            ? (v) => _toggle(param: 'ota', key: 'fallback.enable', value: v)
            : null,
      ),
      ListTile(
        dense: true,
        title: Text(l10n.firmware_fallbackCrashes),
        subtitle: Text(orDefault(settings.fallbackCrashes,
            OtaSettings.defaultFallbackCrashes, (v) => v)),
        trailing: const Icon(Icons.edit_outlined, size: 18),
        enabled: enabled && settings.fallbackEnabled,
        onTap: () => _editFallbackNumber(
          key: 'fallback.crashes',
          title: l10n.firmware_fallbackCrashes,
          help: l10n.firmware_fallbackCrashesHelp,
          current: settings.fallbackCrashes,
          defaultValue: OtaSettings.defaultFallbackCrashes,
          min: 0,
          max: 100,
        ),
      ),
      ListTile(
        dense: true,
        title: Text(l10n.firmware_fallbackValidate),
        subtitle: Text(orDefault(settings.fallbackValidate,
            OtaSettings.defaultFallbackValidate, l10n.firmware_seconds)),
        trailing: const Icon(Icons.edit_outlined, size: 18),
        enabled: enabled && settings.fallbackEnabled,
        onTap: () => _editFallbackNumber(
          key: 'fallback.validate',
          title: l10n.firmware_fallbackValidate,
          help: l10n.firmware_fallbackValidateHelp,
          current: settings.fallbackValidate,
          defaultValue: OtaSettings.defaultFallbackValidate,
          // The firmware takes 0 or less as the default; refused here so that
          // what is shown is what applies.
          min: 1,
          max: 86400,
        ),
      ),
      if (rejected != null)
        ListTile(
          dense: true,
          title: Text(l10n.firmware_rejected),
          subtitle: Text(l10n.firmware_rejectedSub(rejected)),
          trailing: TextButton(
            onPressed: enabled ? _clearRejected : null,
            child: Text(l10n.firmware_rejectedClear),
          ),
        ),
    ]);
  }

  Widget _uploadCard(AppLocalizations l10n, ThemeData theme,
      {required bool connected, required bool direct}) {
    final busy = _monitor != null || _uploader != null;
    return KeyedSubtree(
      key: _uploadCardKey,
      child: _card(theme, l10n.firmware_sectionUpload, [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            !direct
                ? l10n.firmware_uploadNeedsDirect
                : _uploadSupported == false
                    ? l10n.firmware_uploadUnsupported
                    : l10n.firmware_uploadIntro,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary),
          ),
        ),
        if (direct && _uploadSupported != false)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: _uploadButtonKey,
                onPressed: connected && !busy ? _upload : null,
                icon: const Icon(Icons.upload_file_outlined),
                label: Text(l10n.firmware_uploadButton),
              ),
            ),
          ),
      ]),
    );
  }
}

/// The edit dialog of the update server and tag. Owns its controller, so it is
/// disposed only after the exit animation; the screen rebuilds on the write.
class _SourceValueDialog extends StatefulWidget {
  const _SourceValueDialog({
    required this.title,
    required this.initial,
    required this.hint,
    required this.helper,
    required this.invalid,
    this.accept,
    this.keyboardType,
  });

  final String title;
  final String initial;
  final String hint;
  final String helper;
  final String invalid;

  /// What the value must satisfy; a plain config value when null.
  final bool Function(String value)? accept;
  final TextInputType? keyboardType;

  @override
  State<_SourceValueDialog> createState() => _SourceValueDialogState();
}

class _SourceValueDialogState extends State<_SourceValueDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _controller.text.trim();
    if (!(widget.accept?.call(v) ?? isPlainConfigValue(v))) {
      setState(() => _error = widget.invalid);
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        keyboardType: widget.keyboardType,
        decoration: InputDecoration(
          hintText: widget.hint,
          helperText: widget.helper,
          helperMaxLines: 2,
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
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
