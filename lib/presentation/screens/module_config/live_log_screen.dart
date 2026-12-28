import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_live_log.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/module_config/log_file_viewer_screen.dart'
    show logLevelOf;
import 'package:ovms_connect/presentation/widgets/file_export.dart';

/// The module's log as it happens, off the direct link, see [ModuleLiveLog].
///
/// The list is `reverse: true`, which keeps the newest line on screen without
/// scrolling to an extent the lazy list does not know. Away from the bottom,
/// new lines would push the one being read, so the view freezes on a snapshot
/// and a chip counts the lines since; the pause button does the same.
///
/// Saving hands the whole buffer to [exportBytes], not the filtered view.
class LiveLogScreen extends StatefulWidget {
  const LiveLogScreen({super.key});

  @override
  State<LiveLogScreen> createState() => _LiveLogScreenState();
}

class _LiveLogScreenState extends State<LiveLogScreen> {
  final TextEditingController _filter = TextEditingController();
  final ScrollController _scroll = ScrollController();
  late final ModuleLiveLog _log = context.read<OvmsDataProvider>().liveLog;

  /// The snapshot shown while away from the bottom or paused; null while
  /// following the live buffer.
  List<LiveLogLine>? _frozen;

  /// [ModuleLiveLog.received] when [_frozen] was taken.
  int _frozenAt = 0;
  bool _paused = false;
  bool _scrolledAway = false;
  bool _exporting = false;

  /// The filter text last built for; the controller also notifies on cursor
  /// moves.
  String _filterText = '';

  /// The lines last shown and what they were derived from; recomputed only when
  /// the buffer, the snapshot or the filter changes.
  List<LiveLogLine> _shown = const [];
  List<LiveLogLine>? _shownFrozen;
  int _shownRevision = -1;
  String? _shownNeedle;

  /// Lower-case form per line, so filtering does not redo it on every rebuild.
  final Expando<String> _lowercase = Expando();

  /// Pixels from the bottom past which the reader has left it; below that the
  /// list is only settling after a new line.
  static const double _awayThreshold = 24;

  @override
  void initState() {
    super.initState();
    _log.addListener(_onLog);
    _filter.addListener(_onFilter);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _log.removeListener(_onLog);
    _filter.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onLog() {
    if (!mounted) return;
    setState(() {});
  }

  void _onFilter() {
    if (_filter.text == _filterText) return;
    setState(() => _filterText = _filter.text);
  }

  List<LiveLogLine> _shownFor(String needle) {
    final frozen = _frozen;
    final revision = frozen == null ? _log.revision : -1;
    if (identical(frozen, _shownFrozen) &&
        revision == _shownRevision &&
        needle == _shownNeedle) {
      return _shown;
    }
    final source = frozen ?? _log.lines;
    _shown = needle.isEmpty
        // A snapshot never changes; the live buffer does, so copy it for the
        // builder to index.
        ? frozen ?? List<LiveLogLine>.of(source)
        : [
            for (final line in source)
              if (!line.isMarker &&
                  (_lowercase[line] ??= line.text.toLowerCase())
                      .contains(needle))
                line,
          ];
    _shownFrozen = frozen;
    _shownRevision = revision;
    _shownNeedle = needle;
    return _shown;
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final away = _scroll.offset > _awayThreshold;
    if (away == _scrolledAway) return;
    setState(() {
      _scrolledAway = away;
      if (away) {
        _freeze();
      } else if (!_paused) {
        _frozen = null;
      }
    });
  }

  /// Takes the snapshot unless one is held: a pause while scrolled up must keep
  /// the snapshot and its count of lines arrived since.
  void _freeze() {
    if (_frozen != null) return;
    _frozen = List.of(_log.lines);
    _frozenAt = _log.received;
  }

  bool get _frozenNow => _paused || _scrolledAway;

  void _togglePause() {
    setState(() {
      _paused = !_paused;
      if (_paused) {
        _freeze();
      } else {
        _jumpToNewest();
      }
    });
  }

  void _jumpToNewest() {
    _paused = false;
    _scrolledAway = false;
    _frozen = null;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _clear() {
    _log.clear();
    setState(() {
      _frozen = _frozenNow ? <LiveLogLine>[] : null;
      _frozenAt = _log.received;
    });
  }

  Future<void> _export() async {
    if (_exporting || _log.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final vehicle =
        context.read<OvmsDataProvider>().activeVehicle?.id ?? 'module';
    // `2026-09-20 14:32:10.123 +0200` → `20260920-143210`.
    final stamp = formatLiveLogStamp(DateTime.now())
        .substring(0, 19)
        .replaceAll('-', '')
        .replaceAll(':', '')
        .replaceAll(' ', '-');
    final name = 'ovms-live-log-$vehicle-$stamp.txt';
    setState(() => _exporting = true);
    try {
      final saved = await exportBytes(
        context,
        bytes: _log.toBytes(),
        fileName: name,
        mimeType: 'text/plain',
        subject: name,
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

  Color? _lineColor(String line) => switch (logLevelOf(line)) {
        'E' => AppColors.danger,
        'W' => AppColors.warning,
        'D' || 'V' => AppColors.textTertiary,
        _ => null,
      };

  /// `14:32:10.123`, without the date.
  static String _clock(DateTime t) => formatLiveLogStamp(t).substring(11, 23);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final direct =
        context.select<OvmsDataProvider, bool>((p) => p.isDirectMode);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);

    final source = _frozen ?? _log.lines;
    final needle = _filter.text.trim().toLowerCase();
    final shown = _shownFor(needle);
    final total = source.length;
    final newLines = _frozenNow ? _log.received - _frozenAt : 0;

    final lineStyle = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'RobotoMono',
      fontSize: 11,
      height: 1.35,
    );
    final stampStyle = lineStyle?.copyWith(color: AppColors.textTertiary);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.moduleLiveLog_title),
        actions: [
          IconButton(
            tooltip: _paused ? l10n.liveLog_resume : l10n.liveLog_pause,
            icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
            onPressed: _togglePause,
          ),
          IconButton(
            tooltip: l10n.liveLog_clear,
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _log.isEmpty && (_frozen?.isEmpty ?? true) ? null : _clear,
          ),
          IconButton(
            tooltip: l10n.liveLog_save,
            icon: const Icon(Icons.ios_share),
            onPressed: _log.isEmpty || _exporting ? null : _export,
          ),
        ],
      ),
      body: Column(
        children: [
          if (!direct || !connected)
            Container(
              width: double.infinity,
              color: AppColors.warning.withValues(alpha: 0.15),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Text(
                l10n.liveLog_needsDirect,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textPrimary),
              ),
            ),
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
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _log.droppedLines > 0
                        ? '${l10n.logViewer_lines(shown.length, total)} · '
                            '${l10n.liveLog_olderDropped(_log.maxLines)}'
                        : l10n.logViewer_lines(shown.length, total),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.textTertiary),
                  ),
                ),
                if (_paused)
                  Text(l10n.liveLog_paused,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.warning)),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                if (shown.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        total == 0 ? l10n.liveLog_empty : l10n.logViewer_noMatch,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: AppColors.textTertiary),
                      ),
                    ),
                  )
                else
                  Scrollbar(
                    controller: _scroll,
                    child: ListView.builder(
                      controller: _scroll,
                      reverse: true,
                      padding: withBottomSystemInset(
                          context, const EdgeInsets.fromLTRB(12, 4, 12, 4)),
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final line = shown[shown.length - 1 - i];
                        if (line.isMarker) {
                          final marker = line.link == OvmsMqttState.connected
                              ? l10n.liveLog_markerConnected
                              : l10n.liveLog_markerLost;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '— $marker —',
                              style: lineStyle?.copyWith(
                                color: AppColors.accentPrimary,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          );
                        }
                        return SelectableText.rich(
                          TextSpan(children: [
                            TextSpan(
                                text: '${_clock(line.receivedAt)} ',
                                style: stampStyle),
                            TextSpan(
                                text: line.text,
                                style: lineStyle?.copyWith(
                                    color: _lineColor(line.text))),
                          ]),
                          style: lineStyle,
                        );
                      },
                    ),
                  ),
                if (newLines > 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 12 + MediaQuery.paddingOf(context).bottom,
                    child: Center(
                      child: ActionChip(
                        avatar: const Icon(Icons.arrow_downward, size: 16),
                        label: Text(l10n.liveLog_newLines(newLines)),
                        onPressed: () => setState(_jumpToNewest),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
