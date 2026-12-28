import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ovms_connect/core/api/config_backup_api_service.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/config_backup.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/auto_backup_scheduler.dart';
import 'package:ovms_connect/core/services/config_backup_zip.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';
import 'package:ovms_connect/presentation/widgets/config_restore_dialogs.dart';

/// The path a phone export of [fileName] is written to: a directory of its own
/// under [tempRoot], emptied first, so at most one export is kept. Also
/// removes exports older versions left in [legacyDir], touching only files
/// named as this screen names them.
@visibleForTesting
Future<String> prepareBackupExportPath(
  Directory tempRoot,
  String fileName, {
  Directory? legacyDir,
}) async {
  Future<void> remove(FileSystemEntity entity) async {
    try {
      await entity.delete(recursive: true);
    } catch (e) {
      appLog('Backup export: could not remove ${entity.path}: $e');
    }
  }

  final dir = Directory(p.join(tempRoot.path, 'backup_exports'));
  if (await dir.exists()) {
    await for (final entity in dir.list()) {
      await remove(entity);
    }
  } else {
    await dir.create(recursive: true);
  }
  if (legacyDir != null && await legacyDir.exists()) {
    await for (final entity in legacyDir.list()) {
      final name = p.basename(entity.path);
      if (entity is File && _legacyExportName.hasMatch(name)) await remove(entity);
    }
  }
  return p.join(dir.path, fileName);
}

final RegExp _legacyExportName = RegExp(r'^ovms-connect-backup-\d{8}-\d{6}\.zip$');

/// Backup and restore of the app's own configuration.
///
/// The auto-backup switch and the server list exist only against a PyOVMS
/// server. That gate listens to `ServerProfile.kind`, not `isPyovms`: a switch
/// between a broker and V2 leaves the latter unchanged. The file section is
/// always there; it is the only way to back up the user's vehicle images.
class BackupRestoreScreen extends StatefulWidget {
  static const autoSection = 'auto';
  static const serverSection = 'server';
  static const fileSection = 'file';

  const BackupRestoreScreen({super.key, this.initialSection});

  final String? initialSection;

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    BackupRestoreScreen.autoSection: GlobalKey(),
    BackupRestoreScreen.serverSection: GlobalKey(),
    BackupRestoreScreen.fileSection: GlobalKey(),
  };
  String? _highlightedSection;
  bool _initialFocusApplied = false;

  final ConfigBackupApiService _api = ConfigBackupApiService();

  bool _loading = false;
  Object? _loadError;
  ConfigBackupListResult? _list;
  ConfigBackupQuota? _quota;

  /// False once the server answered 404: an older PyOVMS without the API.
  bool _serverSupportsBackups = true;

  /// Set while an action is in flight, so a second tap cannot race it.
  bool _busy = false;

  /// The platform's name for this device: prefill and fallback of the
  /// device-name field. Null until loaded, or where unavailable.
  String? _deviceModelName;

  bool get _isPyovms => ServerProfile.kind.value == ServerKind.pyovms;

  @override
  void initState() {
    super.initState();
    ServerProfile.kind.addListener(_onServerChanged);
    if (_isPyovms) _load();
    unawaited(_loadDeviceModelName());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryFocusInitialSection());
  }

  @override
  void dispose() {
    ServerProfile.kind.removeListener(_onServerChanged);
    _scrollController.dispose();
    _api.dispose();
    super.dispose();
  }

  void _onServerChanged() {
    if (!mounted) return;
    setState(() {
      _list = null;
      _quota = null;
      _loadError = null;
      _serverSupportsBackups = true;
    });
    if (_isPyovms) _load();
  }

  Future<void> _tryFocusInitialSection() async {
    final target = widget.initialSection;
    if (_initialFocusApplied || target == null || !mounted) return;
    final targetContext = _sectionKeys[target]?.currentContext;
    if (targetContext == null) return;
    _initialFocusApplied = true;
    setState(() => _highlightedSection = target);
    final renderObject = targetContext.findRenderObject();
    if (renderObject != null && _scrollController.hasClients) {
      final offset = RenderAbstractViewport.of(renderObject).getOffsetToReveal(renderObject, 0.12).offset;
      await _scrollController.animateTo(
        offset.clamp(0.0, _scrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _highlightedSection == target) setState(() => _highlightedSection = null);
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final list = await _api.list();
      ConfigBackupQuota? quota;
      try {
        quota = await _api.quota();
      } on OvmsApiException {
        quota = null; // the list is still worth showing
      }
      if (!mounted) return;
      setState(() {
        _list = list;
        _quota = quota;
        _serverSupportsBackups = list.enabled;
        _loading = false;
      });
    } on OvmsApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (e.kind == OvmsApiErrorKind.notFound) {
          _serverSupportsBackups = false;
        } else {
          _loadError = e;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e;
      });
    }
  }

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: error ? AppColors.danger : null,
        duration: Duration(seconds: error ? 5 : 3),
      ));
  }

  Future<T?> _guarded<T>(Future<T> Function() body) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await body();
    } catch (e) {
      if (mounted) {
        _toast(describeBackupError(AppLocalizations.of(context)!, e,
                manualMax: _quota?.manualMax ?? 10),
            error: true);
      }
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createManual() async {
    final l10n = AppLocalizations.of(context)!;
    final scheduler = context.read<AutoBackupScheduler>();
    final label = await _askLabel(l10n);
    if (label == null || !mounted) return;
    await _guarded(() async {
      final payload = await scheduler.backupService.collect(
        kind: ConfigBackupKind.manual,
        label: label.isEmpty ? null : label,
        includeImages: false,
      );
      final result = await _api.upload(payload);
      // Not created: the newest snapshot of this device already had this content.
      // The server kept it, with its date, and gave it the label.
      _toast(result.created ? l10n.backup_created : l10n.backup_createdUnchanged);
      await _load();
    });
  }

  Future<String?> _askLabel(AppLocalizations l10n) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.backup_createNow),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 100,
          decoration: InputDecoration(hintText: l10n.backup_labelHint),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: Text(l10n.common_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(l10n.backup_create),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Future<void> _restoreFromServer(ConfigBackupSummary backup) async {
    final payload = await _guarded(() => _api.fetch(backup.id));
    if (payload == null || !mounted) return;
    await runRestoreFlow(context, payload: payload, trusted: true);
  }

  Future<void> _pin(ConfigBackupSummary backup) async {
    final l10n = AppLocalizations.of(context)!;
    await _guarded(() async {
      await _api.pin(backup.id);
      _toast(l10n.backup_kept);
      await _load();
    });
  }

  Future<void> _saveAsFile(ConfigBackupSummary backup) async {
    final l10n = AppLocalizations.of(context)!;
    await _guarded(() async {
      final payload = await _api.fetch(backup.id);
      // The server holds no images, so this is a valid ZIP with one entry.
      final zip = encodeBackupZip(payload.stripAssets());
      final saved = await _writeAndShare(zip, _fileNameFor(payload.meta.createdAt));
      if (saved != null) _toast('${l10n.backup_exportSaved(saved)} ${l10n.backup_savedFileNoImages}');
    });
  }

  Future<void> _delete(ConfigBackupSummary backup) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.backup_deleteConfirmTitle),
        content: Text(l10n.backup_deleteConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.common_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.backup_menuDelete, style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _guarded(() async {
      await _api.remove(backup.id);
      _toast(l10n.backup_deleted);
      await _load();
    });
  }

  String _fileNameFor(DateTime when) =>
      'ovms-connect-backup-${DateFormat('yyyyMMdd-HHmmss').format(when.toLocal())}.zip';

  Future<void> _exportFile() async {
    final l10n = AppLocalizations.of(context)!;
    final scheduler = context.read<AutoBackupScheduler>();
    await _guarded(() async {
      final payload = await scheduler.backupService.collect(kind: ConfigBackupKind.manual);
      final zip = encodeBackupZip(payload);
      final saved = await _writeAndShare(zip, _fileNameFor(DateTime.now()));
      if (saved != null) _toast(l10n.backup_exportSaved(saved));
    });
  }

  /// Save dialog on desktop, temporary file plus share sheet on a phone.
  /// Returns the file name shown to the user, or null when nothing was written.
  Future<String?> _writeAndShare(Uint8List bytes, String fileName) async {
    final l10n = AppLocalizations.of(context)!;
    String? savePath;
    final canShowSaveDialog = !(Platform.isAndroid || Platform.isIOS);
    if (canShowSaveDialog) {
      try {
        final location = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [
            XTypeGroup(label: 'ZIP', extensions: ['zip'], mimeTypes: ['application/zip']),
          ],
        );
        if (location == null) return null;
        savePath = location.path;
      } catch (_) {
        // Best effort; fall back to the documents directory below.
      }
    }
    // Phone: the file exists only for the share sheet, so it goes to the
    // temporary directory, where the next export removes it.
    savePath ??= await prepareBackupExportPath(await getTemporaryDirectory(), fileName,
        legacyDir: await getApplicationDocumentsDirectory());
    await File(savePath).writeAsBytes(bytes, flush: true);
    if (!mounted) return p.basename(savePath);

    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final renderBox = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(ShareParams(
          files: [XFile(savePath, mimeType: 'application/zip')],
          subject: l10n.backup_title,
          text: l10n.backup_exportSaved(p.basename(savePath)),
          sharePositionOrigin: renderBox != null
              ? renderBox.localToGlobal(Offset.zero) & renderBox.size
              : const Rect.fromLTWH(0, 0, 0, 0),
        ));
      } catch (e) {
        appLog('Backup share failed: $e');
      }
    }
    return p.basename(savePath);
  }

  Future<void> _importFile() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ConfigBackupPayload? payload;
    try {
      payload = await pickBackupFile(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (payload == null || !mounted) return;
    // A file may come from somebody else.
    await runRestoreFlow(context, payload: payload, trusted: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final pyovms = _isPyovms;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.backup_title, style: theme.appBarTheme.titleTextStyle),
        actions: [
          if (pyovms)
            IconButton(
              tooltip: l10n.apiError_retry,
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: ListView(
        controller: _scrollController,
        padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
        children: [
          if (pyovms) ...[
            _buildAutoSection(context, l10n),
            const SizedBox(height: 8),
            _buildServerSection(context, l10n),
            const SizedBox(height: 8),
          ],
          _buildFileSection(context, l10n),
          const SizedBox(height: 120),
        ],
      ),
    );
  }

  Widget _wrapSectionCard({required String sectionId, required Widget child}) {
    final theme = Theme.of(context);
    final highlighted = _highlightedSection == sectionId;
    return AnimatedContainer(
      key: _sectionKeys[sectionId],
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: highlighted ? theme.colorScheme.primary.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: highlighted
            ? Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.45), width: 1.3)
            : null,
      ),
      child: child,
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Text(
        title,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Theme.of(context).colorScheme.primary),
      );

  Widget _buildAutoSection(BuildContext context, AppLocalizations l10n) {
    return _wrapSectionCard(
      sectionId: BackupRestoreScreen.autoSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(context, l10n.backup_autoTitle),
              const SizedBox(height: 8),
              Consumer<AppSettingsProvider>(
                builder: (context, settings, _) => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.backup_autoSwitch),
                  subtitle: Text(l10n.backup_autoDesc),
                  value: settings.autoBackupEnabled,
                  onChanged: _serverSupportsBackups ? settings.setAutoBackupEnabled : null,
                ),
              ),
              // What the scheduler did last: the only place a snapshot the server
              // keeps refusing becomes visible.
              ListenableBuilder(
                listenable: context.read<AutoBackupScheduler>(),
                builder: (context, _) => _buildAutoStatus(context, l10n),
              ),
              const SizedBox(height: 4),
              // This phone's name in both lists; the default is the model name,
              // which two identical phones share.
              Consumer<AppSettingsProvider>(
                builder: (context, settings, _) {
                  final chosen = settings.backupDeviceName;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.smartphone_outlined),
                    title: Text(l10n.backup_deviceNameTitle),
                    subtitle: Text(chosen.isNotEmpty
                        ? chosen
                        : (_deviceModelName ?? l10n.backup_deviceNameAutomatic)),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () => _editDeviceName(settings),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadDeviceModelName() async {
    final service = context.read<AutoBackupScheduler>().backupService;
    final name = await service.deviceNameFromDevice();
    if (mounted) setState(() => _deviceModelName = name);
  }

  Future<void> _editDeviceName(AppSettingsProvider settings) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(
      text: settings.backupDeviceName.isNotEmpty ? settings.backupDeviceName : (_deviceModelName ?? ''),
    );
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.backup_deviceNameTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.backup_deviceNameDesc,
                style: Theme.of(dialogContext)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: kBackupDeviceNameMaxLength,
              decoration: InputDecoration(hintText: _deviceModelName ?? ''),
              textInputAction: TextInputAction.done,
              onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: Text(l10n.common_cancel),
          ),
          if (settings.backupDeviceName.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(''),
              child: Text(l10n.backup_deviceNameReset),
            ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(l10n.common_ok),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    // Typing the model name back in means choosing none.
    final chosen = sanitizeBackupDeviceName(result);
    await settings.setBackupDeviceName(chosen == (_deviceModelName ?? '') ? '' : chosen);
    if (mounted) _toast(l10n.backup_deviceNameSaved);
  }

  /// This device's rows first, the other devices' under a small heading.
  List<Widget> _buildBackupRows(BuildContext context, AppLocalizations l10n, ThemeData theme) {
    final ordered = orderBackupsForDisplay(_list!.items);
    final ownCount = ordered.where((b) => b.isThisDevice).length;
    final rows = <Widget>[];
    for (var i = 0; i < ordered.length; i++) {
      if (i == ownCount && ownCount > 0) {
        rows.add(Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(l10n.backup_otherDevices,
              style: theme.textTheme.labelMedium?.copyWith(color: AppColors.textSecondary)),
        ));
      }
      rows.add(_buildBackupRow(context, l10n, ordered[i]));
    }
    return rows;
  }

  Widget _buildAutoStatus(BuildContext context, AppLocalizations l10n) {
    final scheduler = context.read<AutoBackupScheduler>();
    final last = scheduler.lastUploadAt;
    final failure = scheduler.lastFailure;
    if (last == null && failure == null) return const SizedBox.shrink();
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (last != null)
            Text(l10n.backup_autoLastUpload(formatBackupDate(context, last)), style: style),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(_describeAutoFailure(l10n, failure),
                  style: style?.copyWith(color: AppColors.warning)),
            ),
        ],
      ),
    );
  }

  static String _describeAutoFailure(AppLocalizations l10n, AutoBackupFailure failure) =>
      switch (failure) {
        AutoBackupFailure.refused => l10n.backup_autoFailedRefused,
        AutoBackupFailure.storageFull => l10n.backup_storageFull,
        AutoBackupFailure.unreachable => l10n.backup_autoFailedUnreachable,
        AutoBackupFailure.other => l10n.backup_autoFailedOther,
      };

  Widget _buildServerSection(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return _wrapSectionCard(
      sectionId: BackupRestoreScreen.serverSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(context, l10n.backup_serverTitle),
              const SizedBox(height: 8),
              if (!_serverSupportsBackups)
                Text(l10n.backup_listUnavailable,
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary))
              else ...[
                FilledButton.icon(
                  onPressed: _busy ? null : _createManual,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: Text(l10n.backup_createNow),
                ),
                const SizedBox(height: 8),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_loadError != null)
                  ApiErrorView(error: _loadError, onRetry: _load)
                else if (_list == null || _list!.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Text(l10n.backup_listEmpty,
                        style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                  )
                else
                  ..._buildBackupRows(context, l10n, theme),
                if (_quota != null) ...[
                  const Divider(),
                  Text(
                    l10n.backup_quotaStorage(_kib(_quota!.storedChars), _kib(_quota!.maxStoredChars)),
                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                  ),
                  Text(
                    l10n.backup_quotaCounts(_quota!.autoUsed, _quota!.autoMax, _quota!.manualUsed, _quota!.manualMax),
                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _kib(int chars) {
    final l10n = AppLocalizations.of(context)!;
    final kib = chars / 1024;
    return l10n.backup_sizeKib(kib >= 100 ? kib.toStringAsFixed(0) : kib.toStringAsFixed(1));
  }

  Widget _buildBackupRow(BuildContext context, AppLocalizations l10n, ConfigBackupSummary backup) {
    final theme = Theme.of(context);
    final muted = !backup.restorable;
    final textColor = muted ? AppColors.textTertiary : null;
    final chips = <Widget>[
      _chip(backup.kind == ConfigBackupKind.auto ? l10n.backup_kindAuto : l10n.backup_kindManual,
          backup.kind == ConfigBackupKind.manual ? AppColors.accentPrimary : AppColors.textTertiary),
      _chip(backup.isThisDevice ? l10n.backup_thisDevice : (backup.deviceName ?? l10n.backup_unknownDevice),
          backup.isThisDevice ? AppColors.success : AppColors.textTertiary),
    ];
    final details = <String>[
      _kib(backup.storedChars),
      if (backup.appVersion != null) l10n.backup_appVersion(backup.appVersion!),
      if (muted) l10n.backup_tooNew,
    ];

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        backup.label?.isNotEmpty == true
            ? '${formatBackupDate(context, backup.createdAt)} · ${backup.label}'
            : formatBackupDate(context, backup.createdAt),
        style: TextStyle(color: textColor),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, children: chips),
          const SizedBox(height: 2),
          Text(details.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textTertiary)),
        ],
      ),
      trailing: PopupMenuButton<_RowAction>(
        enabled: !_busy,
        onSelected: (action) => switch (action) {
          _RowAction.restore => _restoreFromServer(backup),
          _RowAction.keep => _pin(backup),
          _RowAction.saveFile => _saveAsFile(backup),
          _RowAction.delete => _delete(backup),
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: _RowAction.restore,
            enabled: backup.restorable,
            child: Text(l10n.backup_menuRestore),
          ),
          if (backup.kind == ConfigBackupKind.auto)
            PopupMenuItem(value: _RowAction.keep, child: Text(l10n.backup_menuKeep)),
          PopupMenuItem(value: _RowAction.saveFile, child: Text(l10n.backup_menuSaveFile)),
          PopupMenuItem(
            value: _RowAction.delete,
            child: Text(l10n.backup_menuDelete, style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(label,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: color, fontWeight: FontWeight.bold)),
      );

  Widget _buildFileSection(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return _wrapSectionCard(
      sectionId: BackupRestoreScreen.fileSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(context, l10n.backup_fileTitle),
              const SizedBox(height: 8),
              Text(l10n.backup_fileDesc,
                  style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _exportFile,
                    icon: const Icon(Icons.file_download_outlined),
                    label: Text(l10n.backup_export),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _importFile,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: Text(l10n.backup_import),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _RowAction { restore, keep, saveFile, delete }
