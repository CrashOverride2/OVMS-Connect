import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:ovms_connect/core/api/karto_api_service.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/trip_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/utils/constants.dart' show topicVEOn;
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/trips/trip_detail_screen.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';
import 'package:ovms_connect/presentation/widgets/paged_list.dart';
import 'package:ovms_connect/presentation/widgets/delete_swipe.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:ovms_connect/presentation/widgets/tab_visibility.dart';
import 'package:ovms_connect/presentation/widgets/trip_map_preview.dart';
import 'package:ovms_connect/presentation/widgets/trip_stats_widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';

class TripListScreen extends StatefulWidget {
  final bool isTabletView;
  final Function(Widget screen, String title)? onFeatureSelected;

  /// Replaces the Karto client in tests.
  @visibleForTesting
  final KartoApiService? apiService;

  /// How often a running trip is re-read while the screen is open.
  @visibleForTesting
  static Duration currentTripPollInterval = const Duration(seconds: 30);

  /// How many polls an ended trip gets to turn up in the list's first page. On a
  /// timeout the server's reaper, running every five minutes, completes it, and
  /// a trip too short to keep never appears; twelve polls are six minutes.
  /// Failed page reads count too, or a dead list would be polled forever.
  @visibleForTesting
  static int foldInMaxReads = 12;

  const TripListScreen({
    super.key,
    this.isTabletView = false,
    this.onFeatureSelected,
    this.apiService,
  });

  @override
  State<TripListScreen> createState() => _TripListScreenState();
}

class _TripListScreenState extends State<TripListScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final KartoApiService _apiService =
      widget.apiService ?? KartoApiService();
  final List<TripSummary> _trips = [];
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;

  /// The last read of a next page failed. Scrolling does not retry; the row
  /// under the list does ([LoadMoreFailedRow]).
  bool _loadMoreFailed = false;
  bool _fillScheduled = false;
  int _currentPage = 1;

  /// Failure of the last load, null on success. Kept as the thrown object so
  /// the view can tell an expired key from an unreachable server.
  Object? _loadError;
  KartoImageAuth? _imageAuth;

  TripStatistics? _stats;

  /// The trip in progress, above the list of completed ones. Re-read every
  /// [TripListScreen.currentTripPollInterval] while there is one or the vehicle
  /// is on. When it goes away the list is reloaded, where it reappears unless
  /// too short to keep.
  CurrentTrip? _currentTrip;
  Timer? _currentTripTimer;
  bool? _lastVehicleOn;

  /// The read of the trip in progress under way; callers with the same
  /// [_pollSerial] join it instead of starting a second one.
  Future<void>? _currentTripFetch;
  int _currentTripFetchSerial = -1;

  /// Numbers each read, so it stops being joinable once its answer is applied: a
  /// later caller would only wait for the list reload behind it.
  int _readToken = 0;

  /// Ended trips not in the list yet, with the polls each still gets. While
  /// there are any, polling continues and every read retries the fold-in: a
  /// reload may fail or run before the server has completed the trip.
  final Map<String, int> _foldInPending = {};

  /// Deletes that succeeded since the next page was computed, and the page
  /// size. Each delete moves later rows up by one, so the next read also goes
  /// back as many pages as that covers, or rows would be skipped.
  int _deletedSincePage = 0;
  int _pageLimit = 10;

  /// Advances on a vehicle switch, so answers for the previous vehicle are
  /// dropped.
  int _pollSerial = 0;

  /// Advances on every load of the first page; only the newest load may write
  /// the list, see [_reloadList].
  int _listGeneration = 0;

  /// Advances whenever the list is emptied and read again, but not on a quiet
  /// reload. A scrolled page, or a row put back by a failed delete, only lands in
  /// the list it was taken from. Not keyed on [_listGeneration]: a fold-in would
  /// discard the page under way, and the scroll would not ask again.
  int _listEpoch = 0;

  /// Trips swiped away, their delete pending or done. Every arriving page leaves
  /// them out, since a read may predate the delete. A failed delete removes its
  /// id.
  final Set<String> _deletedTripIds = {};

  /// The vehicle everything on screen belongs to.
  String? _vehicleId;

  /// Polling pauses in the background and while a trip pushed here covers the
  /// screen. Counted, since a double tap pushes two.
  bool _backgrounded = false;
  int _detailsOnTop = 0;

  /// Whether the home tab holding the list is on screen, see [TabVisibility].
  /// Without one (pushed route, tablet pane) it counts as visible.
  bool _tabVisible = true;

  /// The server has no route for trips in progress (404); it is not polled
  /// again while the screen lives.
  bool _currentTripUnsupported = false;

  late TabController _tabController;
  int _selectedTabIndex = 0;

  /// Whether the one-off hint (swipe to delete, statistics tabs) is up. Decided
  /// after the first load, and only with a trip in the list; otherwise the hint
  /// is not spent.
  bool _showHint = false;
  final GlobalKey _firstTripKey = GlobalKey();
  final GlobalKey _statsTabsKey = GlobalKey();

  /// Whether the hint on the running trip is up. Decided after the first load
  /// (both hints then form one overlay, this one first) and on every read of the
  /// trip in progress. Only with a card to point at; otherwise not spent.
  bool _showCurrentTripHint = false;
  final GlobalKey _currentTripKey = GlobalKey();

  /// Set once the first load has decided the hints. A trip read landing before
  /// that leaves the decision to it, or two overlays would go up.
  SharedPreferences? _hintPrefs;

  /// Key of the cached chart input: the date-correct form sorts and fills the
  /// periods, and the list rebuilds on every page, poll and scroll.
  ({TripStatistics? stats, int tab, bool dateCorrect})? _statsMemoKey;
  List<StatDetail> _statsMemo = const [];

  List<StatDetail> _getStatsForTab(int tabIndex,
      {required bool useDateCorrectMode}) {
    final key = (stats: _stats, tab: tabIndex, dateCorrect: useDateCorrectMode);
    final memoKey = _statsMemoKey;
    if (memoKey != null &&
        identical(memoKey.stats, key.stats) &&
        memoKey.tab == key.tab &&
        memoKey.dateCorrect == key.dateCorrect) {
      return _statsMemo;
    }
    _statsMemoKey = key;
    return _statsMemo =
        _computeStatsForTab(tabIndex, useDateCorrectMode: useDateCorrectMode);
  }

  List<StatDetail> _computeStatsForTab(int tabIndex,
      {required bool useDateCorrectMode}) {
    if (_stats == null) return [];
    final int maxBars = _stats!.daily.length;
    List<StatDetail> selectedStats;
    ChartPeriod selectedPeriod;
    switch (tabIndex) {
      case 0:
        selectedStats = _stats!.daily;
        selectedPeriod = ChartPeriod.daily;
        break;
      case 1:
        selectedStats = _stats!.weekly;
        selectedPeriod = ChartPeriod.weekly;
        break;
      default:
        selectedStats = _stats!.monthly;
        selectedPeriod = ChartPeriod.monthly;
    }
    List<StatDetail> trimmedStats;
    if (tabIndex == 0 || maxBars == 0 || selectedStats.length <= maxBars) {
      trimmedStats = selectedStats;
    } else {
      trimmedStats = selectedStats.sublist(selectedStats.length - maxBars);
    }

    if (!useDateCorrectMode) {
      return trimmedStats;
    }

    return _toDateCorrectTripStats(trimmedStats, selectedPeriod);
  }

  List<StatDetail> _toDateCorrectTripStats(
      List<StatDetail> source, ChartPeriod period) {
    if (source.isEmpty) return source;

    final List<StatDetail> sorted = [...source]
      ..sort((a, b) => a.period.compareTo(b.period));
    final int count = sorted.length;

    StatDetail emptyFor(DateTime periodStart) {
      return StatDetail(
        period: periodStart,
        totalDistanceKm: 0,
        totalDurationSeconds: 0,
        tripCount: 0,
        averageDistancePerTripKm: 0,
        averageDurationPerTripSeconds: 0,
        overallAverageSpeedKph: 0,
        longestTripKm: 0,
        shortestTripKm: 0,
      );
    }

    switch (period) {
      case ChartPeriod.daily:
        final DateTime end = DateTime(sorted.last.period.year,
            sorted.last.period.month, sorted.last.period.day);
        final Map<DateTime, StatDetail> byPeriod = {
          for (final stat in sorted)
            DateTime(stat.period.year, stat.period.month, stat.period.day): stat
        };
        return List.generate(count, (index) {
          // By the calendar, not by 24 hours: after a clock change that would
          // miss midnight, and with it the map's key.
          final DateTime periodStart = DateTime(
              end.year, end.month, end.day - (count - 1 - index));
          return byPeriod[periodStart] ?? emptyFor(periodStart);
        });
      case ChartPeriod.weekly:
        final DateTime end = DateTime(sorted.last.period.year,
            sorted.last.period.month, sorted.last.period.day);
        final Map<DateTime, StatDetail> byPeriod = {
          for (final stat in sorted)
            DateTime(stat.period.year, stat.period.month, stat.period.day): stat
        };
        return List.generate(count, (index) {
          final DateTime periodStart = DateTime(
              end.year, end.month, end.day - 7 * (count - 1 - index));
          return byPeriod[periodStart] ?? emptyFor(periodStart);
        });
      case ChartPeriod.monthly:
        final DateTime end =
            DateTime(sorted.last.period.year, sorted.last.period.month);
        final Map<DateTime, StatDetail> byPeriod = {
          for (final stat in sorted)
            DateTime(stat.period.year, stat.period.month): stat
        };
        return List.generate(count, (index) {
          final DateTime periodStart = _addMonths(end, -(count - 1 - index));
          return byPeriod[periodStart] ?? emptyFor(periodStart);
        });
    }
  }

  DateTime _addMonths(DateTime date, int months) {
    final int totalMonths = (date.year * 12) + (date.month - 1) + months;
    final int year = totalMonths ~/ 12;
    final int month = (totalMonths % 12) + 1;
    return DateTime(year, month);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 3, vsync: this);
    _vehicleId = context.read<OvmsDataProvider>().activeVehicle?.id;
    _initialize();
    _scrollController.addListener(_onScroll);
  }

  /// Asks for the next page well before the end ([nearPagedListEnd]), so
  /// scrolling does not stop under a spinner.
  void _onScroll() {
    if (_loadMoreFailed || !_scrollController.hasClients) return;
    if (nearPagedListEnd(_scrollController.position)) _fetchPaginatedTrips();
  }

  /// Reads on while the list's end is near after a frame: a page that does not
  /// fill the screen or brings only known rows triggers no scroll.
  void _scheduleFill() {
    if (_fillScheduled) return;
    _fillScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fillScheduled = false;
      if (!mounted) return;
      _onScroll();
    });
  }

  void _retryLoadMore() {
    setState(() => _loadMoreFailed = false);
    _fetchPaginatedTrips();
  }

  /// Stops polling while the tab is hidden and reads at once when shown. Uses
  /// the subscribing form, so visibility arrives as a dependency change.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TabVisibility.of(context);
    if (visible == _tabVisible) return;
    _tabVisible = visible;
    if (visible) {
      _resumePolling();
    } else {
      _stopPolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _currentTripTimer?.cancel();
    _currentTripTimer = null;
    _scrollController.dispose();
    _tabController.dispose();
    if (widget.apiService == null) _apiService.dispose();
    super.dispose();
  }

  /// Polling stops in the background and resumes with an immediate read.
  /// `inactive` is ignored: iOS reports it for Face ID and the app switcher.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        if (!_backgrounded) {
          _backgrounded = true;
          _stopPolling();
        }
      case AppLifecycleState.resumed:
        if (_backgrounded) {
          _backgrounded = false;
          _resumePolling();
        }
      case AppLifecycleState.inactive:
        break;
    }
  }

  bool get _vehicleIsOn =>
      mounted &&
      (context.read<OvmsDataProvider>().getMetric<bool>(topicVEOn) ?? false);

  /// Whether a poll may be scheduled: not in the background, a hidden tab or
  /// under a pushed trip, nor for a server without the route.
  bool get _canPoll =>
      mounted &&
      _tabVisible &&
      !_backgrounded &&
      _detailsOnTop == 0 &&
      !_currentTripUnsupported;

  void _stopPolling() {
    _currentTripTimer?.cancel();
    _currentTripTimer = null;
  }

  /// Not held back by a list load: a read still out is joined, and one that
  /// answered may have armed nothing (see [_onVehicleOnChanged]).
  void _resumePolling() {
    if (_canPoll) _fetchCurrentTrip();
  }

  /// Schedules the next read while there is a trip in progress, the vehicle is
  /// on, or an ended trip is missing from the list. Cancels any timer first, so
  /// there is only one poll chain.
  void _armPoll() {
    _stopPolling();
    if (!_canPoll) return;
    if (_currentTrip != null || _vehicleIsOn || _foldInPending.isNotEmpty) {
      _currentTripTimer =
          Timer(TripListScreen.currentTripPollInterval, _fetchCurrentTrip);
    }
  }

  /// Reads the trip in progress. Joins a read under way for the same vehicle;
  /// two would arm two timers, and the orphan would outlive `dispose`.
  Future<void> _fetchCurrentTrip() {
    final running = _currentTripFetch;
    if (running != null && _currentTripFetchSerial == _pollSerial) {
      return running;
    }
    final serial = _pollSerial;
    final fetch = _readCurrentTrip(serial, ++_readToken);
    _currentTripFetch = fetch;
    _currentTripFetchSerial = serial;
    fetch.whenComplete(() {
      if (identical(_currentTripFetch, fetch)) _currentTripFetch = null;
    }).ignore();
    return fetch;
  }

  Future<void> _readCurrentTrip(int serial, int token) async {
    _stopPolling();
    if (!mounted || _currentTripUnsupported) return;
    final vehicleId = _vehicleId;
    if (vehicleId == null) return;
    CurrentTrip? current;
    var answered = false;
    var unsupported = false;
    try {
      current = await _apiService.getCurrentTrip(vehicleId: vehicleId);
      answered = true;
    } on OvmsApiException catch (e) {
      if (e.statusCode == 404) {
        // The server predates the route; stop asking.
        _currentTripUnsupported = true;
        unsupported = true;
        appLog('Trips in progress are not offered by this server: $e');
      } else {
        appLog('Error fetching the trip in progress: $e');
      }
    } catch (e) {
      // The card stays as it was.
      appLog('Error fetching the trip in progress: $e');
    }
    // Drop an answer for a vehicle no longer active; the switch started its own
    // read.
    if (!mounted || serial != _pollSerial || vehicleId != _vehicleId) return;
    if (unsupported) {
      // The route vanished (server rolled back), so nothing will update the
      // card or find ended trips any more: read the list one last time.
      final lookAgain = _currentTrip != null || _foldInPending.isNotEmpty;
      _foldInPending.clear();
      if (_currentTrip != null) {
        setState(() {
          _currentTrip = null;
          _showCurrentTripHint = false;
        });
      }
      if (_readToken == token) _currentTripFetch = null;
      if (lookAgain && !_isLoading) await _reloadList(quiet: true);
      return;
    }
    var ended = false;
    if (answered) {
      final previous = _currentTrip;
      // A new id means one trip ended and another started between two polls.
      ended = previous != null && (current == null || current.id != previous.id);
      if (ended) _foldInPending[previous.id] = TripListScreen.foldInMaxReads;
      // Rebuild only when the answer changed.
      if (current != previous) {
        setState(() {
          _currentTrip = current;
          // The hint goes with its card and stays spent.
          if (current == null) _showCurrentTripHint = false;
        });
      }
      _maybeShowCurrentTripHint();
    }
    // The answer is applied; the rest of this read is only the list reload, so
    // new callers get a read of their own.
    if (_readToken == token) _currentTripFetch = null;
    // A trip that just ended reloads even over a full load, whose request may
    // predate the end; older fold-ins are checked when that load lands.
    // Statistics only for a trip that just ended, not for retries.
    if (ended || (_foldInPending.isNotEmpty && !_isLoading)) {
      await _reloadList(quiet: true, stats: ended);
      if (!mounted || serial != _pollSerial) return;
    }
    // This poll counts against every open fold-in, page or no page.
    _foldInPending.updateAll((_, left) => left - 1);
    _foldInPending.removeWhere((_, left) => left <= 0);
    _armPoll();
  }

  /// Starts polling when the vehicle switches on: the server creates a trip with
  /// the first GPS fix.
  void _onVehicleOnChanged(bool isOn) {
    final previous = _lastVehicleOn;
    _lastVehicleOn = isOn;
    // Not held back by a list load: its read of the trip may have answered with
    // the car off and armed nothing, so only this transition starts polling.
    if (previous == null || previous == isOn) return;
    if (isOn && _currentTrip == null && _currentTripTimer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_canPoll) _fetchCurrentTrip();
      });
    }
  }

  /// The active vehicle changed (possible on a tablet). Drops everything shown
  /// in the build that noticed, so no frame shows the old car's trips, and reads
  /// again after it.
  void _onActiveVehicleChanged(String? vehicleId) {
    _vehicleId = vehicleId;
    _pollSerial++;
    _listGeneration++;
    _listEpoch++;
    _stopPolling();
    _currentTrip = null;
    _showCurrentTripHint = false;
    _showHint = false;
    _lastVehicleOn = null;
    _foldInPending.clear();
    _deletedSincePage = 0;
    _trips.clear();
    _stats = null;
    _currentPage = 1;
    _hasMore = true;
    _isLoadingMore = false;
    _loadMoreFailed = false;
    _loadError = null;
    _isLoading = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _vehicleId == vehicleId) _refresh();
    });
  }

  Future<void> _openTrip(AppLocalizations l10n, String tripId) async {
    final tripDetailScreen = TripDetailScreen(
      tripId: tripId,
      showAppBar: !widget.isTabletView,
      apiService: widget.apiService,
      onBackPressed: () {
        if (widget.onFeatureSelected != null) {
          widget.onFeatureSelected!(
            TripListScreen(
                isTabletView: true,
                onFeatureSelected: widget.onFeatureSelected,
                apiService: widget.apiService),
            l10n.tripList_title,
          );
        }
      },
    );
    if (widget.onFeatureSelected != null) {
      // The tablet pane swaps the list for the trip and disposes this State.
      widget.onFeatureSelected!(tripDetailScreen, l10n.tripDetail_title);
    } else {
      // A phone keeps the list mounted under the trip, so pause polling until it
      // is on top again.
      _detailsOnTop++;
      _stopPolling();
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => tripDetailScreen),
      );
      if (!mounted) return;
      _detailsOnTop--;
      _resumePolling();
    }
  }

  /// Does not wait for the preview key: a Keychain read is slow, and one that
  /// throws must not block the list.
  Future<void> _initialize() async {
    unawaited(_loadImageAuth());
    final prefs = await SharedPreferences.getInstance();
    await _refresh();
    _hintPrefs = prefs;
    await _maybeShowHint(prefs);
  }

  Future<void> _loadImageAuth() async {
    final imageAuth = await KartoImageAuth.tryLoad();
    if (mounted && imageAuth != null) setState(() => _imageAuth = imageAuth);
  }

  /// Recorded as seen when shown, not when dismissed, so killing the app under
  /// the hint does not bring it back. The overlay scrolls the first row into
  /// view itself.
  Future<void> _maybeShowHint(SharedPreferences prefs) async {
    if (!mounted) return;
    final swipe = _trips.isNotEmpty &&
        !FeatureHintStore.wasSeen(prefs, FeatureHint.tripListSwipe);
    // The card is only on screen over a list that loaded.
    final current = _currentTrip != null &&
        !_isLoading &&
        _loadError == null &&
        !FeatureHintStore.wasSeen(prefs, FeatureHint.currentTrip);
    if (!swipe && !current) return;
    setState(() {
      _showHint = _showHint || swipe;
      _showCurrentTripHint = _showCurrentTripHint || current;
    });
    if (swipe) await FeatureHintStore.markSeen(prefs, FeatureHint.tripListSwipe);
    if (current) await FeatureHintStore.markSeen(prefs, FeatureHint.currentTrip);
  }

  /// The hint for a trip in progress that turned up after the first load. Not
  /// over another hint (the next read retries), nor while the list loads or
  /// failed, when no card is drawn.
  void _maybeShowCurrentTripHint() {
    final prefs = _hintPrefs;
    if (prefs == null || !mounted || _currentTrip == null) return;
    if (_isLoading || _loadError != null) return;
    if (_showHint || _showCurrentTripHint) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.currentTrip)) return;
    setState(() => _showCurrentTripHint = true);
    FeatureHintStore.markSeen(prefs, FeatureHint.currentTrip);
  }

  List<FeatureHintStep> _hintSteps(AppLocalizations l10n) => [
        if (_showCurrentTripHint && _currentTrip != null)
          FeatureHintStep(
            target: _currentTripKey,
            title: l10n.tripList_title,
            text: l10n.tripListHint_currentTrip,
          ),
        if (_showHint) ...[
          FeatureHintStep(
            target: _firstTripKey,
            title: l10n.tripList_title,
            text: l10n.tripListHint_swipe,
          ),
          if (_stats != null)
            FeatureHintStep(
              target: _statsTabsKey,
              title: l10n.tripList_title,
              text: l10n.tripListHint_stats,
            ),
        ],
      ];

  /// Reads everything again: first page, statistics and the trip in progress.
  Future<void> _refresh() async {
    await Future.wait([
      _reloadList(),
      _fetchCurrentTrip(),
    ]);
  }

  /// Reads the first page of the list and the statistics.
  ///
  /// Only the newest load ([_listGeneration]) may write. [quiet] keeps the list
  /// and the scroll position and folds new rows in; during a full load it
  /// becomes a full one, since that load's request may predate a trip's end.
  /// Without [stats], a quiet reload reads the statistics only if the page
  /// brought a new row.
  Future<void> _reloadList({bool quiet = false, bool stats = true}) async {
    if (!mounted) return;
    final generation = ++_listGeneration;
    final vehicleId = _vehicleId;
    quiet = quiet && !_isLoading;
    final withStats = stats || !quiet;
    if (!quiet) {
      setState(() {
        // A page still loading belongs to the list being replaced. A quiet
        // reload keeps it: [_appendPage] drops what the moved boundary repeats.
        _listEpoch++;
        _deletedSincePage = 0;
        _isLoadingMore = false;
        _loadMoreFailed = false;
        _isLoading = true;
        _trips.clear();
        _stats = null;
        _currentPage = 1;
        _hasMore = true;
        _loadError = null;
      });
    }

    TripStatistics? freshStats;
    PaginatedTripSummary? page;
    Object? error;
    if (vehicleId == null) {
      error = Exception('No active vehicle selected');
    } else {
      await Future.wait([
        if (withStats)
          () async {
            try {
              freshStats =
                  await _apiService.getTripStatistics(vehicleId: vehicleId);
            } catch (e) {
              appLog('Error fetching trip stats: $e');
            }
          }(),
        () async {
          try {
            page = await _apiService.getTrips(vehicleId: vehicleId, page: 1);
          } catch (e) {
            appLog('Error fetching trips list: $e');
            error = e;
          }
        }(),
      ]);
    }
    if (!mounted || generation != _listGeneration || vehicleId != _vehicleId) {
      return;
    }
    var added = 0;
    setState(() {
      _isLoading = false;
      if (freshStats != null) _stats = freshStats;
      final fresh = page;
      if (fresh == null) {
        // A failed quiet reload leaves the list as it was.
        if (!quiet && _trips.isEmpty) _loadError = error;
        return;
      }
      _loadError = null;
      if (fresh.pagination.limit > 0) _pageLimit = fresh.pagination.limit;
      _settleFoldIns(fresh);
      final rows = fresh.trips.where((t) => !_deletedTripIds.contains(t.id));
      if (quiet) {
        // Add the rows of page 1 not shown yet, in the server's order;
        // [_appendPage] de-duplicates the moved page boundary. Page 1 is
        // contiguous from the top, so a row past the last one shown is the next.
        final shown = {for (final t in _trips) t.id};
        for (final trip in rows.where((t) => !shown.contains(t.id))) {
          _insertInOrder(trip, mayAppend: true);
          added++;
        }
        if (_currentPage == 1) _applyPagination(fresh, requested: 1);
      } else {
        _trips
          ..clear()
          ..addAll(rows);
        _currentPage = 1;
        _applyPagination(fresh, requested: 1);
      }
    });
    // A trip in progress read during the load waited for it.
    _maybeShowCurrentTripHint();
    // Not awaited: the list is ready without the statistics.
    if (!withStats && added > 0) unawaited(_reloadStats());
  }

  /// Reads only the statistics, after a fold-in retry brought a row.
  Future<void> _reloadStats() async {
    final vehicleId = _vehicleId;
    final epoch = _listEpoch;
    if (vehicleId == null) return;
    try {
      final stats = await _apiService.getTripStatistics(vehicleId: vehicleId);
      if (!mounted || vehicleId != _vehicleId || epoch != _listEpoch) return;
      setState(() => _stats = stats);
    } catch (e) {
      appLog('Error fetching trip stats: $e');
    }
  }

  /// Removes ended trips from [_foldInPending] once the first page has them.
  /// Only polls count the remaining attempts down.
  void _settleFoldIns(PaginatedTripSummary firstPage) {
    _foldInPending.removeWhere((id, _) =>
        firstPage.trips.any((t) => t.id == id) || _deletedTripIds.contains(id));
  }

  /// Inserts [trip] in the server's order (newest start first), below rows with
  /// the same start. Past the last row only when [mayAppend]: with more pages to
  /// come, an older row arrives with its own page.
  bool _insertInOrder(TripSummary trip, {required bool mayAppend}) {
    final at = _trips.indexWhere((t) => t.startTime.isBefore(trip.startTime));
    if (at >= 0) {
      _trips.insert(at, trip);
      return true;
    }
    if (!mayAppend) return false;
    _trips.add(trip);
    return true;
  }

  /// Advances the next page past [requested], never past the answer's
  /// `current_page`, which may be missing (read as 0) and would repeat the page
  /// forever. An empty page ends the list whatever the page count says.
  void _applyPagination(PaginatedTripSummary page, {required int requested}) {
    _hasMore =
        page.trips.isNotEmpty && requested < page.pagination.totalPages;
    if (_hasMore) _currentPage = requested + 1;
  }

  /// Appends [page] without rows already on screen (a quiet reload moves the
  /// page boundaries) or swiped away.
  void _appendPage(PaginatedTripSummary page, {required int requested}) {
    _appendRows(page);
    _applyPagination(page, requested: requested);
  }

  void _appendRows(PaginatedTripSummary page) {
    final shown = {for (final t in _trips) t.id, ..._deletedTripIds};
    _trips.addAll(page.trips.where((t) => !shown.contains(t.id)));
  }

  /// The next page, for the infinite scroll; the first is [_reloadList]'s. After
  /// deletes, re-reads as many earlier pages as rows moved up reach.
  Future<void> _fetchPaginatedTrips() async {
    if (_isLoading || _isLoadingMore || !_hasMore || _currentPage < 2) return;
    final epoch = _listEpoch;
    final vehicleId = _vehicleId;
    if (vehicleId == null) return;
    final page = _currentPage;
    final shift = _deletedSincePage;
    final back = (shift + _pageLimit - 1) ~/ _pageLimit;
    final first = page - back < 1 ? 1 : page - back;
    setState(() => _isLoadingMore = true);
    try {
      final results = await Future.wait([
        for (var p = first; p <= page; p++)
          _apiService.getTrips(vehicleId: vehicleId, page: p),
      ]);
      if (!mounted || epoch != _listEpoch) return;
      setState(() {
        // Rows that slid back go before the page's own. One never shown (a trip
        // that ended while the app was away) goes in the server's order, not at
        // the bottom.
        for (final earlier in results.take(results.length - 1)) {
          final shown = {for (final t in _trips) t.id, ..._deletedTripIds};
          for (final trip in earlier.trips.where((t) => !shown.contains(t.id))) {
            _insertInOrder(trip, mayAppend: true);
          }
        }
        _appendPage(results.last, requested: page);
        _deletedSincePage -= shift;
      });
    } catch (e) {
      appLog("Error fetching trips list: $e");
      if (mounted && epoch == _listEpoch) {
        setState(() => _loadMoreFailed = true);
      }
    } finally {
      if (mounted && epoch == _listEpoch) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  Future<bool> _confirmDeleteTrip(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return confirmDelete(context,
        title: l10n.trip_deleteConfirmTitle,
        message: l10n.trip_deleteConfirmMessage);
  }

  /// Deletes [trip], already swiped off the list at [index], between
  /// [previousId] and [nextId].
  Future<void> _deleteTrip(TripSummary trip, int index,
      {String? previousId, String? nextId}) async {
    final l10n = AppLocalizations.of(context)!;
    final vehicleId = _vehicleId;
    final epoch = _listEpoch;
    final danger = AppColors.of(context).danger;
    _deletedTripIds.add(trip.id);
    // A 409 (the trip is still running) is a plain failure here.
    final outcome = await deleteSwipedRow(
        'Trip ${trip.id}', () => _apiService.deleteTrip(tripId: trip.id),
        goneDetails: KartoApiService.tripGoneDetails);
    final deleted = outcome == SwipeDeleteOutcome.deleted;
    if (deleted) {
      // Every later row moved up by one. Counted even after a full load, whose
      // page may predate the delete: reading one page too many costs a request,
      // one too few loses a row.
      if (vehicleId == _vehicleId) _deletedSincePage++;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.trip_deleteSuccess)),
        );
      }
    } else {
      _deletedTripIds.remove(trip.id);
      if (mounted) {
        // Put the row back, once and only into the same vehicle's list. In the
        // same list it goes between its old neighbours (a fold-in moves
        // indexes), in a reloaded one by the server's order. A load still
        // running brings it itself.
        if (vehicleId == _vehicleId && !_trips.any((t) => t.id == trip.id)) {
          if (epoch == _listEpoch) {
            final next = _trips.indexWhere((t) => t.id == nextId);
            final previous = _trips.indexWhere((t) => t.id == previousId);
            final at = next >= 0
                ? next
                : previous >= 0
                    ? previous + 1
                    : (index > _trips.length ? _trips.length : index);
            setState(() => _trips.insert(at, trip));
          } else if (!_isLoading && _loadError == null) {
            setState(() => _insertInOrder(trip, mayAppend: !_hasMore));
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.trip_deleteError),
            backgroundColor: danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final settingsProvider = context.watch<AppSettingsProvider>();
    final DateFormat dateTimeFormat =
        DateFormat.yMMMEd(settingsProvider.localeCode).add_jm();
    final activeVehicleId =
        context.select<OvmsDataProvider, String?>((p) => p.activeVehicle?.id);
    if (activeVehicleId != _vehicleId) _onActiveVehicleChanged(activeVehicleId);
    _onVehicleOnChanged(context.watchMetric(topicVEOn) == true);

    Widget body;
    if (_isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_loadError != null) {
      // A failed load must not look like an empty list.
      body = ApiErrorView(error: _loadError, onRetry: _refresh);
    } else if (_trips.isEmpty && _stats == null && _currentTrip == null) {
      // A scroll view, since `RefreshIndicator` needs a scrollable to pull.
      body = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: withBottomSystemInset(context, const EdgeInsets.all(16.0)),
              child: Center(
                child: Text(l10n.tripList_noTrips, textAlign: TextAlign.center),
              ),
            ),
          ),
        ],
      );
    } else {
      if (_hasMore && !_isLoadingMore && !_loadMoreFailed) _scheduleFill();
      body = CustomScrollView(
        controller: _scrollController,
        slivers: [
          if (_currentTrip != null)
            SliverToBoxAdapter(
              child: CurrentTripCard(
                key: _currentTripKey,
                trip: _currentTrip!,
                onTap: () => _openTrip(l10n, _currentTrip!.id),
              ),
            ),
          if (_stats != null)
            SliverToBoxAdapter(
              child: TotalStatsCard(stats: _stats!.total),
            ),
          if (_stats != null)
            SliverToBoxAdapter(
              child: Card(
                key: _statsTabsKey,
                elevation: 0,
                color: Colors.transparent,
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: TabBar(
                  controller: _tabController,
                  indicatorColor: AppColors.accentPrimary,
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelColor: AppColors.accentPrimary,
                  unselectedLabelColor: AppColors.textTertiary,
                  tabs: [
                    Tab(text: l10n.trip_daily),
                    Tab(text: l10n.trip_weekly),
                    Tab(text: l10n.trip_monthly)
                  ],
                  onTap: (index) {
                    setState(() {
                      _selectedTabIndex = index;
                    });
                  },
                ),
              ),
            ),
          if (_stats != null)
            SliverToBoxAdapter(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: StatsBarChart(
                  key: ValueKey<int>(_selectedTabIndex),
                  stats: _getStatsForTab(
                    _selectedTabIndex,
                    useDateCorrectMode:
                        settingsProvider.useDateCorrectStatisticsBars,
                  ),
                  period: _selectedTabIndex == 0
                      ? ChartPeriod.daily
                      : (_selectedTabIndex == 1
                          ? ChartPeriod.weekly
                          : ChartPeriod.monthly),
                ),
              ),
            ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final trip = _trips[index];
                final distanceStr = settingsProvider.formatTripDistance(l10n,
                        km: trip.distanceKm, miles: trip.distanceMiles) ??
                    '';

                return Dismissible(
                  key: ValueKey(trip.id),
                  direction: DismissDirection.endToStart,
                  confirmDismiss: (_) => _confirmDeleteTrip(context),
                  onDismissed: (_) {
                    // By id: the row's index may be outdated.
                    final at = _trips.indexWhere((t) => t.id == trip.id);
                    if (at < 0) return;
                    final previousId = at > 0 ? _trips[at - 1].id : null;
                    final nextId =
                        at + 1 < _trips.length ? _trips[at + 1].id : null;
                    setState(() => _trips.removeAt(at));
                    _deleteTrip(trip, at,
                        previousId: previousId, nextId: nextId);
                  },
                  background: const DeleteSwipeBackground(),
                  child: Card(
                    key: index == 0 ? _firstTripKey : null,
                    clipBehavior: Clip.antiAlias,
                    margin: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    child: Semantics(
                      button: true,
                      child: InkWell(
                      onTap: () => _openTrip(l10n, trip.id),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 250,
                            width: double.infinity,
                            child: TripMapPreview(
                              path: trip.previewPathFor(
                                  light: theme.brightness == Brightness.light),
                              auth: _imageAuth,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dateTimeFormat
                                      .format(trip.startTime.toLocal()),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    if (distanceStr.isNotEmpty)
                                      _InfoChip(
                                          icon: Icons.social_distance_outlined,
                                          label: distanceStr),
                                    if (trip.durationSeconds != null)
                                      _InfoChip(
                                          icon: Icons.timer_outlined,
                                          label: formatters.formatDurationHHMMSS(
                                              trip.durationSeconds!)),
                                    if (trip.socUsed != null)
                                      _InfoChip(
                                          icon: Icons
                                              .battery_charging_full_outlined,
                                          label:
                                              '${trip.socUsed!.toStringAsFixed(1)}% SoC'),
                                    if (trip.energyUsedKwh != null)
                                      _InfoChip(
                                          icon: Icons.bolt_outlined,
                                          label:
                                              '${trip.energyUsedKwh!.toStringAsFixed(1)} kWh'),
                                  ],
                                ),
                              ],
                            ),
                          )
                        ],
                      ),
                    ),
                  ),
                  ),
                );
              },
              childCount: _trips.length,
              // Keeps each row's element when another is inserted above it, and
              // with it a swipe under way or its confirm dialog.
              findChildIndexCallback: (key) {
                if (key is! ValueKey<String>) return null;
                final at = _trips.indexWhere((e) => e.id == key.value);
                return at < 0 ? null : at;
              },
            ),
          ),
          if (_isLoadingMore)
            const SliverToBoxAdapter(
              child: Center(
                child: Padding(
                    padding: EdgeInsets.all(8.0),
                    child: CircularProgressIndicator()),
              ),
            )
          else if (_loadMoreFailed)
            SliverToBoxAdapter(
              child: LoadMoreFailedRow(onRetry: _retryLoadMore),
            ),
          // A sliver list takes no ambient padding, so add the navigation bar.
          bottomSystemInsetSliver(context, base: 8),
        ],
      );
    }

    final bodyWithRefresh = RefreshIndicator(
      onRefresh: _refresh,
      child: body,
    );

    final content = widget.isTabletView
        ? bodyWithRefresh
        : Scaffold(
            appBar: AppBar(
              title: Text(l10n.tripList_title,
                  style: theme.appBarTheme.titleTextStyle),
            ),
            body: bodyWithRefresh,
          );

    // Always a child of this stack, with or without a hint: moving it would
    // rebuild the list and lose its scroll position.
    final hintSteps = _hintSteps(l10n);
    return Stack(
      fit: StackFit.expand,
      children: [
        content,
        if (hintSteps.isNotEmpty)
          FeatureHintOverlay(
            steps: hintSteps,
            onDismissed: () => setState(() {
              _showHint = false;
              _showCurrentTripHint = false;
            }),
          ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.textTertiary),
        const SizedBox(width: 4),
        Text(label,
            style:
                TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      ],
    );
  }
}

/// The trip in progress, above the completed ones: figures so far, no preview
/// (rendered when the trip ends) and no swipe to delete (the server refuses).
class CurrentTripCard extends StatelessWidget {
  final CurrentTrip trip;
  final VoidCallback onTap;

  const CurrentTripCard({super.key, required this.trip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final settings = context.watch<AppSettingsProvider>();
    final timeFormat = DateFormat.Hm(settings.localeCode);
    final dateFormat = DateFormat.yMMMEd(settings.localeCode);
    final ending = trip.phase == CurrentTripPhase.ending;
    final badgeColor = ending ? AppColors.warning : AppColors.success;

    final distance = settings.formatTripDistance(l10n,
        km: trip.distanceKm, miles: trip.distanceMiles);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: badgeColor.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      ending ? l10n.trip_ending : l10n.trip_inProgress,
                      style: theme.textTheme.labelSmall?.copyWith(
                          color: badgeColor, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.trip_since(
                          timeFormat.format(trip.startTime.toLocal())),
                      style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(Icons.chevron_right, color: AppColors.textTertiary),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                trip.lastPointTime != null
                    ? l10n.trip_lastPosition(
                        timeFormat.format(trip.lastPointTime!.toLocal()))
                    : dateFormat.format(trip.startTime.toLocal()),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  if (distance != null)
                    _InfoChip(
                        icon: Icons.social_distance_outlined, label: distance),
                  if (trip.durationSeconds != null)
                    _InfoChip(
                        icon: Icons.timer_outlined,
                        label: formatters
                            .formatDurationHHMMSS(trip.durationSeconds!)),
                  if (trip.socUsed != null)
                    _InfoChip(
                        icon: Icons.battery_charging_full_outlined,
                        label: '${trip.socUsed!.toStringAsFixed(1)}% SoC'),
                  if (trip.energyUsedKwh != null)
                    _InfoChip(
                        icon: Icons.bolt_outlined,
                        label: '${trip.energyUsedKwh!.toStringAsFixed(1)} kWh'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
