import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/direct_connection_service.dart';
import 'package:ovms_connect/core/services/module_log_files.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/module_config/log_file_viewer_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_setting_tables.dart';
import 'package:ovms_connect/presentation/widgets/file_export.dart';
import 'package:ovms_connect/presentation/widgets/module_settings_form.dart';

/// Builds the fetcher for the connected module; overridden in tests.
typedef LogFileFetcherFactory = ModuleLogFileFetcher Function(
    String host, String? apiKey, String? docroot);

/// The module's answer to each command of [deleteLogFileOnModule]; null for a
/// command not sent.
typedef LogFileDeletion = ({
  ModuleWrite? closed,
  ModuleWrite? removed,
  ModuleWrite? reopened,
});

/// Deletes a log file on the module: `log close`, `vfs rm`, `log file` for the
/// one being written ([active]), otherwise only `vfs rm`.
///
/// Outside the page so it runs to its end even if the page is closed; without
/// the reopen the module would not log to a file until the next boot. The file
/// is removed only after a confirmed close (the log task may still hold it).
/// The reopen follows a refused `vfs rm` and an unanswered close too, but not a
/// refused close.
Future<LogFileDeletion> deleteLogFileOnModule(ModuleShell shell, String path,
    {required bool active}) async {
  // Quote before sending anything: a path the shell cannot take must not fail
  // after the close, with no reopen.
  final String quoted;
  try {
    quoted = quoteShellArgument(path);
  } on UnquotableValueException {
    return (
      closed: null,
      removed: const ModuleWrite.unquotable(),
      reopened: null,
    );
  }
  ModuleWrite? closed;
  if (active) {
    closed = await shell.exec('log close');
    if (!closed.ok && !closed.silent) {
      return (closed: closed, removed: null, reopened: null);
    }
  }
  final removed = closed == null || closed.ok
      ? await shell.exec('vfs rm $quoted')
      : null;
  final reopened = active ? await shell.exec('log file') : null;
  return (closed: closed, removed: removed, reopened: reopened);
}

/// The module's system log: its settings and per-component `log level.<tag>`
/// (as `web_cfg_logging.cpp`), the live `log status`, and the log files.
///
/// Open is `log file` without argument, which takes the configured path;
/// `log open` takes the runtime one, which may be outdated. It is offered only
/// while `file.enable` is on. No setting here needs a restart.
///
/// Listing (`vfs ls`) and deleting (`vfs rm`, archives by the glob `<path>.*`)
/// work on every transport. File contents come from the module's web server, so
/// only on the direct connection; [ModuleLogFileFetcher] picks the route.
class LoggingSettingsScreen extends StatefulWidget {
  const LoggingSettingsScreen({
    super.key,
    @visibleForTesting this.shell,
    @visibleForTesting this.fetcherFactory,
  });

  final ModuleShell? shell;
  final LogFileFetcherFactory? fetcherFactory;

  /// Wait for the glob delete. `vfs_rm` unlinks the matches one by one and
  /// answers once at the end, which for many archives exceeds the default 15 s.
  /// On V2 the queue's own window applies instead.
  static const Duration deleteArchivesTimeout = Duration(seconds: 90);

  @override
  State<LoggingSettingsScreen> createState() => _LoggingSettingsScreenState();
}

enum _FilesState { unknown, loading, noPath, noSd, silent, loaded }

/// `level.<tag> → level` from the `log` instances, which `ReadConfig` applies
/// with `SetLoglevel(tag, level)`.
Map<String, String> componentLevelsOf(Map<String, String> log) => {
      for (final e in log.entries)
        if (e.key.startsWith('level.') && e.key.length > 6)
          e.key.substring(6): e.value,
    };

class _LoggingSettingsScreenState extends State<LoggingSettingsScreen> {
  final GlobalKey<ModuleSettingsFormState> _form = GlobalKey();
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());

  ModuleLogStatus? _status;
  bool _busy = false;

  /// The file being fetched, whose row shows a progress bar, and how far it has
  /// got.
  String? _downloadPath;
  int _downloadReceived = 0;
  int? _downloadTotal;

  /// Whether the archives are being deleted, which can take long enough to show
  /// on the button.
  bool _deletingArchives = false;

  /// The web server's document root, for the fetcher's choice of route; null
  /// while it serves no files. Firmware defaults: `/sd`, files on
  /// (`ovms_webserver.cpp`, `ConfigChanged`).
  String? _docroot = '/sd';

  /// The listing and the path it was made for; the form's writes can change the
  /// path.
  _FilesState _filesState = _FilesState.unknown;
  List<ModuleLogFile> _files = const [];
  String? _filesPath;

  @override
  void initState() {
    super.initState();
    _loadStatus();
    _loadWebServer();
  }

  /// Reads `http.server docroot` and `enable.files` once. A module that does
  /// not answer keeps the defaults.
  Future<void> _loadWebServer() async {
    final server = await _shell.configList('http.server');
    if (!mounted || server == null) return;
    setState(() {
      _docroot = configBool(server['enable.files'], fallback: true)
          ? (server['docroot']?.isNotEmpty ?? false ? server['docroot'] : '/sd')
          : null;
    });
  }

  Future<void> _loadStatus() async {
    final output = await _shell.run('log status');
    if (!mounted) return;
    setState(() {
      _status = output == null || looksLikeShellError(output)
          ? null
          : parseLogStatus(output);
    });
  }

  Future<void> _reloadAll() async {
    _filesPath = null;
    await Future.wait([
      _loadStatus(),
      _loadWebServer(),
      _form.currentState?.reload() ?? Future.value(),
    ]);
  }

  void _say(String message, Color color) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));

  void _report(ModuleWrite result, {String? success}) {
    final l10n = AppLocalizations.of(context)!;
    if (result.ok) {
      if (success != null) _say(success, AppColors.success);
    } else {
      _say(
        result.silent
            ? l10n.moduleForm_noAnswer
            : result.unquotable
                ? l10n.moduleForm_unquotable
                : l10n.moduleForm_rejected(
                    result.output.isEmpty ? '—' : result.output),
        AppColors.danger,
      );
    }
  }


  Future<void> _closeFile() async {
    setState(() => _busy = true);
    final result = await _shell.exec('log close');
    if (!mounted) return;
    setState(() => _busy = false);
    _report(result, success: result.output);
    await _loadStatus();
  }

  Future<void> _openFile() async {
    setState(() => _busy = true);
    // Without an argument `log file` takes the configured `file.path` the form
    // shows, not `m_logfile_path`, which may be a previous one.
    final result = await _shell.exec('log file');
    if (!mounted) return;
    setState(() => _busy = false);
    _report(result, success: result.output);
    await _loadStatus();
  }


  Future<String?> _pickLevel(String title, String current) {
    final l10n = AppLocalizations.of(context)!;
    return showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          RadioGroup<String>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final choice in logLevelChoices)
                  RadioListTile<String>(
                    value: choice.value,
                    title: Text(choice.label(l10n)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _writeComponentLevel(String tag, String level) async {
    setState(() => _busy = true);
    final result = await _shell.configSet('log', 'level.$tag', level);
    if (!mounted) return;
    setState(() => _busy = false);
    _report(result);
    if (result.ok) await _form.currentState?.reload();
  }

  Future<void> _editComponentLevel(String tag, String current) async {
    final level = await _pickLevel(tag, current);
    if (level == null || level == current || !mounted) return;
    await _writeComponentLevel(tag, level);
  }

  /// Removes `level.<tag>` and sets the tag back to the default by hand.
  /// `ReadConfig` resets all tags via `SetLoglevel("*", …)` only while a default
  /// `level` is stored; otherwise the tag keeps its level until the next boot.
  Future<void> _removeComponentLevel(String tag) async {
    // Quote before removing: a tag the shell cannot take would throw after the
    // removal and leave the page busy.
    final String quotedTag;
    try {
      quotedTag = quoteShellArgument(tag);
    } on UnquotableValueException {
      _report(const ModuleWrite.unquotable());
      return;
    }
    setState(() => _busy = true);
    final result = await _shell.configRm('log', 'level.$tag');
    if (!mounted) return;
    if (result.ok) {
      final stored = _form.currentState?.values['log']?['level'] ?? '';
      final level = logLevelChoices.any((c) => c.value == stored) ? stored : 'info';
      await _shell.exec('log level $level $quotedTag');
      if (!mounted) return;
    }
    setState(() => _busy = false);
    _report(result);
    if (result.ok) await _form.currentState?.reload();
  }

  Future<void> _addComponentLevel() async {
    final entry = await showDialog<(String, String)>(
      context: context,
      builder: (context) => const _ComponentLevelDialog(),
    );
    if (entry == null || !mounted) return;
    await _writeComponentLevel(entry.$1, entry.$2);
  }


  ModuleLogFileFetcher _fetcher() {
    final provider = context.read<OvmsDataProvider>();
    final host = provider.directService.currentHost ??
        DirectConnectionService.defaultHost;
    final apiKey = provider.activeVehicle?.moduleApiKey;
    return (widget.fetcherFactory ??
        (host, apiKey, docroot) =>
            ModuleLogFileFetcher(host: host, apiKey: apiKey, docroot: docroot))(
        host, apiKey, _docroot);
  }

  /// Lists the log files of [path]. Called on every reload, and from the card's
  /// build when the path is not the one listed.
  Future<void> _loadFiles(String path) async {
    if (!mounted) return;
    if (_filesPath == path && _filesState != _FilesState.unknown) return;
    _filesPath = path;
    if (path.isEmpty) {
      setState(() {
        _filesState = _FilesState.noPath;
        _files = const [];
      });
      return;
    }
    // A directory the shell cannot take must not throw with the card stuck on
    // loading.
    final String quotedDirectory;
    try {
      quotedDirectory = quoteShellArgument(logDirectoryOf(path));
    } on UnquotableValueException {
      setState(() {
        _filesState = _FilesState.silent;
        _files = const [];
      });
      return;
    }
    setState(() => _filesState = _FilesState.loading);
    if (isOnSdCard(path)) {
      final sd = await _shell.run('sd status');
      if (!mounted || _filesPath != path) return;
      if (sd == null) {
        setState(() => _filesState = _FilesState.silent);
        return;
      }
      if (!sdCardAvailable(sd)) {
        setState(() {
          _filesState = _FilesState.noSd;
          _files = const [];
        });
        return;
      }
    }
    final listing = await _shell.run('vfs ls $quotedDirectory');
    if (!mounted || _filesPath != path) return;
    setState(() {
      if (listing == null) {
        _filesState = _FilesState.silent;
      } else {
        _filesState = _FilesState.loaded;
        _files = logFilesOf(parseVfsListing(listing), path);
      }
    });
  }

  Future<void> _refreshFiles() async {
    final path = _filesPath;
    _filesPath = null;
    if (path != null) await _loadFiles(path);
    await _loadStatus();
  }

  /// Refuses a file past the route's bound before asking: on `/api/file` the
  /// module loads the whole file into PSRAM first, so the fetch's own cap does
  /// not protect it. The listed size is rounded to one decimal of its unit, so
  /// the fetch's cap still backs this up. The message fits the route.
  bool _refuseIfTooLarge(ModuleLogFile file) {
    final size = file.entry.size;
    if (size == null) return false;
    final fetcher = _fetcher();
    if (size <= fetcher.maxBytesFor(file.path)) return false;
    final l10n = AppLocalizations.of(context)!;
    _say(
      fetcher.servesStreamed(file.path)
          ? l10n.moduleLogging_tooLargeForPhone(file.name)
          : l10n.moduleLogging_tooLarge(file.name),
      AppColors.danger,
    );
    return true;
  }

  void _view(ModuleLogFile file) {
    if (_refuseIfTooLarge(file)) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LogFileViewerScreen(
          path: file.path,
          fetcher: _fetcher(),
          expectedBytes: file.entry.size,
        ),
      ),
    );
  }

  Future<void> _download(ModuleLogFile file) async {
    if (_refuseIfTooLarge(file)) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _downloadPath = file.path;
      _downloadReceived = 0;
      _downloadTotal = file.entry.size;
    });
    try {
      final result = await _fetcher().fetch(
        file.path,
        expectedBytes: file.entry.size,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _downloadReceived = received;
            _downloadTotal = total;
          });
        },
      );
      if (!mounted) return;
      if (!result.ok) {
        _say(
          result.unauthorized
              ? l10n.moduleLogging_downloadUnauthorized
              : result.tooLarge
                  ? l10n.moduleLogging_tooLarge(file.name)
                  : result.noAnswer
                      ? l10n.moduleForm_noAnswer
                      : l10n.moduleLogging_downloadFailed(result.message),
          AppColors.danger,
        );
        return;
      }
      // Masks the SIM PIN the cellular component logs in clear, off the UI
      // thread for a large file.
      final masked = await maskLogFileBytes(result.bytes!);
      if (!mounted) return;
      final saved = await exportBytes(
        context,
        bytes: masked,
        fileName: file.name,
        mimeType: 'text/plain',
        subject: file.name,
        extensions: const ['txt', 'log'],
      );
      if (!mounted || saved == null) return;
      _say(l10n.moduleLogging_downloaded(saved), AppColors.success);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _downloadPath = null;
        });
      }
    }
  }

  /// The row of the file being fetched: a bar with a percentage, or
  /// indeterminate when the total is unknown.
  Widget _downloadProgress(AppLocalizations l10n, ThemeData theme) {
    final total = _downloadTotal;
    final fraction = total != null && total > 0
        ? (_downloadReceived / total).clamp(0.0, 1.0)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          fraction == null
              ? l10n.moduleLogging_downloading
              : '${l10n.moduleLogging_downloading} '
                  '${(fraction * 100).round()}%',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(value: fraction, minHeight: 4),
      ],
    );
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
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
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  /// Deletes a log file. An active one is closed first and reopened (`log
  /// file`, empty) after: the firmware builds with `CONFIG_FATFS_FS_LOCK=0`, so
  /// unlinking an open file succeeds and the module keeps writing into it.
  ///
  /// Whether it is active is asked again here, since the status card may be
  /// stale: that would turn logging back on under a switch that is off, or
  /// unlink an open file. Without an answer nothing is deleted.
  Future<void> _delete(ModuleLogFile file) async {
    final l10n = AppLocalizations.of(context)!;
    var active = false;
    if (file.isCurrent) {
      setState(() => _busy = true);
      await _loadStatus();
      if (!mounted) return;
      setState(() => _busy = false);
      final status = _status;
      if (status == null) {
        _say(l10n.moduleForm_noAnswer, AppColors.danger);
        return;
      }
      // Active for this file only: the module may log to another one opened
      // from the console, which must not be closed.
      final logPath = status.path;
      active = status.fileLogging && (logPath == null || logPath == file.path);
    }
    final confirmed = await _confirm(
      l10n.moduleLogging_deleteTitle(file.name),
      active ? l10n.moduleLogging_deleteCurrentBody : l10n.moduleLogging_deleteBody,
      l10n.moduleLogging_delete,
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    final LogFileDeletion outcome;
    try {
      outcome = await deleteLogFileOnModule(_shell, file.path, active: active);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    final closed = outcome.closed;
    if (closed != null && !closed.ok) {
      _report(closed);
    } else if (outcome.removed case final removed?) {
      _report(removed, success: l10n.moduleLogging_deleted);
    }
    final reopened = outcome.reopened;
    if (reopened != null && !reopened.ok) _report(reopened);
    await _refreshFiles();
  }

  Future<void> _deleteArchives() async {
    final l10n = AppLocalizations.of(context)!;
    final path = _filesPath;
    if (path == null || path.isEmpty) return;
    final confirmed = await _confirm(
      l10n.moduleLogging_deleteAllTitle,
      l10n.moduleLogging_deleteAllBody(logFileNameOf(path)),
      l10n.moduleLogging_deleteAllArchives,
    );
    if (!confirmed) return;
    final String quotedGlob;
    try {
      quotedGlob = quoteShellArgument(logArchiveGlob(path));
    } on UnquotableValueException {
      _report(const ModuleWrite.unquotable());
      return;
    }
    setState(() {
      _busy = true;
      _deletingArchives = true;
    });
    final ModuleWrite result;
    try {
      result = await _shell.exec('vfs rm $quotedGlob',
          timeout: LoggingSettingsScreen.deleteArchivesTimeout);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _deletingArchives = false;
        });
      }
    }
    if (!mounted) return;
    _report(result, success: l10n.moduleLogging_deleted);
    await _refreshFiles();
  }


  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final direct =
        context.select<OvmsDataProvider, bool>((p) => p.isDirectMode);
    final enabled = connected && !_busy;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.moduleLogging_title),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            icon: const Icon(Icons.refresh),
            onPressed: _reloadAll,
          ),
        ],
      ),
      body: ModuleSettingsForm(
        key: _form,
        shell: _shell,
        sections: loggingSections,
        headerBuilder: (context, values) => [
          _statusCard(l10n, theme, enabled, values['log'] ?? const {}),
        ],
        // Every `log` write can reopen or close the file. Read the status after
        // the write, not from the build, or `log status` would race a `log
        // close` still on its way.
        onWritten: (_, __) => _loadStatus(),
        footerBuilder: (context, values) {
          final log = values['log'];
          if (log != null) {
            final path = log['file.path'] ?? '';
            if (path != _filesPath) {
              WidgetsBinding.instance
                  .addPostFrameCallback((_) => _loadFiles(path));
            }
          }
          return [
            _componentsCard(l10n, theme, enabled, log ?? const {}),
            _filesCard(l10n, theme, enabled, direct: direct, loaded: log != null),
          ];
        },
      ),
    );
  }

  Widget _card(ThemeData theme, String title, List<Widget> children,
          {Key? key}) =>
      Card(
        key: key,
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

  Widget _intro(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Text(text,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary)),
      );

  Widget _row(ThemeData theme, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: Text(label,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: AppColors.textSecondary)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
          ],
        ),
      );

  Widget _statusCard(AppLocalizations l10n, ThemeData theme, bool enabled,
      Map<String, String> log) {
    final status = _status;
    // Open is for a file that should be open and is not (closed by hand, card
    // missing at boot). With the switch off, use the switch.
    final canOpen = configBool(log['file.enable'], fallback: false) &&
        (log['file.path'] ?? '').isNotEmpty;
    return _card(theme, l10n.moduleServer_sectionStatus, [
      if (status == null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(l10n.moduleWifi_statusUnknown,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textTertiary)),
        )
      else ...[
        _row(
          theme,
          l10n.moduleLogging_fileEnable,
          status.fileLogging
              ? l10n.moduleLogging_fileActive
              : l10n.moduleLogging_fileInactive,
        ),
        if (status.path != null)
          _row(theme, l10n.moduleLogging_filePath, status.path!),
        if (status.fileLogging && status.currentSize != null)
          _row(theme, l10n.moduleLogging_currentSize, status.currentSize!),
        ExpansionTile(
          title: Text(l10n.moduleWifi_details, style: theme.textTheme.bodyMedium),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          shape: const Border(),
          collapsedShape: const Border(),
          children: [
            SelectableText(status.raw,
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontFamily: 'RobotoMono')),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (status.fileLogging)
                FilledButton.tonalIcon(
                  onPressed: enabled ? _closeFile : null,
                  icon: const Icon(Icons.eject_outlined),
                  label: Text(l10n.moduleLogging_closeFile),
                )
              else if (canOpen)
                FilledButton.tonalIcon(
                  onPressed: enabled ? _openFile : null,
                  icon: const Icon(Icons.play_arrow_outlined),
                  label: Text(l10n.moduleLogging_openFile),
                ),
            ],
          ),
        ),
        if (status.fileLogging)
          _intro(theme, l10n.moduleLogging_closeFileHelp),
      ],
    ]);
  }

  String _levelName(AppLocalizations l10n, String value) {
    for (final choice in logLevelChoices) {
      if (choice.value == value) return choice.label(l10n);
    }
    return value;
  }

  Widget _componentsCard(AppLocalizations l10n, ThemeData theme, bool enabled,
      Map<String, String> log) {
    final levels = componentLevelsOf(log);
    final tags = levels.keys.toList()..sort();
    return _card(theme, l10n.moduleLogging_sectionComponents, [
      _intro(theme, l10n.moduleLogging_componentsIntro),
      if (tags.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(l10n.moduleLogging_componentsEmpty,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textTertiary)),
        ),
      for (final tag in tags)
        ListTile(
          dense: true,
          enabled: enabled,
          title: Text(tag, style: const TextStyle(fontFamily: 'RobotoMono')),
          subtitle: Text(_levelName(l10n, levels[tag]!),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary)),
          trailing: IconButton(
            tooltip: l10n.moduleLogging_removeComponent,
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: enabled ? () => _removeComponentLevel(tag) : null,
          ),
          onTap: () => _editComponentLevel(tag, levels[tag]!),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: enabled ? _addComponentLevel : null,
            icon: const Icon(Icons.add),
            label: Text(l10n.moduleLogging_addComponent),
          ),
        ),
      ),
    ]);
  }

  Widget _filesCard(AppLocalizations l10n, ThemeData theme, bool enabled,
      {required bool direct, required bool loaded}) {
    final locale = Localizations.localeOf(context).toString();
    final format = DateFormat.yMd(locale).add_Hm();
    final hasArchives = _files.any((f) => !f.isCurrent);
    return _card(theme, l10n.moduleLogging_sectionFiles, [
      _intro(theme, l10n.moduleLogging_filesIntro),
      // Listing and deleting work anywhere; the contents need the module's web
      // server, which only the direct link reaches.
      if (!direct) _intro(theme, l10n.moduleLogging_filesNeedDirect),
      // The path comes from the form's `config list log`. Without that answer no
      // listing is on its way, so no spinner.
      if (!loaded)
        _note(theme, l10n.moduleForm_noAnswer)
      else
        switch (_filesState) {
          _FilesState.unknown || _FilesState.loading => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            ),
          _FilesState.noPath => _note(theme, l10n.moduleLogging_filesNoPath),
          _FilesState.noSd => _note(theme, l10n.moduleLogging_filesNoSd),
          _FilesState.silent => _note(theme, l10n.moduleForm_noAnswer),
          _FilesState.loaded when _files.isEmpty =>
            _note(theme, l10n.moduleLogging_filesEmpty),
          _FilesState.loaded => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final file in _files)
                  ListTile(
                    dense: true,
                    enabled: enabled,
                    leading: Icon(
                      file.isCurrent
                          ? Icons.description_outlined
                          : Icons.inventory_2_outlined,
                      color: AppColors.accentPrimary.withValues(alpha: 0.8),
                    ),
                    title: Text(file.name,
                        style: const TextStyle(fontFamily: 'RobotoMono'),
                        overflow: TextOverflow.ellipsis),
                    subtitle: _downloadPath == file.path
                        ? _downloadProgress(l10n, theme)
                        : Text(
                            [
                              file.entry.sizeText,
                              if (file.entry.modified != null)
                                format.format(file.entry.modified!),
                              if (file.isCurrent)
                                l10n.moduleLogging_fileCurrent,
                            ].join(' · '),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                    trailing: PopupMenuButton<_FileAction>(
                      enabled: enabled,
                      tooltip: l10n.moduleLogging_fileActions,
                      onSelected: (action) {
                        switch (action) {
                          case _FileAction.view:
                            _view(file);
                          case _FileAction.download:
                            _download(file);
                          case _FileAction.delete:
                            _delete(file);
                        }
                      },
                      itemBuilder: (context) => [
                        if (direct) ...[
                          PopupMenuItem(
                            value: _FileAction.view,
                            child: ListTile(
                              leading: const Icon(Icons.visibility_outlined),
                              title: Text(l10n.moduleLogging_view),
                            ),
                          ),
                          PopupMenuItem(
                            value: _FileAction.download,
                            child: ListTile(
                              leading: const Icon(Icons.download_outlined),
                              title: Text(l10n.moduleLogging_download),
                            ),
                          ),
                        ],
                        PopupMenuItem(
                          value: _FileAction.delete,
                          child: ListTile(
                            leading: Icon(Icons.delete_outline,
                                color: AppColors.danger),
                            title: Text(l10n.moduleLogging_delete,
                                style: TextStyle(color: AppColors.danger)),
                          ),
                        ),
                      ],
                    ),
                    onTap: enabled && direct ? () => _view(file) : null,
                  ),
              ],
            ),
        },
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: enabled && loaded ? _refreshFiles : null,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.apiError_retry),
            ),
            if (hasArchives)
              OutlinedButton.icon(
                onPressed: enabled ? _deleteArchives : null,
                icon: _deletingArchives
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.danger),
                      )
                    : Icon(Icons.delete_sweep_outlined,
                        color: AppColors.danger),
                label: Text(l10n.moduleLogging_deleteAllArchives,
                    style: TextStyle(color: AppColors.danger)),
              ),
          ],
        ),
      ),
    ]);
  }

  Widget _note(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Text(text,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: AppColors.textTertiary)),
      );
}

enum _FileAction { view, download, delete }

/// Adds a per-component level (tag and level). Owns its controller, so it is
/// disposed with the dialog's element.
class _ComponentLevelDialog extends StatefulWidget {
  const _ComponentLevelDialog();

  @override
  State<_ComponentLevelDialog> createState() => _ComponentLevelDialogState();
}

class _ComponentLevelDialogState extends State<_ComponentLevelDialog> {
  final TextEditingController _tag = TextEditingController();
  String _level = 'debug';
  String? _error;

  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    final tag = _tag.text.trim();
    if (tag.isEmpty || !isPlainConfigValue(tag)) {
      setState(() => _error = l10n.moduleLogging_componentTagInvalid);
      return;
    }
    Navigator.pop(context, (tag, _level));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.moduleLogging_addComponent),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _tag,
              autofocus: true,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.moduleLogging_componentTag,
                helperText: l10n.moduleLogging_componentTagHelp,
                helperMaxLines: 3,
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            Text(l10n.moduleLogging_componentLevel,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary)),
            RadioGroup<String>(
              groupValue: _level,
              onChanged: (v) => setState(() => _level = v ?? _level),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final choice in logLevelChoices)
                    RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: choice.value,
                      title: Text(choice.label(l10n)),
                    ),
                ],
              ),
            ),
          ],
        ),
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
