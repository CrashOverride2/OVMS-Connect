import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/charge_log_api_service.dart';
import 'package:ovms_connect/core/api/karto_api_service.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/controllers/timeline_feed.dart';
import 'package:ovms_connect/core/models/charge_log_models.dart';
import 'package:ovms_connect/core/models/pagination.dart';
import 'package:ovms_connect/core/models/trip_models.dart';
import 'package:ovms_connect/core/models/vehicle_event_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/theme/app_palette.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/charge_logs/charge_log_detail_screen.dart';
import 'package:ovms_connect/presentation/screens/trips/trip_detail_screen.dart';
import 'package:ovms_connect/presentation/screens/trips/trip_list_screen.dart'
    show CurrentTripCard;
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';
import 'package:ovms_connect/presentation/widgets/paged_list.dart';
import 'package:ovms_connect/presentation/widgets/delete_swipe.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:ovms_connect/presentation/widgets/trip_map_preview.dart';

/// Trips, charge sessions and the parked vehicle's climate and 12 V events in
/// one list, newest first, with the running trip on top and parking gaps in
/// between.
///
/// [TimelineFeed] merges the lists. The running trip is read on open, on
/// pull-to-refresh and on return to the app, never polled.
class TimelineScreen extends StatefulWidget {
  const TimelineScreen({
    super.key,
    this.isTabletView = false,
    this.onFeatureSelected,
    @visibleForTesting this.tripApi,
    @visibleForTesting this.chargeApi,
    @visibleForTesting this.clock,
  });

  final bool isTabletView;
  final Function(Widget screen, String title)? onFeatureSelected;

  /// Injected by tests, built here otherwise. An injected one is not disposed
  /// with the screen.
  final KartoApiService? tripApi;
  final ChargeLogApiService? chargeApi;

  /// The clock the day headers count "today" from; overridden in tests.
  final DateTime Function()? clock;

  /// Pixels from the end of the list at which the next page is asked for.
  static const double loadMoreThreshold = 400;

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen>
    with WidgetsBindingObserver {
  late final KartoApiService _tripApi = widget.tripApi ?? KartoApiService();
  late final ChargeLogApiService _chargeApi =
      widget.chargeApi ?? ChargeLogApiService();

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _firstEntryKey = GlobalKey();
  final GlobalKey _firstEventKey = GlobalKey();
  final GlobalKey _filterKey = GlobalKey();

  String? _vehicleId;
  TimelineFeed? _feed;

  /// Advanced by a vehicle switch, so a trip read for the previous car is
  /// dropped.
  int _serial = 0;
  CurrentTrip? _currentTrip;

  /// The server has no `trips/current` (404); it is not asked again.
  bool _currentTripUnsupported = false;

  /// The server has no event log (404 on its list); it is not asked again, and
  /// the timeline shows trips and charges only.
  bool _eventsUnsupported = false;

  /// Advanced by every read of the running trip; only the newest answer is
  /// applied, or an overlapping older one could bring back an ended trip.
  int _tripRead = 0;

  KartoImageAuth? _imageAuth;
  SharedPreferences? _hintPrefs;
  /// The hints now up: none, the swipe, the filter and events, or both.
  List<FeatureHint> _activeHints = const [];

  /// Whether the last build offered the source filter, the events hint's first
  /// target.
  bool _offersFilter = false;
  bool _backgrounded = false;
  bool _fillScheduled = false;

  /// Whether the retry on a failed list's card is under way.
  bool _retrying = false;

  /// The day "today" and "yesterday" count from. Advanced at midnight and on
  /// return to the app.
  late DateTime _today;
  Timer? _midnight;

  DateTime Function() get _clock => widget.clock ?? DateTime.now;
  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Inputs of the cached rows, which are rebuilt only when either changes. The
  /// feed returns the same [TimelineFeed.visible] until its content changes.
  List<TimelineEntry>? _rowsFor;
  CurrentTrip? _rowsRunning;
  Set<String>? _rowsHidden;
  List<TimelineRow> _rows = const [];
  Map<String, int> _entryIndex = const {};
  int _firstDeletableRow = -1;
  int _firstEventRow = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vehicleId = context.read<OvmsDataProvider>().activeVehicle?.id;
    _feed = _buildFeed(_vehicleId);
    _scrollController.addListener(_onScroll);
    _today = _dayOf(_clock());
    _armMidnight();
    _initialize();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _disposeFeed();
    _scrollController.dispose();
    if (widget.tripApi == null) _tripApi.dispose();
    if (widget.chargeApi == null) _chargeApi.dispose();
    super.dispose();
  }

  /// Refreshes on return to the app. `inactive` is ignored: iOS reports it for
  /// Face ID and the app switcher.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _backgrounded = true;
      case AppLifecycleState.resumed:
        if (!_backgrounded) return;
        _backgrounded = false;
        // A timer does not run while the app is suspended.
        _checkDay();
        _feed?.refreshHead();
        _fetchCurrentTrip();
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// Fires a second past the next local midnight, since a timer may fire
  /// slightly early. Computed from the calendar because of daylight saving.
  void _armMidnight() {
    _midnight?.cancel();
    final now = _clock();
    var next = DateTime(now.year, now.month, now.day + 1);
    // Where daylight saving starts at midnight, that midnight may resolve to
    // 23:00 the day before, re-arming the timer every second. 01:00 exists.
    if (!next.isAfter(now)) next = DateTime(now.year, now.month, now.day + 1, 1);
    _midnight =
        Timer(next.difference(now) + const Duration(seconds: 1), _checkDay);
  }

  void _checkDay() {
    if (!mounted) return;
    final today = _dayOf(_clock());
    if (today != _today) setState(() => _today = today);
    _armMidnight();
  }

  /// See [_rowsFor].
  void _updateRows(TimelineFeed feed, Set<String> hidden) {
    final visible = feed.visible;
    if (identical(visible, _rowsFor) &&
        identical(_currentTrip, _rowsRunning) &&
        identical(hidden, _rowsHidden)) {
      return;
    }
    _rowsFor = visible;
    _rowsRunning = _currentTrip;
    if (!identical(hidden, _rowsHidden) && _rowsHidden != null) {
      // Hiding a list can leave the rest shorter than the screen, where no
      // scroll asks for more. The feed did not change, so fill from here.
      _scheduleFill();
    }
    _rowsHidden = hidden;
    // The filter only hides; the feed still reads every list, so one switched
    // back on is in place at once.
    final shown = hidden.isEmpty
        ? visible
        : [
            for (final e in visible)
              if (!hidden.contains(e.source.name)) e,
          ];
    final rows = buildTimelineRows(shown,
        running:
            hidden.contains(TimelineSource.trips.name) ? null : _currentTrip);
    _rows = rows;
    // The hint needs a row the swipe works on.
    _firstDeletableRow =
        rows.indexWhere((r) => r is TimelineEntryRow && r.entry.deletable);
    _firstEventRow = rows.indexWhere(
        (r) => r is TimelineEntryRow && r.entry is EventTimelineEntry);
    // Index by key, so a row that moves keeps its element, and with it a swipe
    // under way or a decoded preview.
    _entryIndex = <String, int>{
      for (var i = 0; i < rows.length; i++)
        if (rows[i] case TimelineEntryRow(:final entry)) entry.key: i,
    };
  }

  TimelineFeed? _buildFeed(String? vehicleId) {
    if (vehicleId == null) return null;
    return TimelineFeed(
      fetchTrips: (page) async {
        final result = await _tripApi.getTrips(
            vehicleId: vehicleId,
            page: page,
            limit: TimelineFeed.defaultPageSize);
        return TimelinePage(
            [for (final t in result.trips) TripTimelineEntry(t)],
            result.pagination);
      },
      fetchCharges: (page) async {
        final result = await _chargeApi.getCharges(
            vehicleId: vehicleId,
            page: page,
            limit: TimelineFeed.defaultPageSize);
        return TimelinePage(
            [for (final c in result.charges) ChargeTimelineEntry(c)],
            result.pagination);
      },
      fetchEvents: (page) async {
        TimelinePage none() => TimelinePage(
            const [],
            PaginationInfo(
                totalItems: 0,
                totalPages: 0,
                currentPage: page,
                limit: TimelineFeed.defaultPageSize));
        if (_eventsUnsupported) return none();
        try {
          final result = await _chargeApi.getVehicleEvents(
              vehicleId: vehicleId,
              page: page,
              limit: TimelineFeed.defaultPageSize);
          return TimelinePage(
              [for (final e in result.events) EventTimelineEntry(e)],
              result.pagination);
        } on OvmsApiException catch (e) {
          // The server predates the event log; not a failed list.
          if (e.statusCode != 404) rethrow;
          _eventsUnsupported = true;
          return none();
        }
      },
    )..addListener(_onFeedChanged);
  }

  void _disposeFeed() {
    _feed
      ?..removeListener(_onFeedChanged)
      ..dispose();
    _feed = null;
  }

  void _onFeedChanged() {
    if (!mounted) return;
    setState(() {});
    _scheduleFill();
  }

  /// Reads on while the end of the list is in view: a page that adds few rows
  /// or does not fill the screen triggers no scroll.
  void _scheduleFill() {
    if (_fillScheduled) return;
    _fillScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fillScheduled = false;
      if (!mounted) return;
      final feed = _feed;
      if (feed == null ||
          feed.isLoading ||
          feed.isLoadingMore ||
          feed.loadMoreFailed ||
          !feed.hasMore ||
          !_scrollController.hasClients) {
        return;
      }
      if (_scrollController.position.extentAfter <
          TimelineScreen.loadMoreThreshold) {
        feed.loadMore();
      }
    });
  }

  /// Asks for the next page near the end. A failed read is retried only by the
  /// button under the list, or every scroll event would ask again.
  void _onScroll() {
    final feed = _feed;
    if (feed == null || feed.loadMoreFailed) return;
    if (_scrollController.position.extentAfter <
        TimelineScreen.loadMoreThreshold) {
      feed.loadMore();
    }
  }

  /// Does not wait for the preview key: a Keychain read is slow. Asks for
  /// nothing once the screen is gone.
  Future<void> _initialize() async {
    unawaited(_loadImageAuth());
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _hintPrefs = prefs;
    await _refresh();
  }

  Future<void> _loadImageAuth() async {
    final imageAuth = await KartoImageAuth.tryLoad();
    if (mounted && imageAuth != null) setState(() => _imageAuth = imageAuth);
  }

  /// Reads the whole timeline and the running trip again.
  Future<void> _refresh() async {
    if (!mounted) return;
    await Future.wait([
      _feed?.load() ?? Future<void>.value(),
      _fetchCurrentTrip(),
    ]);
    _maybeShowHint();
  }

  /// Retries the failed list from its start and the head of the others. Not a
  /// full load, which would throw a scrolled reader back to the top.
  Future<void> _retryFailedSources() async {
    final feed = _feed;
    if (feed == null || _retrying) return;
    setState(() => _retrying = true);
    try {
      await Future.wait([feed.refreshHead(), _fetchCurrentTrip()]);
    } finally {
      // After a vehicle switch the flag belongs to the new car's feed.
      if (mounted && identical(_feed, feed)) {
        setState(() => _retrying = false);
      }
    }
    if (identical(_feed, feed)) _maybeShowHint();
  }

  /// Decided after a load, against the filtered rows of the next frame: the
  /// swipe hint needs a deletable entry, the filter hint an event. A hint
  /// without a target is not spent. Recorded as seen when shown, not when
  /// dismissed, so killing the app under it does not bring it back.
  void _maybeShowHint() {
    final prefs = _hintPrefs;
    if (!mounted || prefs == null || _activeHints.isNotEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _decideHints(prefs));
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _decideHints(SharedPreferences prefs) {
    final feed = _feed;
    if (!mounted ||
        feed == null ||
        feed.isLoading ||
        feed.error != null ||
        _activeHints.isNotEmpty) {
      return;
    }
    final hints = [
      if (_firstDeletableRow >= 0 &&
          !FeatureHintStore.wasSeen(prefs, FeatureHint.timelineSwipe))
        FeatureHint.timelineSwipe,
      // The event's tile must be built: the list is lazy, and the overlay can
      // only scroll to a target that exists.
      if (_offersFilter &&
          _firstEventRow >= 0 &&
          _eventHintTarget.currentContext != null &&
          !FeatureHintStore.wasSeen(prefs, FeatureHint.timelineEvents))
        FeatureHint.timelineEvents,
    ];
    if (hints.isEmpty) return;
    setState(() => _activeHints = hints);
    for (final hint in hints) {
      FeatureHintStore.markSeen(prefs, hint);
    }
  }

  /// A tile carries only one key, and the first event may also be the first
  /// deletable row.
  GlobalKey get _eventHintTarget =>
      _firstEventRow == _firstDeletableRow ? _firstEntryKey : _firstEventKey;

  List<FeatureHintStep> _hintSteps(FeatureHint hint, AppLocalizations l10n) =>
      switch (hint) {
        FeatureHint.timelineSwipe => [
            FeatureHintStep(
              target: _firstEntryKey,
              title: l10n.timeline_title,
              text: l10n.timelineHint_swipe,
            ),
          ],
        FeatureHint.timelineEvents => [
            FeatureHintStep(
              target: _filterKey,
              title: l10n.timelineHint_filterTitle,
              text: l10n.timelineHint_filter,
            ),
            FeatureHintStep(
              target: _eventHintTarget,
              title: l10n.timeline_filterEvents,
              text: l10n.timelineHint_event,
            ),
          ],
        _ => const [],
      };

  Future<void> _fetchCurrentTrip() async {
    final vehicleId = _vehicleId;
    final serial = _serial;
    if (!mounted || vehicleId == null || _currentTripUnsupported) return;
    final read = ++_tripRead;
    bool latest() => mounted && serial == _serial && read == _tripRead;
    try {
      final trip = await _tripApi.getCurrentTrip(vehicleId: vehicleId);
      if (!latest()) return;
      if (trip != _currentTrip) setState(() => _currentTrip = trip);
    } on OvmsApiException catch (e) {
      appLog('Timeline: the trip in progress could not be read: $e');
      if (e.statusCode != 404) return;
      // The server predates the route.
      _currentTripUnsupported = true;
      if (latest() && _currentTrip != null) {
        setState(() => _currentTrip = null);
      }
    } catch (e) {
      // The card stays as it was.
      appLog('Timeline: the trip in progress could not be read: $e');
    }
  }

  /// The active vehicle changed (possible on a tablet). Drops everything shown
  /// in the build that noticed, and reads again after it.
  void _onActiveVehicleChanged(String? vehicleId) {
    _vehicleId = vehicleId;
    _serial++;
    _disposeFeed();
    _feed = _buildFeed(vehicleId);
    _currentTrip = null;
    _activeHints = const [];
    // The previous car's retry must not leave its spinner on the new card.
    _retrying = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _vehicleId == vehicleId) _refresh();
    });
  }

  Future<bool> _confirmDelete(TimelineEntry entry) {
    final l10n = AppLocalizations.of(context)!;
    return switch (entry) {
      TripTimelineEntry() => confirmDelete(context,
          title: l10n.trip_deleteConfirmTitle,
          message: l10n.trip_deleteConfirmMessage),
      ChargeTimelineEntry() => confirmDelete(context,
          title: l10n.chargeLog_deleteConfirmTitle,
          message: l10n.chargeLog_deleteConfirmMessage),
      EventTimelineEntry() => confirmDelete(context,
          title: l10n.timeline_eventDeleteTitle,
          message: l10n.timeline_eventDeleteMessage),
    };
  }

  /// Deletes [entry], already swiped off the screen. Holds on to its feed: after
  /// a vehicle switch that one is disposed and the new car's timeline is left
  /// alone. The request outlives the screen (the API services close only after
  /// it), and its outcome is still reported.
  Future<void> _delete(TimelineEntry entry) async {
    final feed = _feed;
    if (feed == null) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final danger = AppColors.of(context).danger;
    feed.markDeleting(entry);
    final isTrip = entry is TripTimelineEntry;
    final outcome = await deleteSwipedRow(
        'Timeline: ${entry.key}',
        () => switch (entry) {
              TripTimelineEntry(:final trip) =>
                _tripApi.deleteTrip(tripId: trip.id),
              ChargeTimelineEntry(:final charge) =>
                _chargeApi.deleteCharge(chargeId: charge.id),
              EventTimelineEntry(:final event) =>
                _chargeApi.deleteVehicleEvent(eventId: event.id),
            },
        goneDetails: switch (entry) {
          TripTimelineEntry() => KartoApiService.tripGoneDetails,
          ChargeTimelineEntry() => ChargeLogApiService.chargeGoneDetails,
          EventTimelineEntry() => ChargeLogApiService.eventGoneDetails,
        });
    final deleted = outcome == SwipeDeleteOutcome.deleted;
    final recording = !isTrip && outcome == SwipeDeleteOutcome.recording;
    if (deleted) {
      feed.deleteSucceeded(entry);
    } else {
      feed.deleteFailed(entry);
    }
    if (!messenger.mounted) return;
    messenger.showSnackBar(deleted
        ? SnackBar(
            content: Text(switch (entry) {
            TripTimelineEntry() => l10n.trip_deleteSuccess,
            ChargeTimelineEntry() => l10n.chargeLog_deleteSuccess,
            EventTimelineEntry() => l10n.timeline_eventDeleteSuccess,
          }))
        : SnackBar(
            content: Text(switch (entry) {
              TripTimelineEntry() => l10n.trip_deleteError,
              ChargeTimelineEntry() => recording
                  ? l10n.chargeLog_deleteRecording
                  : l10n.chargeLog_deleteError,
              EventTimelineEntry() => recording
                  ? l10n.timeline_eventDeleteRecording
                  : l10n.timeline_eventDeleteError,
            }),
            backgroundColor: danger,
          ));
  }

  void _backToTimeline(AppLocalizations l10n) {
    widget.onFeatureSelected?.call(
      TimelineScreen(
        isTabletView: true,
        onFeatureSelected: widget.onFeatureSelected,
        tripApi: widget.tripApi,
        chargeApi: widget.chargeApi,
      ),
      l10n.timeline_title,
    );
  }

  Future<void> _openTrip(String tripId, {bool running = false}) async {
    final l10n = AppLocalizations.of(context)!;
    await _open(
      TripDetailScreen(
        tripId: tripId,
        showAppBar: !widget.isTabletView,
        apiService: widget.tripApi,
        onBackPressed: () => _backToTimeline(l10n),
      ),
      l10n.tripDetail_title,
    );
    // The trip may have ended on the detail screen and now be in the list.
    if (running && mounted && widget.onFeatureSelected == null) {
      unawaited(_feed?.refreshHead());
      unawaited(_fetchCurrentTrip());
    }
  }

  Future<void> _openCharge(ChargeSummary charge) async {
    final l10n = AppLocalizations.of(context)!;
    await _open(
      ChargeLogDetailScreen(
        chargeId: charge.id,
        showAppBar: !widget.isTabletView,
        onBackPressed: () => _backToTimeline(l10n),
      ),
      l10n.chargeLog_detailTitle,
    );
    // The charge may have ended while its detail was open; the head read
    // replaces the row, which would otherwise stay unswipeable.
    if (charge.inProgress && mounted && widget.onFeatureSelected == null) {
      unawaited(_feed?.refreshHead());
    }
  }

  /// On a tablet the pane swaps the timeline for the detail and disposes this
  /// State; a phone pushes it.
  Future<void> _open(Widget screen, String title) async {
    if (widget.onFeatureSelected != null) {
      widget.onFeatureSelected!(screen, title);
    } else {
      await Navigator.push(
          context, MaterialPageRoute(builder: (context) => screen));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final activeVehicleId =
        context.select<OvmsDataProvider, String?>((p) => p.activeVehicle?.id);
    final hidden = context.select<AppSettingsProvider, Set<String>>(
        (s) => s.timelineHiddenSources);
    if (activeVehicleId != _vehicleId) _onActiveVehicleChanged(activeVehicleId);
    final feed = _feed;

    Widget body;
    if (feed == null) {
      body = ApiErrorView(error: StateError('No active vehicle selected'));
    } else if (feed.isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (feed.error != null) {
      // A failed load is not an empty timeline.
      body = ApiErrorView(error: feed.error, onRetry: _refresh);
    } else {
      // Offer the filter only with an event log. Without it nothing is hidden
      // either: a list switched off on another server would have no chip to
      // switch it back on.
      final filterable = [
        for (final source in feed.sources)
          if (source != TimelineSource.events || !_eventsUnsupported) source,
      ];
      final offersFilter = filterable.length > 2;
      _offersFilter = offersFilter;
      final effectiveHidden = offersFilter ? hidden : const <String>{};
      _updateRows(feed, effectiveHidden);
      final rows = _rows;
      final entryIndex = _entryIndex;
      final firstEntry = _firstDeletableRow;
      final firstEvent = _firstEventRow;
      final failed = feed.failedSources;
      // For an empty timeline, or when the only readable list is empty.
      final emptyText = rows.isNotEmpty || feed.hasMore
          ? null
          : effectiveHidden.isNotEmpty
              ? l10n.timeline_filteredEmpty
              : failed.contains(TimelineSource.trips)
                  ? l10n.chargeLog_noData
                  : failed.contains(TimelineSource.charges)
                      ? l10n.tripList_noTrips
                      : l10n.timeline_empty;
      body = CustomScrollView(
        controller: _scrollController,
        // Pull-to-refresh also on a short or empty timeline.
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (offersFilter)
            SliverToBoxAdapter(
              child: _SourceFilter(
                  sources: filterable, hidden: hidden, chipsKey: _filterKey),
            ),
          for (final source in failed)
            if (!effectiveHidden.contains(source.name))
              SliverToBoxAdapter(
                child: _FailedSourceCard(
                  text: switch (source) {
                    TimelineSource.trips => l10n.timeline_tripsFailed,
                    TimelineSource.charges => l10n.timeline_chargesFailed,
                    TimelineSource.events => l10n.timeline_eventsFailed,
                  },
                  busy: _retrying,
                  onRetry: _retryFailedSources,
                ),
              ),
          SliverList.builder(
            itemCount: rows.length,
            findChildIndexCallback: (key) =>
                key is ValueKey<String> ? entryIndex[key.value] : null,
            itemBuilder: (context, index) =>
                _buildRow(context, rows[index],
                    hintKey: index == firstEntry
                        ? _firstEntryKey
                        : index == firstEvent
                            ? _firstEventKey
                            : null),
          ),
          if (feed.isLoadingMore)
            const SliverToBoxAdapter(
              child: Center(
                child: Padding(
                    padding: EdgeInsets.all(8.0),
                    child: CircularProgressIndicator()),
              ),
            )
          else if (feed.loadMoreFailed)
            SliverToBoxAdapter(
              child: LoadMoreFailedRow(onRetry: feed.loadMore),
            ),
          // A sliver list takes no ambient padding, so add the navigation bar.
          // The empty text takes it as padding instead: a sliver after it would
          // make the empty screen scroll by the bar's height.
          if (emptyText != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding:
                    withBottomSystemInset(context, const EdgeInsets.all(16.0)),
                child: Center(
                  child: Text(emptyText, textAlign: TextAlign.center),
                ),
              ),
            )
          else
            bottomSystemInsetSliver(context, base: 8),
        ],
      );
    }

    final bodyWithRefresh = RefreshIndicator(onRefresh: _refresh, child: body);
    final content = widget.isTabletView
        ? bodyWithRefresh
        : Scaffold(
            appBar: AppBar(
              title: Text(l10n.timeline_title,
                  style: theme.appBarTheme.titleTextStyle),
            ),
            body: bodyWithRefresh,
          );

    // Always a child of this stack, with or without a hint: moving it would
    // rebuild the list and lose its scroll position.
    return Stack(
      fit: StackFit.expand,
      children: [
        content,
        if (_activeHints.isNotEmpty)
          FeatureHintOverlay(
            steps: [
              for (final hint in _activeHints) ..._hintSteps(hint, l10n),
            ],
            onDismissed: () => setState(() => _activeHints = const []),
          ),
      ],
    );
  }

  Widget _buildRow(BuildContext context, TimelineRow row, {GlobalKey? hintKey}) {
    switch (row) {
      case TimelineDayHeader(:final day):
        return _DayHeader(day: day, today: _today);
      case TimelineGapRow(:final parked, :final socDelta):
        return _GapRow(parked: parked, socDelta: socDelta);
      case TimelineRunningTripRow(:final trip):
        return CurrentTripCard(
          trip: trip,
          onTap: () => _openTrip(trip.id, running: true),
        );
      case TimelineEntryRow(:final entry):
        // A charge being recorded is not deletable: the server would drop the
        // rest of it. A running trip is never a row, only the card above.
        return Dismissible(
          key: ValueKey<String>(entry.key),
          direction: entry.deletable
              ? DismissDirection.endToStart
              : DismissDirection.none,
          confirmDismiss: (_) => _confirmDelete(entry),
          onDismissed: (_) => _delete(entry),
          background: const DeleteSwipeBackground(
              margin: EdgeInsets.symmetric(horizontal: 12, vertical: 4)),
          child: _EntryTile(
            key: hintKey,
            entry: entry,
            imageAuth: _imageAuth,
            onTap: () => switch (entry) {
              TripTimelineEntry(:final trip) => _openTrip(trip.id),
              ChargeTimelineEntry(:final charge) => _openCharge(charge),
              EventTimelineEntry(:final event) =>
                showVehicleEventDetails(context, event),
            },
          ),
        );
    }
  }
}

/// "Today", "Yesterday", or the date, with the year only when it is not the
/// current one.
@visibleForTesting
String timelineDayLabel(
    AppLocalizations l10n, String locale, DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return l10n.timeline_today;
  if (day == DateTime(today.year, today.month, today.day - 1)) {
    return l10n.timeline_yesterday;
  }
  return day.year == now.year
      ? DateFormat.MMMMEEEEd(locale).format(day)
      : DateFormat.yMMMMEEEEd(locale).format(day);
}

/// [value] at the one decimal the rows show. Precision and sign are decided on
/// this: 45.96 is "46", and −0.04 is "±0".
double _shownSoc(double value) => (value * 10).roundToDouble() / 10;

/// A SoC figure without a trailing ".0", to save room.
String _soc(AppSettingsProvider settings, double value) {
  final shown = _shownSoc(value);
  return settings.formatNumber(shown,
      precision: shown == shown.roundToDouble() ? 0 : 1);
}

/// A change of SoC with its sign: "+46", "−1.5".
String _socChange(AppSettingsProvider settings, double delta) {
  final shown = _shownSoc(delta);
  return '${formatters.changeSign(shown)}${_soc(settings, shown.abs())}';
}

/// The settings a row formats with. Subscribes only to the locale and the units,
/// so other settings writes do not rebuild every row.
AppSettingsProvider _watchFormatting(BuildContext context) {
  context.select<AppSettingsProvider, (String, UnitSystem, TemperatureUnit)>(
      (s) => (s.localeCode, s.unitSystem, s.temperatureUnit));
  return context.read<AppSettingsProvider>();
}

/// One `Hm` format per locale, not per row.
final Map<String, DateFormat> _hmFormats = {};
DateFormat _hmFormat(String locale) =>
    _hmFormats.putIfAbsent(locale, () => DateFormat.Hm(locale));

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.today});

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final settings = _watchFormatting(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        timelineDayLabel(l10n, settings.localeCode, day, today),
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold, color: palette.textSecondary),
      ),
    );
  }
}

/// The time the car stood between two entries, with the SoC change, as a compact
/// tile.
class _GapRow extends StatelessWidget {
  const _GapRow({required this.parked, required this.socDelta});

  final Duration parked;
  final double? socDelta;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final settings = _watchFormatting(context);
    final delta = socDelta;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(_compactTilePadding),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: _compactPictureWidth,
                height: _compactPictureHeight,
                child: _CompactPicture(
                  icon: Icons.local_parking,
                  color: palette.info,
                  label:
                      delta == null ? null : '${_socChange(settings, delta)} %',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _CompactHeight(
                child: Text(
                  l10n.timeline_parked(
                      formatters.formatCompactDuration(l10n, parked)),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold, color: palette.textPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gives every compact tile the height of a climate tile (title and two lines).
/// Reserved in text, not pixels, so it follows the font and text scale.
class _CompactHeight extends StatelessWidget {
  const _CompactHeight({required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final theme = Theme.of(context).textTheme;
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        ExcludeSemantics(
          child: Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(' ',
                    style: theme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(' ', style: theme.bodySmall),
                const SizedBox(height: 2),
                Text(' ', style: theme.bodySmall),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Size of a trip tile's picture; charges, parking and events take 2/3 of it,
/// padding included.
const double _pictureWidth = 112;
const double _pictureHeight = 75;
const double _tilePadding = 8;
const double _compactPictureWidth = _pictureWidth * 2 / 3;
const double _compactPictureHeight = _pictureHeight * 2 / 3;
const double _compactTilePadding = _tilePadding * 2 / 3;

/// The picture of a compact tile: an icon on its color, with an optional SoC
/// change under it.
class _CompactPicture extends StatelessWidget {
  const _CompactPicture(
      {required this.icon, required this.color, required this.label});

  final IconData icon;
  final Color color;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final label = this.label;
    // The box is fixed but the label follows the text scale, so scale it down
    // instead of overflowing.
    return ColoredBox(
      color: color.withValues(alpha: 0.15),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 22),
              if (label != null)
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: color, fontWeight: FontWeight.bold),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One trip, charge or event: the picture (the server's route rendering, or a
/// 2/3-size icon tile) on the left, and the figures.
class _EntryTile extends StatelessWidget {
  const _EntryTile({
    super.key,
    required this.entry,
    required this.imageAuth,
    required this.onTap,
  });

  final TimelineEntry entry;
  final KartoImageAuth? imageAuth;
  final VoidCallback onTap;

  bool get _compact => entry is! TripTimelineEntry;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final settings = _watchFormatting(context);
    final time = _hmFormat(settings.localeCode);
    final end = entry.endTime;
    final span = end == null
        ? '${time.format(entry.startTime.toLocal())} –'
        : '${time.format(entry.startTime.toLocal())} – '
            '${time.format(end.toLocal())}';
    // One line per thing the event did, each behind its icon. The title shows
    // the duration, the sheet behind the tap everything.
    final eventLines = switch (entry) {
      EventTimelineEntry(:final event) => _eventLines(l10n, settings, event),
      _ => const <_EventLine>[],
    };

    final (
      String title,
      Widget picture,
      List<String> figures,
      String? soc,
      Color socColor,
      bool running
    ) = switch (entry) {
      TripTimelineEntry(:final trip) => (
          l10n.timeline_trip,
          // Background while the image loads, or where there is none.
          ColoredBox(
            color: palette.surfaceSubtle,
            child: TripMapPreview(
              path: trip.previewPathFor(
                  light: theme.brightness == Brightness.light),
              auth: imageAuth,
              iconSize: 28,
              // Decoded at tile size; the server's 600 × 400 would take about a
              // megabyte per row in the image cache.
              decodeWidth:
                  (_pictureWidth * MediaQuery.devicePixelRatioOf(context))
                      .ceil(),
            ),
          ),
          [
            if (settings.formatTripDistance(l10n,
                    km: trip.distanceKm, miles: trip.distanceMiles)
                case final distance?)
              distance,
            if (trip.durationSeconds != null)
              formatters.formatCompactDuration(
                  l10n, Duration(seconds: trip.durationSeconds!)),
            if (trip.energyUsedKwh != null)
              '${settings.formatNumber(trip.energyUsedKwh!, precision: 1)} kWh',
          ],
          trip.startSoc != null && trip.endSoc != null
              ? l10n.trip_socStartEndRange(
                  _soc(settings, trip.startSoc!), _soc(settings, trip.endSoc!))
              : trip.socUsed != null
                  ? l10n.timeline_socDelta(_socChange(settings, -trip.socUsed!))
                  : null,
          palette.dischargingIndicator,
          false,
        ),
      ChargeTimelineEntry(:final charge) => (
          l10n.timeline_charge,
          _CompactPicture(
            icon: Icons.ev_station_outlined,
            color: palette.chargingIndicator,
            label: charge.startSoc == null || charge.endSoc == null
                ? null
                : '${_socChange(settings, charge.endSoc! - charge.startSoc!)} %',
          ),
          [
            if (charge.energyAddedKwh != null)
              '${settings.formatNumber(charge.energyAddedKwh!, precision: 1)} kWh',
            if (charge.durationSeconds != null)
              formatters.formatCompactDuration(
                  l10n, Duration(seconds: charge.durationSeconds!)),
            if (charge.maxPowerKw != null)
              l10n.timeline_maxPower(
                  '${settings.formatNumber(charge.maxPowerKw!, precision: 1)} kW'),
          ],
          // An unrecorded start is a bare dash, never 0 % or "–%"; an end still
          // to come is "…".
          charge.startSoc == null && charge.endSoc == null
              ? null
              : charge.startSoc != null && charge.endSoc != null
                  ? l10n.trip_socStartEndRange(_soc(settings, charge.startSoc!),
                      _soc(settings, charge.endSoc!))
                  : l10n.metric_valueRange(
                      charge.startSoc == null
                          ? '–'
                          : '${_soc(settings, charge.startSoc!)}%',
                      charge.endSoc == null
                          ? '…'
                          : '${_soc(settings, charge.endSoc!)}%'),
          palette.chargingIndicator,
          charge.inProgress,
        ),
      EventTimelineEntry(:final event) => (
          vehicleEventTitle(l10n, event.kind),
          _EventPicture(
            kind: event.kind,
            socChange: _eventSocChange(settings, event),
          ),
          const <String>[],
          null,
          palette.textSecondary,
          event.inProgress,
        ),
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding:
                EdgeInsets.all(_compact ? _compactTilePadding : _tilePadding),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: _compact ? _compactPictureWidth : _pictureWidth,
                    height: _compact ? _compactPictureHeight : _pictureHeight,
                    child: picture,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _CompactHeight(
                    enabled: _compact,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '$title  $span',
                                style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: palette.textPrimary),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (running) ...[
                              const SizedBox(width: 6),
                              _Badge(text: l10n.trip_inProgress),
                            ],
                          ],
                        ),
                        if (figures.isNotEmpty) ...[
                          SizedBox(height: _compact ? 2 : 4),
                          Text(
                            figures.join(' · '),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: palette.textSecondary),
                          ),
                        ],
                        if (soc != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            soc,
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: socColor, fontWeight: FontWeight.w600),
                          ),
                        ],
                        for (final line in eventLines) ...[
                          const SizedBox(height: 2),
                          _EventLineView(line: line),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The name of a vehicle event's kind.
String vehicleEventTitle(AppLocalizations l10n, VehicleEventKind kind) =>
    switch (kind) {
      VehicleEventKind.climate => l10n.timeline_climate,
      VehicleEventKind.auxCharge => l10n.timeline_auxCharge,
      VehicleEventKind.other => l10n.timeline_event,
    };

IconData _eventIcon(VehicleEventKind kind) => switch (kind) {
      VehicleEventKind.climate => Icons.thermostat_auto_outlined,
      VehicleEventKind.auxCharge => Icons.battery_charging_full_outlined,
      VehicleEventKind.other => Icons.bolt_outlined,
    };

Color _eventColor(AppPalette palette, VehicleEventKind kind) =>
    kind == VehicleEventKind.climate ? palette.info : palette.warning;

/// One line of an event's tile: what it did, behind that kind's icon.
class _EventLine {
  const _EventLine(this.kind, this.text, this.semantics);

  final VehicleEventKind kind;
  final String text;

  /// The line in words for a screen reader.
  final String semantics;
}

/// The cabin line for a climate session, and the 12 V line for anything that
/// charged that battery. Unknown lines are left out, except that a 12 V charge
/// without figures still says it happened.
List<_EventLine> _eventLines(AppLocalizations l10n,
    AppSettingsProvider settings, VehicleEventSummary event) {
  String volts(double v) => '${settings.formatNumber(v, precision: 1)} V';
  final lines = <_EventLine>[];
  if (event.kind != VehicleEventKind.auxCharge &&
      event.cabinTempStart != null &&
      event.cabinTempEnd != null) {
    final from =
        settings.formatTemperature(l10n, event.cabinTempStart, precision: 0);
    final to =
        settings.formatTemperature(l10n, event.cabinTempEnd, precision: 0);
    lines.add(_EventLine(VehicleEventKind.climate,
        l10n.metric_valueRange(from, to), l10n.timeline_cabinTemp(from, to)));
  }
  final showsAux = event.kind != VehicleEventKind.climate || event.auxCharged;
  if (showsAux) {
    final figures = [
      if (event.auxVoltageStart != null && event.auxVoltageEnd != null)
        l10n.metric_valueRange(
            volts(event.auxVoltageStart!), volts(event.auxVoltageEnd!)),
      if (event.auxEnergyWh != null)
        '${settings.formatNumber(event.auxEnergyWh!, precision: 0)} Wh',
    ].join(' · ');
    if (figures.isNotEmpty) {
      lines.add(_EventLine(VehicleEventKind.auxCharge, figures,
          '${l10n.timeline_auxCharged}: $figures'));
    } else if (event.kind == VehicleEventKind.climate) {
      lines.add(_EventLine(VehicleEventKind.auxCharge, l10n.timeline_auxCharged,
          l10n.timeline_auxCharged));
    }
  }
  return lines;
}

/// What the event cost the traction battery, e.g. "−2"; only from a whole
/// percent on, since less is noise of the SoC estimate.
String? _eventSocChange(
    AppSettingsProvider settings, VehicleEventSummary event) {
  final start = event.startSoc;
  final end = event.endSoc;
  if (start == null || end == null) return null;
  final delta = _shownSoc(end - start);
  if (delta.abs() < 1) return null;
  return _socChange(settings, delta);
}

class _EventLineView extends StatelessWidget {
  const _EventLineView({required this.line});

  final _EventLine line;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final style = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: palette.textSecondary);
    return Semantics(
      label: line.semantics,
      excludeSemantics: true,
      child: Row(
        children: [
          Icon(_eventIcon(line.kind),
              size: 16, color: _eventColor(palette, line.kind)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(line.text,
                style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}

/// An event's picture: its kind's icon and what it took from the traction
/// battery.
class _EventPicture extends StatelessWidget {
  const _EventPicture({required this.kind, this.socChange});

  final VehicleEventKind kind;

  /// E.g. "−2"; null when below one percent or unknown.
  final String? socChange;

  @override
  Widget build(BuildContext context) => _CompactPicture(
        icon: _eventIcon(kind),
        color: _eventColor(AppColors.of(context), kind),
        label: socChange == null ? null : '$socChange %',
      );
}

/// Shows everything the server recorded about a vehicle event in a sheet, since
/// events have no screen: the time under the title, one section each for
/// climate, 12 V and traction battery, and the detection source. Sections with
/// nothing known are left out.
Future<void> showVehicleEventDetails(
    BuildContext context, VehicleEventSummary event) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      final settings = context.watch<AppSettingsProvider>();
      final theme = Theme.of(context);
      final palette = AppColors.of(context);
      final time = DateFormat.Hm(settings.localeCode);
      String temp(double? v) =>
          settings.formatTemperature(l10n, v, precision: 1);
      String volts(double? v) =>
          v == null ? '–' : '${settings.formatNumber(v, precision: 1)} V';
      String socOf(double? v) => v == null ? '–' : '${_soc(settings, v)} %';
      String range(String a, String b) => l10n.metric_valueRange(a, b);

      final start = event.startTime.toLocal();
      final duration = event.durationAt(DateTime.now());
      final when = [
        DateFormat.MMMEd(settings.localeCode).format(start),
        '${time.format(start)} – '
            '${event.endTime == null ? '…' : time.format(event.endTime!.toLocal())}',
        if (duration != null) formatters.formatCompactDuration(l10n, duration),
      ].join(' · ');

      final climate = <(String, String)>[
        if (event.cabinTempStart != null || event.cabinTempEnd != null)
          (
            l10n.timeline_eventCabin,
            range(temp(event.cabinTempStart), temp(event.cabinTempEnd))
          ),
        if (event.cabinSetpoint != null)
          (l10n.timeline_eventSetpoint, temp(event.cabinSetpoint)),
        if (event.ambientTemp != null)
          (l10n.timeline_eventAmbient, temp(event.ambientTemp)),
      ];
      final aux = <(String, String)>[
        if (event.auxVoltageStart != null || event.auxVoltageEnd != null)
          (
            l10n.timeline_eventVoltage,
            range(volts(event.auxVoltageStart),
                event.auxVoltageEnd == null ? '…' : volts(event.auxVoltageEnd))
          ),
        if (event.auxEnergyWh != null)
          (
            l10n.timeline_eventEnergy,
            '${settings.formatNumber(event.auxEnergyWh!, precision: 0)} Wh'
          ),
      ];
      // A climate session that charged the 12 V battery without recorded
      // figures still says so.
      if (aux.isEmpty &&
          event.kind == VehicleEventKind.climate &&
          event.auxCharged) {
        aux.add((l10n.timeline_auxCharged, ''));
      }
      final traction = <(String, String)>[
        if (event.startSoc != null || event.endSoc != null)
          (
            l10n.timeline_eventSoc,
            range(socOf(event.startSoc),
                event.endSoc == null ? '…' : socOf(event.endSoc))
          ),
        if (event.startSoc != null && event.endSoc != null)
          (
            l10n.timeline_eventSocChange,
            '${_socChange(settings, event.endSoc! - event.startSoc!)} %'
          ),
      ];
      final kindColor = _eventColor(palette, event.kind);

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: kindColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(_eventIcon(event.kind), color: kindColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(vehicleEventTitle(l10n, event.kind),
                            style: theme.textTheme.titleLarge),
                        // Date, span and duration stay on one line, shrunk if
                        // needed.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(when,
                              maxLines: 1,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(color: palette.textSecondary)),
                        ),
                      ],
                    ),
                  ),
                  if (event.inProgress) _Badge(text: l10n.trip_inProgress),
                ],
              ),
              const SizedBox(height: 16),
              if (event.kind != VehicleEventKind.auxCharge &&
                  climate.isNotEmpty)
                _EventSection(
                  icon: _eventIcon(VehicleEventKind.climate),
                  color: _eventColor(palette, VehicleEventKind.climate),
                  title: l10n.timeline_eventSectionClimate,
                  rows: climate,
                ),
              if (aux.isNotEmpty)
                _EventSection(
                  icon: _eventIcon(VehicleEventKind.auxCharge),
                  color: _eventColor(palette, VehicleEventKind.auxCharge),
                  title: l10n.timeline_eventAuxVoltage,
                  rows: aux,
                ),
              if (traction.isNotEmpty)
                _EventSection(
                  icon: Icons.electric_car_outlined,
                  color: palette.textSecondary,
                  title: l10n.timeline_eventSectionTraction,
                  rows: traction,
                ),
              if (event.source case final source?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Text(l10n.timeline_eventRecognizedBy,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: palette.textTertiary)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          switch (source) {
                            VehicleEventSource.metric =>
                              l10n.timeline_eventSourceMetric,
                            VehicleEventSource.event =>
                              l10n.timeline_eventSourceEvent,
                            VehicleEventSource.both =>
                              '${l10n.timeline_eventSourceEvent} + ${l10n.timeline_eventSourceMetric}',
                          },
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: palette.textTertiary),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// One group of an event's sheet: heading with icon, and label/value rows. A row
/// with an empty value is a statement.
class _EventSection extends StatelessWidget {
  const _EventSection({
    required this.icon,
    required this.color,
    required this.title,
    required this.rows,
  });

  final IconData icon;
  final Color color;
  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppColors.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: palette.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: theme.textTheme.titleSmall?.copyWith(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Label and value share a line where both fit; otherwise the value
          // goes below. Two fixed halves would break long labels mid-word.
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    Text(label,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: palette.textSecondary)),
                    if (value.isNotEmpty)
                      Text(value,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Which of the timeline's lists are shown. Only a view setting; the feed reads
/// on underneath.
class _SourceFilter extends StatelessWidget {
  const _SourceFilter(
      {required this.sources, required this.hidden, this.chipsKey});

  final List<TimelineSource> sources;
  final Set<String> hidden;

  /// On the chips, not the strip: the hint's spotlight covers the keyed box, and
  /// the strip is as wide as the screen.
  final Key? chipsKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.read<AppSettingsProvider>();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        key: chipsKey,
        children: [
          for (final source in sources)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(switch (source) {
                  TimelineSource.trips => l10n.timeline_filterTrips,
                  TimelineSource.charges => l10n.timeline_filterCharges,
                  TimelineSource.events => l10n.timeline_filterEvents,
                }),
                selected: !hidden.contains(source.name),
                // The last list shown stays on; with none, the fill would read
                // every page of every list.
                onSelected: !hidden.contains(source.name) &&
                        sources.where((s) => !hidden.contains(s.name)).length <=
                            1
                    ? null
                    : (on) =>
                        settings.setTimelineSourceHidden(source.name, !on),
              ),
            ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.of(context).success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// Says that one list could not be read and is missing here.
class _FailedSourceCard extends StatelessWidget {
  const _FailedSourceCard({
    required this.text,
    required this.busy,
    required this.onRetry,
  });

  final String text;

  /// The retry is under way: a spinner replaces the button.
  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: palette.warning),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
            if (busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else
              TextButton(onPressed: onRetry, child: Text(l10n.apiError_retry)),
          ],
        ),
      ),
    );
  }
}
