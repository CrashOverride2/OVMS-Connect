/// The restore dialogs and flow shared by the server list, the file import and
/// the setup-time offer.
library;

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/api/config_backup_api_service.dart';
import 'package:ovms_connect/core/models/config_backup.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/app_restart.dart';
import 'package:ovms_connect/core/services/auto_backup_scheduler.dart';
import 'package:ovms_connect/core/services/config_backup_service.dart';
import 'package:ovms_connect/core/services/config_backup_zip.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/vehicle_management_screen.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';

String localizeBackupFormatError(AppLocalizations l10n, ConfigBackupFormatError error) =>
    switch (error) {
      ConfigBackupFormatError.notABackup ||
      ConfigBackupFormatError.missingDocument =>
        l10n.backup_formatNotABackup,
      ConfigBackupFormatError.tooNew => l10n.backup_formatTooNew,
      ConfigBackupFormatError.tooManyEntries ||
      ConfigBackupFormatError.documentTooLarge ||
      ConfigBackupFormatError.archiveTooLarge =>
        l10n.backup_formatTooLarge,
      ConfigBackupFormatError.badEntryName => l10n.backup_formatBadEntry,
      ConfigBackupFormatError.corrupt => l10n.backup_formatCorrupt,
    };

/// One line for anything a backup operation can throw.
String describeBackupError(AppLocalizations l10n, Object error, {int manualMax = 10}) {
  if (error is ConfigBackupFormatException) {
    return localizeBackupFormatError(l10n, error.error);
  }
  if (error is ConfigBackupLimitException) {
    return switch (error.limit) {
      ConfigBackupLimit.manualFull => l10n.backup_manualFull(manualMax),
      ConfigBackupLimit.storageFull => l10n.backup_storageFull,
    };
  }
  return localizeApiError(l10n, error);
}

String formatBackupDate(BuildContext context, DateTime date) {
  final locale = Localizations.localeOf(context).toString();
  return DateFormat.yMd(locale).add_Hm().format(date.toLocal());
}

/// Confirms a restore and asks what it may touch. Null when cancelled.
///
/// [hostChanges] are the connection addresses of existing vehicles the payload
/// would rewrite (`restoreHostChanges`). Named in the dialog because the
/// module key and V2 password stored here are then sent to those addresses.
Future<RestoreOptions?> showRestoreConfirmDialog(
  BuildContext context, {
  required ConfigBackupPayload payload,
  required bool trusted,
  required List<String> existingVehicleIds,
  List<RestoreHostChange> hostChanges = const [],
  bool reconnect = true,
}) {
  return showDialog<RestoreOptions>(
    context: context,
    builder: (_) => _RestoreConfirmDialog(
      payload: payload,
      trusted: trusted,
      existingVehicleIds: existingVehicleIds,
      hostChanges: hostChanges,
      reconnect: reconnect,
    ),
  );
}

String hostKindLabel(AppLocalizations l10n, RestoreHostKind kind) => switch (kind) {
      RestoreHostKind.direct => l10n.backup_hostDirect,
      RestoreHostKind.home => l10n.backup_hostHome,
      RestoreHostKind.v2 => l10n.backup_hostV2,
      RestoreHostKind.topic => l10n.backup_hostTopic,
    };

class _RestoreConfirmDialog extends StatefulWidget {
  const _RestoreConfirmDialog({
    required this.payload,
    required this.trusted,
    required this.existingVehicleIds,
    required this.hostChanges,
    required this.reconnect,
  });

  final ConfigBackupPayload payload;
  final bool trusted;
  final List<String> existingVehicleIds;
  final List<RestoreHostChange> hostChanges;
  final bool reconnect;

  @override
  State<_RestoreConfirmDialog> createState() => _RestoreConfirmDialogState();
}

class _RestoreConfirmDialogState extends State<_RestoreConfirmDialog> {
  bool _settings = true;
  bool _vehicles = true;
  bool _commands = true;
  bool _removeMissing = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final meta = widget.payload.meta;
    // Matched as the restore does: an id differing only in case is the
    // existing vehicle.
    final existing = widget.existingVehicleIds.toSet();
    final merged = admitBackupVehicles(widget.payload.vehicles, existing)
        .entries
        .map((v) => v['id'] as String)
        .where(existing.contains)
        .toList();
    final noteStyle = theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary);

    return AlertDialog(
      title: Text(l10n.backup_restoreTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.backup_restoreCreated(formatBackupDate(context, meta.createdAt))),
            Text(l10n.backup_restoreDevice(
                meta.deviceName ?? l10n.backup_unknownDevice, meta.platform)),
            if (meta.appVersion.isNotEmpty) Text(l10n.backup_restoreAppVersion(meta.appVersion)),
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(l10n.backup_restoreSettings),
              value: _settings,
              onChanged: (v) => setState(() => _settings = v ?? true),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(l10n.backup_restoreVehicles),
              value: _vehicles,
              onChanged: (v) => setState(() => _vehicles = v ?? true),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(l10n.backup_restoreCommands),
              value: _commands,
              onChanged: (v) => setState(() => _commands = v ?? true),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(l10n.backup_restoreRemoveMissing),
              value: _removeMissing,
              onChanged: _vehicles ? (v) => setState(() => _removeMissing = v ?? false) : null,
            ),
            if (!widget.payload.hasAssets && widget.payload.imagesOmitted.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(l10n.backup_restoreNoImagesNote, style: noteStyle),
            ],
            if (!widget.trusted) ...[
              const SizedBox(height: 8),
              Text(l10n.backup_restoreUntrustedNote,
                  style: noteStyle?.copyWith(color: AppColors.warning)),
            ],
            if (widget.hostChanges.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(l10n.backup_restoreHostChangesNote,
                  style: noteStyle?.copyWith(color: AppColors.warning)),
              for (final change in widget.hostChanges)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 2),
                  child: Text(
                    l10n.backup_restoreHostChange(
                      change.vehicleId,
                      hostKindLabel(l10n, change.kind),
                      change.from ?? l10n.backup_hostNone,
                      change.to ?? l10n.backup_hostNone,
                    ),
                    style: noteStyle?.copyWith(color: AppColors.warning),
                  ),
                ),
            ],
            if (widget.payload.settingsOmitted.contains(prefsKeyProtomapsUrl)) ...[
              const SizedBox(height: 8),
              Text(l10n.backup_restoreOmittedUrlNote, style: noteStyle),
            ],
            if (merged.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(l10n.backup_restoreMergeNote(merged.join(', ')), style: noteStyle),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.common_cancel),
        ),
        FilledButton(
          onPressed: (_settings || _vehicles || _commands)
              ? () => Navigator.of(context).pop(RestoreOptions(
                    settings: _settings,
                    vehicles: _vehicles,
                    commands: _commands,
                    removeVehiclesNotInBackup: _vehicles && _removeMissing,
                    trusted: widget.trusted,
                    reconnect: widget.reconnect,
                  ))
              : null,
          child: Text(l10n.backup_restoreAction),
        ),
      ],
    );
  }
}

/// The report. True when the user asked to open the vehicle settings.
///
/// [restartAfter]: the flow ends by restarting the app, so the closing line
/// announces that. On iOS the app can only quit, and the text must say so or
/// it looks like a crash.
Future<bool> showRestoreReportDialog(
  BuildContext context,
  ConfigRestoreReport report, {
  bool restartAfter = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final l10n = AppLocalizations.of(dialogContext)!;
      final theme = Theme.of(dialogContext);
      final wantsVehicles =
          report.vehiclesNeedingV2Password.isNotEmpty || report.vehiclesNeedingImages.isNotEmpty;
      return AlertDialog(
        title: Text(l10n.backup_reportTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.backup_reportSummary(
                  report.settingsApplied, report.vehiclesMerged, report.commandsApplied)),
              if (report.discardedKeys.isNotEmpty) ...[
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('${l10n.backup_reportDiscarded} (${report.discardedKeys.length})',
                      style: theme.textTheme.bodyMedium),
                  children: [
                    for (final key in report.discardedKeys)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(key,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary)),
                      ),
                  ],
                ),
              ],
              if (report.vehiclesNeedingImages.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(l10n.backup_reportImages(report.vehiclesNeedingImages.join(', '))),
              ],
              if (report.vehiclesNeedingV2Password.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(l10n.backup_reportV2Password(report.vehiclesNeedingV2Password.join(', ')),
                    style: TextStyle(color: AppColors.warning)),
              ],
              const SizedBox(height: 12),
              Text(
                  !restartAfter
                      ? l10n.backup_reportRestartHint
                      : AppRestart.supportsRelaunch
                          ? l10n.backup_reportRestartAfter
                          : l10n.backup_reportRestartAfterIos,
                  style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ),
        actions: [
          if (wantsVehicles)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.backup_reportOpenVehicles),
            ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.common_ok),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Opens the file picker and decodes the chosen backup. Null when cancelled or
/// unreadable; the failure is then already on screen.
Future<ConfigBackupPayload?> pickBackupFile(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.maybeOf(context);
  void fail(String message) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: AppColors.danger,
        duration: const Duration(seconds: 5),
      ));
  }

  final XFile? file;
  try {
    // Android filters by MIME type, desktop by extension, and iOS refuses a
    // group without uniform type identifiers, so all three are given.
    file = await openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Backup',
        extensions: ['zip', 'json'],
        mimeTypes: ['application/zip', 'application/json'],
        uniformTypeIdentifiers: ['public.zip-archive', 'public.json'],
      ),
    ]);
  } catch (e) {
    appLog('Backup file picker failed: $e');
    fail(l10n.backup_importFailed);
    return null;
  }
  if (file == null) return null;

  try {
    return await decodeBackupFile(file);
  } catch (e) {
    appLog('Backup file unreadable: $e');
    fail(describeBackupError(l10n, e));
    return null;
  }
}

/// The largest file [decodeBackupFile] reads: all entries a ZIP may claim, the
/// document, and 1 MiB for headers and the central directory. No backup of
/// this app is larger, stored entries included.
const int kBackupMaxFileBytes =
    kBackupMaxClaimedTotalBytes + kBackupMaxDocumentBytes + (1 << 20);

/// Decodes a picked backup, checking its size before reading it into memory.
Future<ConfigBackupPayload> decodeBackupFile(XFile file) async {
  final length = await file.length();
  if (length > kBackupMaxFileBytes) {
    throw ConfigBackupFormatException(
        ConfigBackupFormatError.archiveTooLarge, 'file of $length bytes');
  }
  return decodeBackupBytes(await file.readAsBytes());
}

/// Confirm, apply under the scheduler's guard, report.
///
/// [resetNavigator] disposes every live screen afterwards, dropping what they
/// cached in `initState` and giving a changed map style a cold `initStyle`.
/// Off during setup, where there is no home stack yet.
///
/// [restartAfter]: the caller ends by restarting the process. The report says
/// so, and the vehicle settings it may open offer the restart and are awaited,
/// so the caller's next screen does not land on top of them.
Future<ConfigRestoreReport?> runRestoreFlow(
  BuildContext context, {
  required ConfigBackupPayload payload,
  required bool trusted,
  bool reconnect = true,
  bool resetNavigator = true,
  bool restartAfter = false,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final scheduler = context.read<AutoBackupScheduler>();
  final provider = context.read<OvmsDataProvider>();
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);

  final options = await showRestoreConfirmDialog(
    context,
    payload: payload,
    trusted: trusted,
    existingVehicleIds: provider.savedVehicles.map((v) => v.id).toList(),
    // Only a trusted restore writes these into an existing vehicle.
    hostChanges: trusted ? restoreHostChanges(payload, provider.savedVehicles) : const [],
    reconnect: reconnect,
  );
  if (options == null || !context.mounted) return null;

  // Not dismissible: apply() writes dozens of preferences and must not be
  // interrupted. Popped through its own context, so nothing else on the stack
  // can be popped by mistake.
  BuildContext? progressContext;
  final progress = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      progressContext = dialogContext;
      return PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 16),
              Expanded(child: Text(l10n.backup_restoring)),
            ],
          ),
        ),
      );
    },
  );

  ConfigRestoreReport? report;
  Object? failure;
  try {
    report = await scheduler.suspended(() => scheduler.backupService.apply(payload, options));
  } catch (e) {
    failure = e;
    appLog('Restore failed: $e');
  }
  final dialog = progressContext;
  if (dialog != null && dialog.mounted) Navigator.of(dialog).pop();
  await progress;

  if (report == null) {
    messenger?.showSnackBar(SnackBar(
      content: Text(failure is ConfigBackupFormatException
          ? localizeBackupFormatError(l10n, failure.error)
          : l10n.backup_restoreFailed),
      backgroundColor: AppColors.danger,
    ));
    return null;
  }
  if (!context.mounted) return report;

  final openVehicles =
      await showRestoreReportDialog(context, report, restartAfter: restartAfter);

  if (resetNavigator) {
    navigator.pushNamedAndRemoveUntil('/home', (route) => false);
  }
  if (openVehicles) {
    final route = MaterialPageRoute<void>(
        builder: (_) => VehicleManagementScreen(restartOnFinish: restartAfter));
    if (restartAfter) {
      await navigator.push(route);
    } else {
      navigator.push(route);
    }
  }
  return report;
}
