import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:ovms_connect/core/api/karto_api_service.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/trip_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/display_units.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';
import 'package:ovms_connect/presentation/widgets/map/trip_route_map.dart';
import 'package:ovms_connect/presentation/widgets/metric_tile.dart';
import 'package:share_plus/share_plus.dart';
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

class TripDetailScreen extends StatefulWidget {
  final String tripId;
  final bool showAppBar;
  final VoidCallback? onBackPressed;

  /// Replaces the Karto client in tests.
  @visibleForTesting
  final KartoApiService? apiService;

  /// Replaces the native map in tests, where MapLibre does not exist.
  @visibleForTesting
  final Widget Function(List<LatLng> points)? mapBuilder;

  /// How often a running trip is re-read while it is on screen.
  @visibleForTesting
  static Duration refreshInterval = const Duration(seconds: 30);

  /// How long the "this trip is still running" note stays over the map.
  @visibleForTesting
  static Duration runningBannerDuration = const Duration(seconds: 30);

  const TripDetailScreen({
    super.key,
    required this.tripId,
    this.showAppBar = true,
    this.onBackPressed,
    this.apiService,
    this.mapBuilder,
  });

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen>
    with WidgetsBindingObserver {
  late final KartoApiService _apiService =
      widget.apiService ?? KartoApiService();
  TripDetail? _tripDetail;
  bool _isLoading = true;

  /// Set for a running trip. Its figures come from the vehicle's current trip,
  /// and both are re-read every [TripDetailScreen.refreshInterval] until it
  /// ends.
  CurrentTripPhase? _phase;
  Timer? _refreshTimer;

  /// The last figures read successfully, shown when a refresh fails to get them
  /// or gets none while the row still runs.
  CurrentTrip? _progress;

  /// A read is under way; another (retry button, timer) is skipped, so there is
  /// never a second timer.
  bool _fetching = false;

  /// The app is in the background, where a running trip is not re-read; on
  /// return it is read at once.
  bool _backgrounded = false;

  /// The trip was running and is gone: one too short to keep is discarded when
  /// it ends.
  bool _discarded = false;

  /// The "still running" note over the map. Held here because a rotation
  /// rebuilds the layout and would show it again. [_bannerPhase] is the last
  /// known phase, so a phase turning unknown (a restarted server) and known
  /// again does not bring it back.
  bool _bannerVisible = false;
  CurrentTripPhase? _bannerPhase;
  Timer? _bannerTimer;

  /// Failure of the last load, null on success. Kept as the thrown object so
  /// the view can localize by cause.
  Object? _loadError;
  bool _isExporting = false;
  final GlobalKey _exportButtonKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fetchTripDetails();
  }

  /// `inactive` is ignored: iOS reports it for Face ID and the app switcher.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        if (!_backgrounded) {
          _backgrounded = true;
          _refreshTimer?.cancel();
          _refreshTimer = null;
        }
      case AppLifecycleState.resumed:
        if (_backgrounded) {
          _backgrounded = false;
          if (_isRunning && !_discarded) _fetchTripDetails(refresh: true);
        }
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _bannerTimer?.cancel();
    if (widget.apiService == null) _apiService.dispose();
    super.dispose();
  }

  bool get _isRunning => _tripDetail?.isInProgress ?? false;

  /// Shows the note when the running trip is first seen and when its known phase
  /// changes. Call inside `setState`.
  void _updateBanner({required bool running, CurrentTripPhase? phase}) {
    if (!running) {
      _bannerTimer?.cancel();
      _bannerTimer = null;
      _bannerVisible = false;
      _bannerPhase = null;
      return;
    }
    final known = phase == CurrentTripPhase.unknown ? null : phase;
    final previous = _bannerPhase;
    if (previous != null && (known == null || known == previous)) return;
    // Unknown at first sight counts as driving: the note says "running".
    _bannerPhase = known ?? CurrentTripPhase.driving;
    _bannerVisible = true;
    _bannerTimer?.cancel();
    _bannerTimer = Timer(TripDetailScreen.runningBannerDuration, () {
      if (mounted) setState(() => _bannerVisible = false);
    });
  }

  Future<void> _fetchTripDetails({bool refresh = false}) async {
    if (_fetching || !mounted) return;
    _fetching = true;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    if (!refresh) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final shown = _tripDetail;
      TripDetail detail;
      CurrentTrip? current;
      if (refresh && shown != null && shown.isInProgress) {
        // Current figures first: their newest point tells whether the track has
        // grown. If not (parked, waiting at a light), keep the track instead of
        // fetching and parsing it all every 30 s.
        current = await _readCurrentTrip(shown.vehicleId);
        final last = _progress;
        final unchanged = current != null &&
            current.id == shown.id &&
            last != null &&
            last.id == shown.id &&
            current.lastPointTime != null &&
            current.lastPointTime == last.lastPointTime;
        detail = unchanged
            ? shown
            : await _apiService.getTripDetails(tripId: widget.tripId);
      } else {
        detail = await _apiService.getTripDetails(tripId: widget.tripId);
        if (detail.isInProgress) {
          current = await _readCurrentTrip(detail.vehicleId);
        }
      }
      CurrentTripPhase? phase;
      CurrentTrip? progress;
      if (detail.isInProgress) {
        // Without these figures the trip is still shown, with the last ones
        // read or none, not as an error.
        if (current != null && current.id == detail.id) {
          progress = current;
          phase = current.phase;
        } else if (_progress?.id == detail.id) {
          // Failed, none, or already the vehicle's next trip while this row
          // still runs: the trip is ending or waits for the server's reaper.
          // Keep the last figures until the row says otherwise.
          progress = _progress;
          phase = _phase;
        } else {
          phase = CurrentTripPhase.unknown;
        }
        if (progress != null) detail = detail.withProgress(progress);
      }
      if (mounted) {
        appLog(
            "[TripDetailScreen._fetchTripDetails] Fetched details successfully. Found ${detail.geojson.length} points.");
        setState(() {
          _tripDetail = detail;
          _progress = progress;
          _phase = phase;
          _isLoading = false;
          _loadError = null;
          _updateBanner(running: detail.isInProgress, phase: phase);
        });
      }
    } on OvmsApiException catch (e) {
      if (mounted) {
        if (refresh && e.kind == OvmsApiErrorKind.notFound) {
          setState(() => _discarded = true);
        } else if (refresh) {
          // A failed refresh leaves the screen as is; the next one retries.
          appLog("[TripDetailScreen._fetchTripDetails] refresh failed: $e");
        } else {
          appLog("[TripDetailScreen._fetchTripDetails] ERROR: $e");
          setState(() {
            _loadError = e;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted && !refresh) {
        appLog("[TripDetailScreen._fetchTripDetails] ERROR: $e");
        setState(() {
          _loadError = e;
          _isLoading = false;
        });
      }
    } finally {
      _fetching = false;
    }
    if (mounted && _isRunning && !_discarded && !_backgrounded) {
      _refreshTimer?.cancel();
      _refreshTimer = Timer(TripDetailScreen.refreshInterval,
          () => _fetchTripDetails(refresh: true));
    }
  }

  /// The vehicle's trip in progress; null when there is none or the read failed,
  /// which must not fail the trip.
  Future<CurrentTrip?> _readCurrentTrip(String vehicleId) async {
    try {
      return await _apiService.getCurrentTrip(vehicleId: vehicleId);
    } catch (e) {
      appLog('[TripDetailScreen._fetchTripDetails] no progress: $e');
      return null;
    }
  }

  Future<void> _exportTrip(bool asGpx) async {
    final l10n = AppLocalizations.of(context)!;
    // Anchor for the tablet's share popover, taken before the spinner replaces
    // the export button.
    final box = _exportButtonKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 0, 0);
    setState(() => _isExporting = true);
    try {
      final bytes = asGpx
          ? await _apiService.getTripGpx(tripId: widget.tripId)
          : await _apiService.getTripKml(tripId: widget.tripId);
      final ext = asGpx ? 'gpx' : 'kml';
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/karto_trip_${_exportFileStem(widget.tripId)}.$ext');
      await file.writeAsBytes(bytes);
      if (mounted) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path)], sharePositionOrigin: origin),
        );
      }
    } catch (e) {
      appLog("[TripDetailScreen._exportTrip] ERROR: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.trip_exportError),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showExportMenu() {
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.map_outlined),
              title: Text(l10n.trip_exportGpx),
              onTap: () {
                Navigator.of(ctx).pop();
                _exportTrip(true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(l10n.trip_exportKml),
              onTap: () {
                Navigator.of(ctx).pop();
                _exportTrip(false);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// The key figures of a trip, in reading order. Start and end share a tile,
  /// as do energy and consumption, which gives a full grid of six.
  List<MetricTileData> _buildMetricItems(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settingsProvider = context.watch<AppSettingsProvider>();
    final DateFormat dateFormat = DateFormat.yMd(settingsProvider.localeCode);
    final DateFormat timeFormat = DateFormat.Hm(settingsProvider.localeCode);
    final trip = _tripDetail!;

    final isImperial = showsImperial(settingsProvider.unitSystem);
    final running = trip.isInProgress;

    final distanceValue = settingsProvider.formatTripDistance(l10n,
        km: trip.distanceKm, miles: trip.distanceMiles);

    // Prefer the server's mph in imperial mode.
    String? speedValue;
    if (isImperial && trip.averageSpeedMph != null) {
      speedValue = l10n.trip_mph(trip.averageSpeedMph!.toStringAsFixed(1));
    } else if (trip.averageSpeedKph != null) {
      speedValue = settingsProvider.formatSpeed(l10n, trip.averageSpeedKph);
    }

    // Prefer the server's per-mile figure in imperial mode.
    String? consumptionValue;
    if (isImperial && trip.consumptionKwhPer100mi != null) {
      consumptionValue =
          '${trip.consumptionKwhPer100mi!.toStringAsFixed(1)} kWh/100mi';
    } else if (trip.consumptionKwhPer100km != null) {
      consumptionValue =
          '${trip.consumptionKwhPer100km!.toStringAsFixed(1)} kWh/100km';
    }

    final startLocal = trip.startTime.toLocal();
    // A running trip has no end; its newest point has its own tile.
    final endLocal = running ? null : trip.endTime?.toLocal();
    // Both dates only when the trip spans midnight.
    final String dateSubtitle = endLocal != null &&
            DateUtils.dateOnly(endLocal) != DateUtils.dateOnly(startLocal)
        ? l10n.metric_valueRange(
            dateFormat.format(startLocal), dateFormat.format(endLocal))
        : dateFormat.format(startLocal);

    return <MetricTileData>[
      MetricTileData(
        icon: Icons.schedule_outlined,
        label: endLocal != null
            ? l10n.metric_timeRange
            : l10n.tripDetail_startTime,
        value: endLocal != null
            ? l10n.metric_valueRange(
                timeFormat.format(startLocal), timeFormat.format(endLocal))
            : timeFormat.format(startLocal),
        subtitle: running && trip.endTime != null
            ? l10n.trip_lastPosition(timeFormat.format(trip.endTime!.toLocal()))
            : dateSubtitle,
      ),
      if (trip.durationSeconds != null)
        MetricTileData(
          icon: Icons.timer_outlined,
          label: l10n.tripDetail_duration,
          value: formatters.formatDurationHHMMSS(trip.durationSeconds!),
        ),
      if (distanceValue != null)
        MetricTileData(
          icon: Icons.social_distance_outlined,
          label: l10n.tripDetail_distance,
          value: distanceValue,
        ),
      if (speedValue != null)
        MetricTileData(
          icon: Icons.speed_outlined,
          label: l10n.tripDetail_avgSpeed,
          value: speedValue,
        ),
      if (trip.socUsed != null)
        MetricTileData(
          icon: Icons.battery_charging_full_outlined,
          label: l10n.tripDetail_socUsed,
          value: '${trip.socUsed!.toStringAsFixed(1)}%',
          // For a running trip the "end" is the current SoC.
          subtitle: (trip.startSoc != null && trip.endSoc != null)
              ? l10n.trip_socStartEndRange(trip.startSoc!.toStringAsFixed(1),
                  trip.endSoc!.toStringAsFixed(1))
              : null,
          valueColor: AppColors.dischargingIndicator,
        ),
      if (trip.energyUsedKwh != null)
        MetricTileData(
          icon: Icons.bolt_outlined,
          label: l10n.tripDetail_energyUsed,
          value: '${trip.energyUsedKwh!.toStringAsFixed(2)} kWh',
          subtitle: consumptionValue,
        ),
      // Without an energy reading, consumption gets its own tile.
      if (trip.energyUsedKwh == null && consumptionValue != null)
        MetricTileData(
          icon: Icons.electrical_services_outlined,
          label: l10n.tripDetail_consumption,
          value: consumptionValue,
        ),
    ];
  }

  Widget _buildDetailsGrid(BuildContext context,
      {required int crossAxisCount, required double childAspectRatio}) {
    return MetricTileGroup(
      items: _buildMetricItems(context),
      style: context.watch<AppSettingsProvider>().metricLayoutStyle,
      columns: crossAxisCount,
      aspectRatio: childAspectRatio,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // List rows hold label and value on one line, so they need more width than
    // the tile grid.
    final isList = context.select<AppSettingsProvider, bool>(
        (p) => p.metricLayoutStyle == MetricLayoutStyle.list);

    final Widget bodyContent = _discarded
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(l10n.trip_discarded, textAlign: TextAlign.center),
            ),
          )
        : _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _loadError != null
            ? ApiErrorView(error: _loadError, onRetry: _fetchTripDetails)
            : _tripDetail == null
                ? Center(child: Text(l10n.tripDetail_noData))
                : OrientationBuilder(
                    builder: (context, orientation) {
                      final route = widget.mapBuilder?.call(_tripDetail!.geojson) ??
                          TripRouteMap(
                              points: _tripDetail!.geojson,
                              inProgress: _isRunning);
                      // Same shape whether running or not: the map stays the
                      // first child, so a trip that ends on screen keeps its
                      // native view and the user's camera.
                      final mapWidget = Stack(children: [
                        Positioned.fill(child: route),
                        if (_isRunning)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 12,
                            child: _RunningBanner(
                                phase: _bannerPhase, visible: _bannerVisible),
                          ),
                      ]);

                      if (orientation == Orientation.portrait) {
                        return Column(
                          children: [
                            Expanded(flex: 3, child: mapWidget),
                            Expanded(
                              flex: 2,
                              child: SingleChildScrollView(
                                // Keeps the last row clear of the navigation
                                // bar in the edge-to-edge window.
                                padding: withBottomSystemInset(
                                    context, EdgeInsets.zero),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 500),
                                    child: _buildDetailsGrid(context,
                                        crossAxisCount: 3,
                                        childAspectRatio: 1.04),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      } else {
                        return Row(
                          children: [
                            Expanded(flex: 3, child: mapWidget),
                            Expanded(
                              flex: 2,
                              child: SingleChildScrollView(
                                padding: withBottomSystemInset(
                                    context, EdgeInsets.zero),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                        maxWidth: isList ? 500 : 350),
                                    child: _buildDetailsGrid(context,
                                        crossAxisCount: 2,
                                        childAspectRatio: 1.3),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }
                    },
                  );

    // Not for a running trip: the server would export only what exists so far.
    final exportAction = _tripDetail != null && !_isLoading && !_isRunning && !_discarded
        ? _isExporting
            ? const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : IconButton(
                key: _exportButtonKey,
                icon: const Icon(Icons.download_outlined),
                tooltip: l10n.trip_export,
                onPressed: _showExportMenu,
              )
        : null;

    if (!widget.showAppBar) {
      return Stack(
        children: [
          bodyContent,
          Positioned(
            top: 10,
            left: 10,
            child: Material(
              color: AppColors.surfaceElevated.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(20),
              child: BackButton(
                onPressed: widget.onBackPressed,
              ),
            ),
          ),
          if (exportAction != null)
            Positioned(
              top: 10,
              right: 10,
              child: Material(
                color: AppColors.surfaceElevated.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(20),
                child: exportAction,
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tripDetail_title,
            style: Theme.of(context).appBarTheme.titleTextStyle),
        actions: [
          if (exportAction != null) exportAction,
        ],
      ),
      body: bodyContent,
    );
  }
}

/// The trip id as a file name. The id comes from the server; characters other
/// than letters, digits, `_` and `-` could leave the temporary directory.
String _exportFileStem(String tripId) =>
    tripId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

/// Says the trip on screen is still running: being driven, or in the server's
/// end grace period. Fades after [TripDetailScreen.runningBannerDuration], as it
/// covers the map; `_updateBanner` decides when it is shown.
class _RunningBanner extends StatelessWidget {
  final CurrentTripPhase? phase;
  final bool visible;

  const _RunningBanner({required this.phase, required this.visible});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ending = phase == CurrentTripPhase.ending;
    final color = ending ? AppColors.warning : AppColors.success;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: !visible
          ? const SizedBox.shrink()
          : Material(
              key: ValueKey(ending),
              color: AppColors.surfaceElevated.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.directions_car_outlined, color: color, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ending ? l10n.trip_runningEndingNote : l10n.trip_runningNote,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
