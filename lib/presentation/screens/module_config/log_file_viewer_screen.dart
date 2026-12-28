import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/services/module_log_files.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/modem_pin.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/file_export.dart';

/// One log file off the module, read in full and shown line by line.
///
/// Fetched through [ModuleLogFileFetcher]; the share button hands over the same
/// bytes without asking again. The list is `reverse: true`, which shows the
/// newest lines first without scrolling to an unknown extent. The filter is
/// case-insensitive, and the log level letter tints a line.
class LogFileViewerScreen extends StatefulWidget {
  const LogFileViewerScreen({
    super.key,
    required this.path,
    required this.fetcher,
    this.expectedBytes,
  });

  /// The full path on the module.
  final String path;
  final ModuleLogFileFetcher fetcher;

  /// The size from the directory listing, if known. The only total for the
  /// progress bar, since the file server answers chunked.
  final int? expectedBytes;

  @override
  State<LogFileViewerScreen> createState() => _LogFileViewerScreenState();
}

/// Splits a log file into its lines, with the SIM PIN masked ([maskModemPin]):
/// the cellular component logs it in clear on every attempt.
List<String> splitLogLines(Uint8List bytes) => const LineSplitter()
    .convert(maskModemPin(utf8.decode(bytes, allowMalformed: true)));

/// A fetched log file ready for the screen: the bytes with the SIM PIN masked
/// (also what is shared), the lines, and each line in lower case for the
/// filter.
class PreparedLogFile {
  const PreparedLogFile(this.bytes, this.lines, this.lowercase);
  final Uint8List bytes;
  final List<String> lines;
  final List<String> lowercase;
}

PreparedLogFile _prepareLogFile(Uint8List bytes) {
  final lines = splitLogLines(bytes);
  return PreparedLogFile(maskModemPinBytes(bytes),
      lines, [for (final line in lines) line.toLowerCase()]);
}

/// Above this size, decoding, masking and splitting run in an isolate: a file
/// off the streaming route may be 16 MB and would freeze the UI for seconds.
const int _offThreadBytes = 256 * 1024;

/// [PreparedLogFile] for [bytes], off the UI thread for a large file.
Future<PreparedLogFile> prepareLogFile(Uint8List bytes) =>
    bytes.length <= _offThreadBytes
        ? Future.value(_prepareLogFile(bytes))
        : Isolate.run(() => _prepareLogFile(bytes));

/// [maskModemPinBytes] for a file saved without being shown, off the UI thread
/// for a large file.
Future<Uint8List> maskLogFileBytes(Uint8List bytes) =>
    bytes.length <= _offThreadBytes
        ? Future.value(maskModemPinBytes(bytes))
        : Isolate.run(() => maskModemPinBytes(bytes));

final RegExp _levelPattern = RegExp(r'^(?:\S+ \S+ \S+ )?([EWIDV]) \(\d+\) ');

/// The ESP log level letter of a line, `2026-09-19 14:32:10.123 CEST I (12345)
/// tag: …` or bare `I (12345) tag: …`; null for a continuation or anything
/// else.
String? logLevelOf(String line) => _levelPattern.firstMatch(line)?.group(1);

class _LogFileViewerScreenState extends State<LogFileViewerScreen> {
  final TextEditingController _filter = TextEditingController();
  PreparedLogFile? _file;
  List<String> _shown = const [];
  LogFileFetchResult? _failure;
  bool _loading = true;
  bool _exporting = false;

  /// The filter the shown lines were made for; the controller also notifies on
  /// cursor moves, which must not walk the file again.
  String _appliedNeedle = '';
  Timer? _filterDebounce;

  /// Above this many lines the filter waits for a typing pause: one pass over a
  /// 16 MB file is noticeable per keystroke.
  static const int _debounceLines = 20000;
  static const Duration _debounce = Duration(milliseconds: 250);

  /// Bytes fetched so far, and the total if known.
  int _received = 0;
  int? _total;

  List<String> get _lines => _file?.lines ?? const [];

  String get _name => logFileNameOf(widget.path);

  @override
  void initState() {
    super.initState();
    _filter.addListener(_onFilterChanged);
    _load();
  }

  @override
  void dispose() {
    _filterDebounce?.cancel();
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failure = null;
      _received = 0;
      _total = widget.expectedBytes;
    });
    final result = await widget.fetcher.fetch(
      widget.path,
      expectedBytes: widget.expectedBytes,
      onProgress: (received, total) {
        if (!mounted) return;
        setState(() {
          _received = received;
          _total = total;
        });
      },
    );
    if (!mounted) return;
    final prepared = result.ok ? await prepareLogFile(result.bytes!) : null;
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (prepared != null) {
        _file = prepared;
      } else {
        _failure = result;
      }
      _shown = _filtered(_needle);
    });
  }

  String get _needle => _filter.text.trim().toLowerCase();

  List<String> _filtered(String needle) {
    _appliedNeedle = needle;
    final file = _file;
    if (file == null) return const [];
    if (needle.isEmpty) return file.lines;
    return [
      for (var i = 0; i < file.lines.length; i++)
        if (file.lowercase[i].contains(needle)) file.lines[i],
    ];
  }

  void _onFilterChanged() {
    if (_needle == _appliedNeedle) {
      // A cursor move, or the text changed back before the debounce ended.
      _filterDebounce?.cancel();
      // The clear button follows the text, not the filter.
      setState(() {});
      return;
    }
    _filterDebounce?.cancel();
    if (_lines.length > _debounceLines) {
      setState(() {});
      _filterDebounce = Timer(_debounce, _applyFilter);
    } else {
      _applyFilter();
    }
  }

  void _applyFilter() {
    if (!mounted) return;
    setState(() => _shown = _filtered(_needle));
  }

  Future<void> _export() async {
    final bytes = _file?.bytes;
    if (bytes == null || _exporting) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _exporting = true);
    try {
      final saved = await exportBytes(
        context,
        // The module's bytes with the SIM PIN masked.
        bytes: bytes,
        fileName: _name,
        mimeType: 'text/plain',
        subject: _name,
        extensions: const ['txt', 'log'],
      );
      if (!mounted || saved == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(l10n.moduleLogging_downloaded(saved)),
          backgroundColor: AppColors.success,
        ));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _failureText(AppLocalizations l10n, LogFileFetchResult failure) {
    if (failure.unauthorized) return l10n.moduleLogging_downloadUnauthorized;
    if (failure.tooLarge) {
      return widget.fetcher.servesStreamed(widget.path)
          ? l10n.moduleLogging_tooLargeForPhone(_name)
          : l10n.moduleLogging_tooLarge(_name);
    }
    if (failure.noAnswer) return l10n.moduleForm_noAnswer;
    return l10n.moduleLogging_downloadFailed(failure.message);
  }

  Color? _lineColor(String line) => switch (logLevelOf(line)) {
        'E' => AppColors.danger,
        'W' => AppColors.warning,
        'D' || 'V' => AppColors.textTertiary,
        _ => null,
      };

  /// The running fetch: a bar with a percentage, or indeterminate when the
  /// total is unknown.
  Widget _progress(AppLocalizations l10n, ThemeData theme) {
    final total = _total;
    final fraction =
        total != null && total > 0 ? (_received / total).clamp(0.0, 1.0) : null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: fraction, minHeight: 8),
            const SizedBox(height: 12),
            Text(
              fraction == null
                  ? l10n.moduleLogging_downloading
                  : '${l10n.moduleLogging_downloading} '
                      '${(fraction * 100).round()}%',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final failure = _failure;
    final lineStyle = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'RobotoMono',
      fontSize: 11,
      height: 1.35,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
          IconButton(
            tooltip: l10n.moduleLogging_download,
            icon: const Icon(Icons.ios_share),
            onPressed: _file == null || _exporting ? null : _export,
          ),
        ],
      ),
      body: _loading
          ? _progress(l10n, theme)
          : failure != null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(_failureText(l10n, failure),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: AppColors.danger)),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: TextField(
                        controller: _filter,
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.filter_alt_outlined),
                          hintText: l10n.logViewer_filter,
                          suffixIcon: _filter.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: l10n.a11y_clearSearch,
                                  icon: const Icon(Icons.clear),
                                  onPressed: _filter.clear,
                                ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          l10n.logViewer_lines(_shown.length, _lines.length),
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppColors.textTertiary),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _lines.isEmpty
                          ? Center(
                              child: Text(l10n.logViewer_empty,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                      color: AppColors.textTertiary)),
                            )
                          : Scrollbar(
                              child: ListView.builder(
                                reverse: true,
                                padding: withBottomSystemInset(context,
                                    const EdgeInsets.fromLTRB(12, 4, 12, 4)),
                                itemCount: _shown.length,
                                itemBuilder: (context, i) {
                                  final line = _shown[_shown.length - 1 - i];
                                  return SelectableText(
                                    line,
                                    style: lineStyle?.copyWith(
                                        color: _lineColor(line)),
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                ),
    );
  }
}
