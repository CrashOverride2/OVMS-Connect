import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'package:ovms_connect/core/api/pyovms_config_api_service.dart';
import 'package:ovms_connect/core/models/pyovms_config_models.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';

/// The history records a module uploaded to the PyOVMS server: first the record
/// types, then the records of one type.
///
/// Types are a convention of the sending vehicle module; one without a
/// definition on the server renders with `F1..Fn` columns instead of names.
class PyovmsDataLogsScreen extends StatefulWidget {
  const PyovmsDataLogsScreen({super.key, required this.vehicleId});

  final String vehicleId;

  @override
  State<PyovmsDataLogsScreen> createState() => _PyovmsDataLogsScreenState();
}

class _PyovmsDataLogsScreenState extends State<PyovmsDataLogsScreen> {
  final PyovmsConfigApiService _api = PyovmsConfigApiService();

  bool _loading = true;
  Object? _error;
  List<DataLogType> _types = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final types = await _api.fetchDataLogTypes(widget.vehicleId);
      if (!mounted) return;
      setState(() {
        _types = types;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.pyovmsLogs_dataTitle,
          style: theme.appBarTheme.titleTextStyle,
        ),
      ),
      // No SafeArea: the list pads itself, see withBottomSystemInset.
      body: _buildBody(context, l10n),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ApiErrorView(error: _error, onRetry: _load);

    final theme = Theme.of(context);
    if (_types.isEmpty) {
      // The module uploads nothing until session logs are switched on, so an
      // empty list usually means "not enabled yet"; say how.
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.inbox_outlined,
                  size: 44, color: AppColors.textTertiary),
              const SizedBox(height: 14),
              Text(
                l10n.pyovmsLogs_noData,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.pyovmsLogs_enableHint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    // The same format as the record rows and the crash list.
    final timeFormat = DateFormat.yMd().add_Hms();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
        itemCount: _types.length,
        itemBuilder: (context, index) {
          final type = _types[index];
          return Card(
            child: ListTile(
              leading: Icon(Icons.table_rows_outlined,
                  color: AppColors.accentPrimary.withValues(alpha: 0.8)),
              title: Text(
                type.recordType,
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: AppColors.textPrimary),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (type.description != null) Text(type.description!),
                  Text(l10n.pyovmsLogs_recordCount(type.totalRecords)),
                  if (type.first != null && type.last != null)
                    Text(l10n.pyovmsLogs_period(
                      timeFormat.format(type.first!),
                      timeFormat.format(type.last!),
                    )),
                ],
              ),
              trailing:
                  const Icon(Icons.arrow_forward_ios_rounded, size: 16),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => _DataLogRecordsScreen(
                    vehicleId: widget.vehicleId,
                    type: type,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The records of a single type, oldest page last.
///
/// Rows are wide (a trip record has 36 fields), so the table scrolls
/// horizontally inside each card, not the page.
class _DataLogRecordsScreen extends StatefulWidget {
  const _DataLogRecordsScreen({required this.vehicleId, required this.type});

  final String vehicleId;
  final DataLogType type;

  @override
  State<_DataLogRecordsScreen> createState() => _DataLogRecordsScreenState();
}

class _DataLogRecordsScreenState extends State<_DataLogRecordsScreen> {
  final PyovmsConfigApiService _api = PyovmsConfigApiService();
  static const int _pageSize = 25;

  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  final List<DataLogRecord> _records = [];
  List<String> _headers = const [];
  int _page = 1;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _api.fetchDataLogRecords(
        vehicleId: widget.vehicleId,
        recordType: widget.type.recordType,
        page: 1,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _records
          ..clear()
          ..addAll(page.records);
        _headers = page.headers;
        _hasMore = page.hasMore;
        _page = 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await _api.fetchDataLogRecords(
        vehicleId: widget.vehicleId,
        recordType: widget.type.recordType,
        page: _page + 1,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _records.addAll(next.records);
        // Headers are sized to the widest record of a page, so keep the longer
        // set.
        if (next.headers.length > _headers.length) _headers = next.headers;
        _hasMore = next.hasMore;
        _page += 1;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(localizeApiError(l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.type.recordType,
          style: theme.appBarTheme.titleTextStyle,
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ApiErrorView(error: _error, onRetry: _load)
              : _buildList(context, l10n),
    );
  }

  Widget _buildList(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    if (_records.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Text(
            l10n.pyovmsLogs_noData,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    final timeFormat = DateFormat.yMd().add_Hms();

    return ListView.builder(
      padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
      itemCount: _records.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _records.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12.0),
            child: Center(
              child: _loadingMore
                  ? const CircularProgressIndicator()
                  : OutlinedButton.icon(
                      onPressed: _loadMore,
                      icon: const Icon(Icons.expand_more, size: 18),
                      label: Text(l10n.pyovmsLogs_loadMore),
                    ),
            ),
          );
        }

        final record = _records[index];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        record.timestamp != null
                            ? timeFormat.format(record.timestamp!)
                            : l10n.valueNotAvailable,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(color: AppColors.textPrimary),
                      ),
                    ),
                    // The module's own record number, as a `xrt` dump on the module
                    // shows it.
                    if (record.recordNumber != null)
                      Text(
                        l10n.pyovmsLogs_recordNumber(record.recordNumber!),
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: AppColors.textTertiary),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                for (int i = 0; i < record.fields.length; i++)
                  _buildField(
                    theme,
                    i < _headers.length ? _headers[i] : 'F${i + 1}',
                    record.fields[i],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// One reading. Empty fields are dropped: a record has a fixed number of
  /// positions, and the module leaves those without a value empty.
  Widget _buildField(ThemeData theme, String name, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Text(name, style: theme.textTheme.bodySmall),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
