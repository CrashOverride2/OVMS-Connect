import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/metric_history_api_service.dart';
import 'package:ovms_connect/core/models/metric_history_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/history/metric_history_chart.dart';
import 'package:ovms_connect/presentation/screens/history/metric_history_chart_data.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';
import 'package:ovms_connect/presentation/widgets/metric_tile.dart';

/// The periods the screen offers. Fixed ones end now; [custom] is picked by the
/// user.
enum HistoryRange {
  hours3(Duration(hours: 3)),
  day(Duration(hours: 24)),
  week(Duration(days: 7)),
  month(Duration(days: 30)),
  year(Duration(days: 365)),
  custom(null);

  const HistoryRange(this.length);

  /// Null for [custom].
  final Duration? length;
}

/// The shortest custom period; below it the server's buckets and the time axis
/// have nothing to show.
const Duration kHistoryMinCustomSpan = Duration(minutes: 10);

String historyRangeLabel(AppLocalizations l10n, HistoryRange range) =>
    switch (range) {
      HistoryRange.hours3 => l10n.history_range3h,
      HistoryRange.day => l10n.history_range24h,
      HistoryRange.week => l10n.history_range7d,
      HistoryRange.month => l10n.history_range30d,
      HistoryRange.year => l10n.history_range1y,
      HistoryRange.custom => l10n.history_rangeCustom,
    };

/// A custom period as the chip names it: `5 Nov 10:00 – 12:30` within a day,
/// both dates otherwise.
String formatHistoryPeriod(String locale, DateTime from, DateTime to) {
  final date = DateFormat.MMMd(locale);
  final time = DateFormat.Hm(locale);
  final sameDay =
      from.year == to.year && from.month == to.month && from.day == to.day;
  return sameDay
      ? '${date.format(from)} ${time.format(from)} – ${time.format(to)}'
      : '${date.format(from)} ${time.format(from)} – '
          '${date.format(to)} ${time.format(to)}';
}

/// The user-facing name of a history metric; an unknown key (from a newer
/// server) is shown as is.
String historyMetricLabel(AppLocalizations l10n, String key) => switch (key) {
      'v.b.soc' => l10n.history_metric_soc,
      'v.b.range.est' => l10n.history_metric_rangeEst,
      'v.b.range.ideal' => l10n.history_metric_rangeIdeal,
      'v.b.soh' => l10n.history_metric_soh,
      'v.b.cac' => l10n.history_metric_cac,
      'v.b.voltage' => l10n.history_metric_voltage,
      'v.b.current' => l10n.history_metric_current,
      'v.b.power' => l10n.history_metric_power,
      'v.b.temp' => l10n.history_metric_batteryTemp,
      'v.b.12v.voltage' => l10n.history_metric_aux,
      'v.b.12v.current' => l10n.history_metric_auxCurrent,
      'v.e.temp' => l10n.history_metric_ambientTemp,
      'v.e.cabintemp' => l10n.history_metric_cabinTemp,
      'v.p.odometer' => l10n.history_metric_odometer,
      _ => key,
    };

String historyGroupLabel(AppLocalizations l10n, String group) =>
    switch (group) {
      'battery' => l10n.history_group_battery,
      'aux' => l10n.history_group_aux,
      'climate' => l10n.history_group_climate,
      'vehicle' => l10n.history_group_vehicle,
      _ => l10n.history_group_other,
    };

IconData historyGroupIcon(String group) => switch (group) {
      'battery' => Icons.battery_charging_full_outlined,
      'aux' => Icons.battery_alert_outlined,
      'climate' => Icons.thermostat_outlined,
      'vehicle' => Icons.directions_car_outlined,
      _ => Icons.show_chart,
    };

/// Maximum decimals of a metric's figures.
int historyPrecision(String key) => switch (key) {
      'v.p.odometer' => 0,
      'v.b.12v.voltage' => 2,
      _ => 1,
    };

/// The time series PyOVMS records for the vehicle (*More* → *History*, PyOVMS
/// only). Lays up to [kHistoryMaxSeries] curves over each other; the choice is
/// kept in [prefsKeyHistorySeries].
class MetricHistoryScreen extends StatefulWidget {
  const MetricHistoryScreen({
    super.key,
    this.isTabletView = false,
    @visibleForTesting this.apiService,
    @visibleForTesting this.clock,
  });

  final bool isTabletView;

  /// Injected by tests, built here otherwise. An injected one is not disposed
  /// with the screen.
  final MetricHistoryApiService? apiService;

  /// "Now" for the range; injected by tests.
  final DateTime Function()? clock;

  /// Points asked for per series. The server thins to this, keeping each
  /// bucket's first, last, lowest and highest value.
  static const int maxPoints = 800;

  @override
  State<MetricHistoryScreen> createState() => _MetricHistoryScreenState();
}

class _MetricHistoryScreenState extends State<MetricHistoryScreen> {
  late final MetricHistoryApiService _api =
      widget.apiService ?? MetricHistoryApiService();

  String? _vehicleId;

  MetricHistoryInfo? _info;
  bool _infoLoading = true;
  Object? _infoError;

  /// The server predates the history: the listing answered a 404 that names no
  /// vehicle.
  bool _unsupported = false;

  /// The curves on the chart, in order: the first sets the left axis.
  List<HistorySeriesChoice> _choices = const [];

  /// The curves the user chose, including those this vehicle lacks. [_choices]
  /// is derived from this on every listing, so a vehicle without a metric or a
  /// failed listing does not lose the choice.
  List<HistorySeriesChoice> _wanted = const [];
  bool _choicesRead = false;

  HistoryRange _range = HistoryRange.day;

  /// The period of [HistoryRange.custom]; kept under other ranges so the dialog
  /// reopens on it.
  DateTimeRange? _customRange;

  /// Per metric, in the server's units; converted at build time, so a unit
  /// change needs no new read.
  final Map<String, MetricHistorySeries> _series = {};
  final Map<String, Object> _seriesErrors = {};
  final Set<String> _seriesLoading = {};

  /// Only the newest read may write; older answers belong to a choice no longer
  /// on screen. The listing has one serial, each metric its own (from
  /// [_seriesSeq]), so adding a curve keeps the others' answers.
  int _infoSerial = 0;
  int _seriesSeq = 0;
  final Map<String, int> _seriesSerials = {};

  /// The zoomed part of the time axis, null for all of it. Held here so rotating
  /// the phone keeps it; a new range drops it.
  final ValueNotifier<HistoryWindow?> _zoom = ValueNotifier(null);

  /// Whether the system bars are hidden for the landscape chart.
  bool _immersive = false;

  @override
  void initState() {
    super.initState();
    _vehicleId = context.read<OvmsDataProvider>().activeVehicle?.id;
    _refresh();
  }

  @override
  void dispose() {
    if (widget.apiService == null) _api.dispose();
    _zoom.dispose();
    if (_immersive) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    super.dispose();
  }

  /// Hides the system bars for the landscape chart and restores the app's
  /// edge-to-edge mode afterwards.
  void _setImmersive(bool on) {
    if (on == _immersive) return;
    _immersive = on;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _immersive != on) return;
      unawaited(SystemChrome.setEnabledSystemUIMode(
          on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge));
    });
  }

  DateTime _now() => (widget.clock ?? DateTime.now)();

  /// Reads the stored curves once. Normalised, since a restored backup is only
  /// checked for its type.
  Future<void> _readChoices() async {
    if (_choicesRead) return;
    _choicesRead = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _wanted = decodeHistorySeries(prefs.getStringList(prefsKeyHistorySeries),
          colorCount: kHistorySeriesColorCount);
    } catch (e) {
      appLog('Metric history: stored curves unreadable: $e');
    }
  }

  /// Called on the user's changes only, never for the fallback a vehicle
  /// without a metric forces.
  Future<void> _saveChoices() async {
    // Keep stored curves this vehicle does not record: they were not on screen
    // to edit. [_choices] count as shown even during a listing, or each would
    // be stored twice.
    final shown = {
      for (final c in _choices) c.metric,
      for (final m in _info?.recordedMetrics ?? const <HistoryMetricInfo>[])
        m.key
    };
    _wanted = [
      ..._choices,
      for (final c in _wanted)
        if (!shown.contains(c.metric)) c,
    ].take(kHistoryMaxSeries).toList();
    final encoded = [for (final c in _wanted) c.encode()];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(prefsKeyHistorySeries, encoded);
    } catch (e) {
      appLog('Metric history: storing the curves failed: $e');
    }
  }

  /// Loads the listing, then every chosen metric's series.
  Future<void> _refresh() async {
    if (!mounted) return;
    final serial = ++_infoSerial;
    // Drops answers of series reads still out.
    _seriesSerials.clear();
    setState(() {
      _infoLoading = true;
      _infoError = null;
      _seriesLoading.clear();
    });
    await _readChoices();
    if (!mounted || serial != _infoSerial) return;
    final vehicleId = _vehicleId;
    MetricHistoryInfo? info;
    Object? error;
    var unsupported = false;
    // No vehicle is no error; the body says so.
    if (vehicleId != null) {
      try {
        info = await _api.getHistoryInfo(vehicleId: vehicleId);
        unsupported = info == null;
      } catch (e) {
        appLog('Metric history: listing failed: $e');
        error = e;
      }
    }
    if (!mounted || serial != _infoSerial) return;
    setState(() {
      _infoLoading = false;
      _infoError = error;
      _unsupported = unsupported;
      _info = info;
      // A failed listing says nothing about what the car records.
      if (info != null) _reconcile(info);
    });
    if (info != null) await _loadAll();
  }

  /// Keeps the curves this vehicle has, or its default metric if none. A
  /// removed curve's data goes too, so its figures never stand under the new
  /// one's title.
  void _reconcile(MetricHistoryInfo info) {
    final recorded = {for (final m in info.recordedMetrics) m.key};
    final kept = [
      for (final c in _wanted)
        if (recorded.contains(c.metric)) c
    ];
    final fallback = info.defaultMetric;
    if (kept.isEmpty && fallback != null) {
      final previous = _wanted.where((c) => c.metric == fallback);
      kept.add(HistorySeriesChoice(
          fallback, previous.isEmpty ? 0 : previous.first.color));
    }
    _choices = kept;
    bool gone(String metric) => !kept.any((c) => c.metric == metric);
    _series.removeWhere((k, _) => gone(k));
    _seriesErrors.removeWhere((k, _) => gone(k));
  }

  ({DateTime from, DateTime to}) _window() {
    final custom = _customRange;
    if (_range == HistoryRange.custom && custom != null) {
      return (from: custom.start, to: custom.end);
    }
    final to = _now();
    return (
      from: to.subtract(_range.length ?? HistoryRange.day.length!),
      to: to
    );
  }

  Future<void> _loadAll() =>
      Future.wait([for (final c in _choices) _loadSeries(c.metric)]);

  bool _isCurrent(String metric, int serial) =>
      mounted &&
      _seriesSerials[metric] == serial &&
      _choices.any((c) => c.metric == metric);

  Future<void> _loadSeries(String metric) async {
    final vehicleId = _vehicleId;
    if (!mounted || vehicleId == null) return;
    final serial = ++_seriesSeq;
    _seriesSerials[metric] = serial;
    final window = _window();
    setState(() {
      _seriesLoading.add(metric);
      _seriesErrors.remove(metric);
    });
    try {
      final series = await _api.getSeries(
        vehicleId: vehicleId,
        metric: metric,
        from: window.from,
        to: window.to,
        maxPoints: MetricHistoryScreen.maxPoints,
      );
      if (!_isCurrent(metric, serial)) return;
      setState(() {
        _series[metric] = series;
        _seriesLoading.remove(metric);
      });
    } catch (e) {
      appLog('Metric history: series $metric failed: $e');
      if (!_isCurrent(metric, serial)) return;
      setState(() {
        _series.remove(metric);
        _seriesErrors[metric] = e;
        _seriesLoading.remove(metric);
      });
    }
  }

  void _replaceMetric(int index, String key) {
    if (index >= _choices.length || _choices[index].metric == key) return;
    if (_choices.any((c) => c.metric == key)) return;
    final old = _choices[index];
    setState(() {
      _choices = [..._choices]..[index] = HistorySeriesChoice(key, old.color);
      _series.remove(old.metric);
      _seriesErrors.remove(old.metric);
      _seriesLoading.remove(old.metric);
      _seriesSerials.remove(old.metric);
    });
    unawaited(_saveChoices());
    unawaited(_loadSeries(key));
  }

  void _addMetric(String key) {
    if (_choices.length >= kHistoryMaxSeries ||
        _choices.any((c) => c.metric == key)) {
      return;
    }
    setState(() {
      _choices = [
        ..._choices,
        HistorySeriesChoice(
            key, nextHistoryColor(_choices, kHistorySeriesColorCount)),
      ];
    });
    unawaited(_saveChoices());
    unawaited(_loadSeries(key));
  }

  void _removeMetric(int index) {
    if (_choices.length <= 1 || index >= _choices.length) return;
    final old = _choices[index];
    setState(() {
      _choices = [..._choices]..removeAt(index);
      _series.remove(old.metric);
      _seriesErrors.remove(old.metric);
      _seriesLoading.remove(old.metric);
      _seriesSerials.remove(old.metric);
    });
    unawaited(_saveChoices());
  }

  void _selectRange(HistoryRange range) {
    if (range == _range) return;
    _zoom.value = null;
    setState(() => _range = range);
    unawaited(_loadAll());
  }

  Future<void> _pickCustomRange() async {
    final now = _now();
    final current = _window();
    final picked = await showDialog<DateTimeRange>(
      context: context,
      builder: (context) => _CustomRangeDialog(
        from: _customRange?.start ?? current.from,
        to: _customRange?.end ?? current.to,
        now: now,
      ),
    );
    if (picked == null || !mounted) return;
    _zoom.value = null;
    setState(() {
      _range = HistoryRange.custom;
      _customRange = picked;
    });
    unawaited(_loadAll());
  }

  /// The active vehicle changed (possible on a tablet). Drops the previous
  /// car's data in the build that noticed and reads again after it. The chosen
  /// curves stay; the listing sorts out which this car has.
  void _onActiveVehicleChanged(String? vehicleId) {
    _vehicleId = vehicleId;
    _infoSerial++;
    _zoom.value = null;
    _seriesSerials.clear();
    _info = null;
    _series.clear();
    _seriesErrors.clear();
    _seriesLoading.clear();
    _unsupported = false;
    _infoError = null;
    _infoLoading = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _vehicleId != vehicleId) return;
      _refresh();
    });
  }

  /// Picks a recorded metric from a sheet: [current] is marked, [taken] (the
  /// other curves) is disabled.
  Future<String?> _pickMetric(AppLocalizations l10n,
      {String? current, Set<String> taken = const {}}) async {
    final info = _info;
    if (info == null) return null;
    // On a tablet the active vehicle can change while the sheet is open; the
    // answer then belongs to the previous one.
    final vehicleId = _vehicleId;
    final recorded = info.recordedMetrics;
    final groups = <String, List<HistoryMetricInfo>>{};
    for (final m in recorded) {
      groups.putIfAbsent(m.group, () => []).add(m);
    }
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, controller) => ListView(
          controller: controller,
          children: [
            for (final entry in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  historyGroupLabel(l10n, entry.key),
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              ),
              for (final m in entry.value)
                ListTile(
                  leading: Icon(historyGroupIcon(m.group)),
                  title: Text(historyMetricLabel(l10n, m.key)),
                  selected: m.key == current,
                  enabled: !taken.contains(m.key),
                  trailing: m.key == current || taken.contains(m.key)
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(m.key),
                ),
            ],
          ],
        ),
      ),
    );
    if (chosen == null || !mounted || _vehicleId != vehicleId) return null;
    if (!(_info?.recordedMetrics.any((m) => m.key == chosen) ?? false)) {
      return null;
    }
    return chosen;
  }

  Future<void> _changeMetric(AppLocalizations l10n, int index) async {
    final current = _choices[index].metric;
    final chosen = await _pickMetric(l10n, current: current, taken: {
      for (final c in _choices)
        if (c.metric != current) c.metric
    });
    if (chosen == null || !mounted) return;
    final at = _choices.indexWhere((c) => c.metric == current);
    if (at >= 0) _replaceMetric(at, chosen);
  }

  Future<void> _pickAddedMetric(AppLocalizations l10n) async {
    final chosen =
        await _pickMetric(l10n, taken: {for (final c in _choices) c.metric});
    if (chosen == null || !mounted) return;
    _addMetric(chosen);
  }

  Future<void> _pickColor(AppLocalizations l10n, int index) async {
    final metric = _choices[index].metric;
    final colors = historySeriesColors();
    final chosen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${l10n.history_seriesColor} · ${historyMetricLabel(l10n, metric)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < colors.length; i++)
                    InkResponse(
                      onTap: () => Navigator.of(context).pop(i),
                      radius: 26,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: colors[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: i == _choices[index].color
                                ? AppColors.textPrimary
                                : AppColors.chartGridline,
                            width: i == _choices[index].color ? 3 : 1,
                          ),
                        ),
                        child: i == _choices[index].color
                            ? Icon(Icons.check,
                                color: AppColors.surfaceBase, size: 22)
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final at = _choices.indexWhere((c) => c.metric == metric);
    if (at < 0 || _choices[at].color == chosen) return;
    setState(() {
      _choices = [..._choices]..[at] = HistorySeriesChoice(metric, chosen);
    });
    unawaited(_saveChoices());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final activeVehicleId =
        context.select<OvmsDataProvider, String?>((p) => p.activeVehicle?.id);
    if (activeVehicleId != _vehicleId) _onActiveVehicleChanged(activeVehicleId);

    final Widget body;
    if (_vehicleId == null) {
      body = _message(context, l10n.shortcuts_no_vehicle, Icons.directions_car);
    } else if (_infoLoading && _info == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_infoError != null) {
      body = ApiErrorView(error: _infoError, onRetry: _refresh);
    } else if (_unsupported) {
      body = _message(context, l10n.history_unsupported, Icons.update);
    } else if (_info == null ||
        _info!.recordedMetrics.isEmpty ||
        _choices.isEmpty) {
      body = _message(
          context,
          _info?.enabled == false
              ? l10n.history_disabled
              : _info?.recording == false
                  ? l10n.history_recordingOff
                  : l10n.history_noMetrics,
          Icons.show_chart);
    } else {
      final chart = _chartLines(context.watch<AppSettingsProvider>());
      // A phone in landscape shows only the chart; a tablet has room in either
      // orientation.
      if (!widget.isTabletView &&
          chart.lines.isNotEmpty &&
          MediaQuery.orientationOf(context) == Orientation.landscape) {
        _setImmersive(true);
        return _fullScreen(context, l10n, chart);
      }
      body = _content(context, l10n, _info!, chart);
    }
    _setImmersive(false);

    final refreshable = RefreshIndicator(onRefresh: _refresh, child: body);
    if (widget.isTabletView) return refreshable;
    return Scaffold(
      appBar: AppBar(
        title:
            Text(l10n.history_title, style: theme.appBarTheme.titleTextStyle),
      ),
      body: refreshable,
    );
  }

  /// A state with nothing to chart; can still be pulled to refresh.
  Widget _message(BuildContext context, String text, IconData icon) {
    final theme = Theme.of(context);
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: withBottomSystemInset(context, const EdgeInsets.all(24)),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 44, color: AppColors.textTertiary),
                  const SizedBox(height: 14),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Each chosen curve in display units, and those with values as chart lines
  /// with their index-aligned metrics.
  ({
    Map<String, MetricHistorySeries> display,
    List<HistoryChartLine> lines,
    List<String> metrics,
  }) _chartLines(AppSettingsProvider settings) {
    final display = <String, MetricHistorySeries>{};
    for (final c in _choices) {
      final raw = _series[c.metric];
      if (raw == null) continue;
      final unit = historyDisplayUnit(raw.unit, settings);
      display[c.metric] = raw.converted(unit.convert, unit.unit);
    }
    final shown = [
      for (final c in _choices)
        if (display[c.metric] case final s? when !s.isEmpty) (c, s),
    ];
    return (
      display: display,
      lines: [
        for (final (c, s) in shown)
          HistoryChartLine(
            series: s,
            color: historySeriesColor(c.color),
            precision: historyPrecision(c.metric),
          ),
      ],
      metrics: [for (final (c, _) in shown) c.metric],
    );
  }

  /// The full-screen landscape chart: back button, curve names, period, and the
  /// same zoom window as in portrait.
  Widget _fullScreen(
    BuildContext context,
    AppLocalizations l10n,
    ({
      Map<String, MetricHistorySeries> display,
      List<HistoryChartLine> lines,
      List<String> metrics,
    }) chart,
  ) {
    final theme = Theme.of(context);
    final locale = context.read<AppSettingsProvider>().localeCode;
    final custom = _customRange;
    final period = _range == HistoryRange.custom && custom != null
        ? formatHistoryPeriod(locale, custom.start, custom.end)
        : historyRangeLabel(l10n, _range);
    final legendStyle = theme.textTheme.bodySmall;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 12, 8),
          child: Column(
            children: [
              Row(
                children: [
                  const BackButton(),
                  Expanded(
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (var i = 0; i < chart.lines.length; i++)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 12,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: chart.lines[i].color,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                historyMetricLabel(l10n, chart.metrics[i]),
                                style: legendStyle,
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Text(period,
                      style: legendStyle?.copyWith(
                          color: AppColors.textSecondary)),
                ],
              ),
              SizedBox(
                height: 2,
                child: _seriesLoading.isNotEmpty
                    ? const LinearProgressIndicator(minHeight: 2)
                    : null,
              ),
              const SizedBox(height: 4),
              Expanded(
                child: MetricHistoryChart(
                  lines: chart.lines,
                  height: null,
                  window: _zoom,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    AppLocalizations l10n,
    MetricHistoryInfo info,
    ({
      Map<String, MetricHistorySeries> display,
      List<HistoryChartLine> lines,
      List<String> metrics,
    }) curves,
  ) {
    final theme = Theme.of(context);
    final settings = context.watch<AppSettingsProvider>();
    final single = _choices.length == 1;
    final display = curves.display;
    final lines = curves.lines;
    final loading = _seriesLoading.isNotEmpty;
    final allFailed =
        _choices.every((c) => _seriesErrors.containsKey(c.metric));

    String figure(String metric, double? v) {
      final s = display[metric];
      return v == null || s == null
          ? '–'
          : formatHistoryValue(settings, v, s.unit, historyPrecision(metric));
    }

    final Widget chart;
    if (allFailed) {
      chart = ApiErrorView(
          error: _seriesErrors[_choices.first.metric],
          onRetry: () => unawaited(_loadAll()));
    } else if (lines.isEmpty && (loading || display.isEmpty)) {
      chart = const Center(child: CircularProgressIndicator());
    } else if (lines.isEmpty) {
      chart = Center(
        child: Text(
          l10n.history_noValues,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: AppColors.textSecondary),
        ),
      );
    } else {
      chart =
          MetricHistoryChart(lines: lines, height: _chartHeight, window: _zoom);
    }

    final singleSummary = single && display[_choices.first.metric] != null
        ? summarizeHistory(display[_choices.first.metric]!)
        : null;
    final units = {for (final l in lines) l.series.unit};
    final anyDaily =
        lines.any((l) => l.series.resolution == HistoryResolution.daily);
    final anyRaw =
        lines.any((l) => l.series.resolution == HistoryResolution.raw);
    final canAdd = _choices.length < kHistoryMaxSeries &&
        info.recordedMetrics
            .any((m) => !_choices.any((c) => c.metric == m.key));

    final noteStyle =
        theme.textTheme.bodySmall?.copyWith(color: AppColors.textTertiary);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: withBottomSystemInset(
          context, const EdgeInsets.fromLTRB(12, 8, 12, 16)),
      children: [
        if (!info.recording)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: AppColors.info),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      info.enabled
                          ? l10n.history_recordingOff
                          : l10n.history_disabled,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.textSecondary)),
                ),
              ],
            ),
          ),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < _choices.length; i++)
                _seriesRow(context, l10n, info, i, single, display, figure),
              if (canAdd)
                ListTile(
                  leading: Icon(Icons.add, color: AppColors.accentPrimary),
                  title: Text(l10n.history_addSeries,
                      style: TextStyle(color: AppColors.accentPrimary)),
                  onTap: () => _pickAddedMetric(l10n),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _rangeChips(l10n, settings.localeCode),
        if (single) ...[
          const SizedBox(height: 8),
          MetricTileGroup(
            style: settings.metricLayoutStyle,
            aspectRatio: 1.35,
            padding: const EdgeInsets.symmetric(vertical: 4),
            items: [
              MetricTileData(
                icon: Icons.schedule,
                label: l10n.history_latest,
                value: figure(_choices.first.metric, singleSummary?.latest),
              ),
              MetricTileData(
                icon: Icons.arrow_downward,
                label: l10n.history_min,
                value: figure(_choices.first.metric, singleSummary?.min),
              ),
              MetricTileData(
                icon: Icons.arrow_upward,
                label: l10n.history_max,
                value: figure(_choices.first.metric, singleSummary?.max),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.fromLTRB(4, 16, units.length > 1 ? 4 : 16, 8),
            child: SizedBox(
              height: _chartHeight,
              child: Stack(
                children: [
                  Positioned.fill(child: chart),
                  // Loading a new range keeps the old chart under a thin bar.
                  if (loading && lines.isNotEmpty)
                    const Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (lines.isNotEmpty) ...[
          if (anyRaw) ...[
            const SizedBox(height: 8),
            Text(l10n.history_gapNote, style: noteStyle),
          ],
          if (anyDaily) ...[
            const SizedBox(height: 8),
            Text(l10n.history_dailyNote, style: noteStyle),
          ],
          if (units.length > 1) ...[
            const SizedBox(height: 8),
            Text(l10n.history_scaleNote, style: noteStyle),
          ],
          const SizedBox(height: 8),
          Text(
              widget.isTabletView
                  ? l10n.history_zoomHint
                  : '${l10n.history_zoomHint} ${l10n.history_landscapeHint}',
              style: noteStyle),
        ],
      ],
    );
  }

  /// One curve: colour and metric (tap to change), and with several curves its
  /// figures and a remove button.
  Widget _seriesRow(
    BuildContext context,
    AppLocalizations l10n,
    MetricHistoryInfo info,
    int index,
    bool single,
    Map<String, MetricHistorySeries> display,
    String Function(String metric, double? v) figure,
  ) {
    final choice = _choices[index];
    final metric = choice.metric;
    final color = historySeriesColor(choice.color);
    final known = info.metrics.where((m) => m.key == metric);
    final group = known.isEmpty ? '' : known.first.group;
    final failed = _seriesErrors.containsKey(metric);

    final String subtitle;
    if (single) {
      subtitle = '${l10n.history_metric} · ${historyGroupLabel(l10n, group)}';
    } else if (failed) {
      subtitle = l10n.history_seriesFailed;
    } else if (display[metric] case final s?) {
      if (s.isEmpty) {
        subtitle = l10n.history_noValues;
      } else {
        final sum = summarizeHistory(s);
        subtitle = '${l10n.history_latest} ${figure(metric, sum.latest)} · '
            '${figure(metric, sum.min)} – ${figure(metric, sum.max)}';
      }
    } else {
      subtitle = '…';
    }

    return ListTile(
      contentPadding: const EdgeInsets.only(left: 4, right: 12),
      leading: IconButton(
        tooltip: l10n.history_seriesColor,
        onPressed: () => _pickColor(l10n, index),
        icon: CircleAvatar(
          radius: 18,
          backgroundColor: color.withValues(alpha: 0.18),
          child: Icon(historyGroupIcon(group), color: color, size: 20),
        ),
      ),
      title: Text(historyMetricLabel(l10n, metric)),
      subtitle: Text(subtitle,
          style: failed ? TextStyle(color: AppColors.danger) : null),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (failed && !single)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () => unawaited(_loadSeries(metric)),
            ),
          if (!single)
            IconButton(
              tooltip: l10n.history_removeSeries,
              icon: const Icon(Icons.close),
              onPressed: () => _removeMetric(index),
            ),
          const Icon(Icons.expand_more),
        ],
      ),
      onTap: () => _changeMetric(l10n, index),
    );
  }

  Widget _rangeChips(AppLocalizations l10n, String locale) {
    final custom = _customRange;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final range in HistoryRange.values)
          if (range != HistoryRange.custom)
            ChoiceChip(
              showCheckmark: false,
              label: Text(historyRangeLabel(l10n, range)),
              selected: _range == range,
              onSelected: (_) => _selectRange(range),
            ),
        ChoiceChip(
          showCheckmark: false,
          avatar: const Icon(Icons.date_range, size: 18),
          label: Text(_range == HistoryRange.custom && custom != null
              ? formatHistoryPeriod(locale, custom.start, custom.end)
              : l10n.history_rangeCustom),
          selected: _range == HistoryRange.custom,
          // Tapping it again reopens the period.
          onSelected: (_) => _pickCustomRange(),
        ),
      ],
    );
  }

  static const double _chartHeight = 260;
}

/// The custom period: start and end, each a date and a time. The end is no
/// later than now and at least [kHistoryMinCustomSpan] after the start.
class _CustomRangeDialog extends StatefulWidget {
  const _CustomRangeDialog(
      {required this.from, required this.to, required this.now});

  final DateTime from;
  final DateTime to;
  final DateTime now;

  @override
  State<_CustomRangeDialog> createState() => _CustomRangeDialogState();
}

class _CustomRangeDialogState extends State<_CustomRangeDialog> {
  late DateTime _from = _clamp(widget.from.toLocal());
  late DateTime _to = _clamp(widget.to.toLocal());

  DateTime get _nowLocal => widget.now.toLocal();

  DateTime _clamp(DateTime t) => t.isAfter(_nowLocal) ? _nowLocal : t;

  bool get _valid =>
      !_to.difference(_from).isNegative &&
      _to.difference(_from) >= kHistoryMinCustomSpan;

  Future<DateTime?> _pick(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: _nowLocal,
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return null;
    return _clamp(
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final format = DateFormat.yMMMd(locale).add_Hm();
    return AlertDialog(
      title: Text(l10n.history_customTitle),
      contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.first_page),
            title: Text(l10n.history_customFrom),
            subtitle: Text(format.format(_from)),
            trailing: const Icon(Icons.edit_calendar),
            onTap: () async {
              final t = await _pick(_from);
              if (t != null) setState(() => _from = t);
            },
          ),
          ListTile(
            leading: const Icon(Icons.last_page),
            title: Text(l10n.history_customTo),
            subtitle: Text(format.format(_to)),
            trailing: const Icon(Icons.edit_calendar),
            onTap: () async {
              final t = await _pick(_to);
              if (t != null) setState(() => _to = t);
            },
          ),
          if (!_valid)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                l10n.history_customInvalid,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.danger),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.common_cancel),
        ),
        FilledButton(
          onPressed: _valid
              ? () => Navigator.of(context)
                  .pop(DateTimeRange(start: _from, end: _to))
              : null,
          child: Text(l10n.common_ok),
        ),
      ],
    );
  }
}
