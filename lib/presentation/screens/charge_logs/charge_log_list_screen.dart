import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:ovms_connect/core/api/charge_log_api_service.dart';
import 'package:ovms_connect/core/models/charge_log_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/charge_logs/charge_log_detail_screen.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';
import 'package:ovms_connect/presentation/widgets/paged_list.dart';
import 'package:ovms_connect/presentation/widgets/charge_stats_widgets.dart';
import 'package:ovms_connect/presentation/widgets/delete_swipe.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';

class ChargeLogListScreen extends StatefulWidget {
  final bool isTabletView;
  final Function(Widget screen, String title)? onFeatureSelected;

  /// Injected by tests, built here otherwise. An injected one is not disposed
  /// with the screen.
  final ChargeLogApiService? apiService;

  const ChargeLogListScreen({
    super.key,
    this.isTabletView = false,
    this.onFeatureSelected,
    @visibleForTesting this.apiService,
  });

  @override
  State<ChargeLogListScreen> createState() => _ChargeLogListScreenState();
}

class _ChargeLogListScreenState extends State<ChargeLogListScreen>
    with TickerProviderStateMixin {
  late final ChargeLogApiService _apiService =
      widget.apiService ?? ChargeLogApiService();
  final List<ChargeSummary> _charges = [];
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;

  /// The last read of a next page failed. Scrolling does not retry; the row
  /// under the list does ([LoadMoreFailedRow]).
  bool _loadMoreFailed = false;
  bool _fillScheduled = false;
  int _currentPage = 1;

  /// Advances whenever the list is emptied and read again. A page, or a row put
  /// back by a failed delete, only lands in the list it was taken from.
  int _listEpoch = 0;

  /// Deletes that succeeded since the next page was computed, and the page
  /// size. Each delete moves later rows up by one, so the next read also goes
  /// back as many pages as that covers, or rows would be skipped.
  int _deletedSincePage = 0;
  int _pageLimit = 10;

  /// Charges swiped away, their delete pending or done. Every arriving page
  /// leaves them out, since a read may predate the delete. A failed delete
  /// removes its id.
  final Set<String> _deletedChargeIds = {};

  /// The vehicle everything on screen belongs to. On a tablet the active
  /// vehicle can change while this list is open.
  String? _vehicleId;

  /// Failure of the last load, null on success. Kept as the thrown object so
  /// the view can tell an expired key from an unreachable server.
  Object? _loadError;

  ChargeStatistics? _stats;
  late TabController _tabController;
  int _selectedTabIndex = 0;

  /// Whether the one-off hint (swipe to delete) is up. Decided after the first
  /// load, and only with a deletable row; otherwise the hint is not spent.
  bool _showHint = false;
  final GlobalKey _firstChargeKey = GlobalKey();

  List<MonthlyChargeStats> _getMonthlyStatsForChart(
      {required bool useDateCorrectMode}) {
    if (_stats == null) return [];
    final List<MonthlyChargeStats> monthly = _stats!.monthly;
    if (!useDateCorrectMode || monthly.isEmpty) {
      return monthly;
    }

    final List<MonthlyChargeStats> sorted = [...monthly]
      ..sort((a, b) => a.period.compareTo(b.period));
    final int count = sorted.length;
    final DateTime end =
        DateTime(sorted.last.period.year, sorted.last.period.month);
    final Map<DateTime, MonthlyChargeStats> byPeriod = {
      for (final stat in sorted)
        DateTime(stat.period.year, stat.period.month): stat
    };

    return List.generate(count, (index) {
      final DateTime period = _addMonths(end, -(count - 1 - index));
      return byPeriod[period] ??
          MonthlyChargeStats(
            period: period,
            totalCharges: 0,
            totalEnergyKwh: 0,
          );
    });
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
    _tabController = TabController(length: 1, vsync: this);
    _vehicleId = context.read<OvmsDataProvider>().activeVehicle?.id;
    _initialize();
    _scrollController.addListener(_onScroll);
  }

  /// Asks for the next page well before the end ([nearPagedListEnd]), so
  /// scrolling does not stop under a spinner.
  void _onScroll() {
    if (_loadMoreFailed || !_scrollController.hasClients) return;
    if (nearPagedListEnd(_scrollController.position)) _fetchPaginatedCharges();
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
    _fetchPaginatedCharges();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _tabController.dispose();
    if (widget.apiService == null) _apiService.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    await _refresh();
    await _maybeShowHint();
  }

  /// Recorded as seen when shown, not when dismissed, so killing the app under
  /// the hint does not bring it back. The overlay scrolls the first row into
  /// view itself.
  Future<void> _maybeShowHint() async {
    if (!mounted || !_charges.any(_deletable)) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || !_charges.any(_deletable)) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.chargeLogSwipe)) return;
    setState(() => _showHint = true);
    await FeatureHintStore.markSeen(prefs, FeatureHint.chargeLogSwipe);
  }

  /// The active vehicle changed. Drops everything shown in the build that
  /// noticed, so no frame shows the old car's charges, and reads again after
  /// it. The epoch drops loads still out for the previous car.
  void _onActiveVehicleChanged(String? vehicleId) {
    _vehicleId = vehicleId;
    _listEpoch++;
    _deletedSincePage = 0;
    _charges.clear();
    _stats = null;
    _currentPage = 1;
    _hasMore = true;
    _isLoadingMore = false;
    _loadMoreFailed = false;
    _loadError = null;
    _isLoading = true;
    _showHint = false;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _vehicleId != vehicleId) return;
      await _refresh();
      if (_vehicleId == vehicleId) await _maybeShowHint();
    });
  }

  List<FeatureHintStep> _hintSteps(AppLocalizations l10n) => [
        FeatureHintStep(
          target: _firstChargeKey,
          title: l10n.chargeLog_title,
          text: l10n.chargeLogHint_swipe,
        ),
      ];

  /// Loads the first page and the statistics. A later page still out is dropped
  /// when it lands ([_listEpoch]); only the newest refresh writes.
  Future<void> _refresh() async {
    if (!mounted) return;
    final epoch = ++_listEpoch;
    setState(() {
      _isLoading = true;
      _isLoadingMore = false;
      _loadMoreFailed = false;
      _deletedSincePage = 0;
      _charges.clear();
      _stats = null;
      _currentPage = 1;
      _hasMore = true;
      _loadError = null;
    });
    final vehicleId = _vehicleId;
    ChargeStatistics? stats;
    PaginatedChargeSummary? page;
    Object? error;
    if (vehicleId == null) {
      error = Exception("No active vehicle selected");
    } else {
      await Future.wait([
        () async {
          try {
            stats = await _apiService.getChargeStatistics(vehicleId: vehicleId);
          } catch (e) {
            appLog("Error fetching charge stats: $e");
          }
        }(),
        () async {
          try {
            page = await _apiService.getCharges(vehicleId: vehicleId, page: 1);
          } catch (e) {
            appLog("Error fetching charges list: $e");
            error = e;
          }
        }(),
      ]);
    }
    if (!mounted || epoch != _listEpoch) return;
    setState(() {
      _isLoading = false;
      _stats = stats;
      final first = page;
      if (first == null) {
        _loadError = error;
        return;
      }
      _appendPage(first, requested: 1);
    });
  }

  /// Appends [page], asked for as [requested], without rows already shown (a
  /// new session shifts the page boundaries) or swiped away. The next page is
  /// [requested] + 1, never `current_page` + 1: an answer may omit it (read as
  /// 0), and the same page would be read forever.
  void _appendPage(PaginatedChargeSummary page, {required int requested}) {
    final shown = {for (final c in _charges) c.id, ..._deletedChargeIds};
    _charges.addAll(page.charges.where((c) => shown.add(c.id)));
    if (page.pagination.limit > 0) _pageLimit = page.pagination.limit;
    _hasMore =
        page.charges.isNotEmpty && requested < page.pagination.totalPages;
    if (_hasMore) _currentPage = requested + 1;
  }

  /// Inserts [charge] in the server's order (newest start first), below rows
  /// with the same start. Past the last row only when [mayAppend]: with more
  /// pages to come, an older row arrives with its own page.
  void _insertInOrder(ChargeSummary charge, {required bool mayAppend}) {
    final at =
        _charges.indexWhere((c) => c.startTime.isBefore(charge.startTime));
    if (at >= 0) {
      _charges.insert(at, charge);
    } else if (mayAppend) {
      _charges.add(charge);
    }
  }

  /// The next page, for the infinite scroll; the first is [_refresh]'s. After
  /// deletes, re-reads as many earlier pages as rows moved up reach.
  Future<void> _fetchPaginatedCharges() async {
    if (_isLoading || _isLoadingMore || !_hasMore || _currentPage < 2) return;
    final vehicleId = _vehicleId;
    if (vehicleId == null) return;
    final epoch = _listEpoch;
    final page = _currentPage;
    final shift = _deletedSincePage;
    final back = (shift + _pageLimit - 1) ~/ _pageLimit;
    final first = page - back < 1 ? 1 : page - back;
    setState(() => _isLoadingMore = true);
    try {
      final results = await Future.wait([
        for (var p = first; p <= page; p++)
          _apiService.getCharges(vehicleId: vehicleId, page: p),
      ]);
      if (!mounted || epoch != _listEpoch) return;
      setState(() {
        // Rows that slid onto earlier pages go where the server's order puts
        // them, before this page's own.
        for (final earlier in results.take(results.length - 1)) {
          final shown = {for (final c in _charges) c.id, ..._deletedChargeIds};
          for (final charge
              in earlier.charges.where((c) => !shown.contains(c.id))) {
            _insertInOrder(charge, mayAppend: true);
          }
        }
        _appendPage(results.last, requested: page);
        _deletedSincePage -= shift;
      });
    } catch (e) {
      appLog("Error fetching charges list: $e");
      if (mounted && epoch == _listEpoch) {
        setState(() => _loadMoreFailed = true);
      }
    } finally {
      if (mounted && epoch == _listEpoch) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  /// Reads [charge], which was being recorded, again from the first page. If
  /// that page should hold it and does not, the logger discarded it as too
  /// short: the row is removed and counted as a delete, since later rows moved
  /// up by one.
  Future<void> _rereadCharge(ChargeSummary charge) async {
    final vehicleId = _vehicleId;
    if (vehicleId == null || !mounted) return;
    final epoch = _listEpoch;
    final PaginatedChargeSummary page;
    try {
      page = await _apiService.getCharges(vehicleId: vehicleId, page: 1);
    } catch (e) {
      appLog("Error re-reading charge ${charge.id}: $e");
      return;
    }
    if (!mounted || epoch != _listEpoch) return;
    final at = _charges.indexWhere((c) => c.id == charge.id);
    if (at < 0) return;
    final fresh = page.charges.where((c) => c.id == charge.id).firstOrNull;
    if (fresh != null) {
      setState(() => _charges[at] = fresh);
      return;
    }
    // Same rule as the timeline: a short page that says it is the only one.
    final wholeList = page.charges.length < _pageLimit &&
        page.pagination.totalPages <= 1;
    final gone = wholeList ||
        (page.charges.isNotEmpty &&
            charge.startTime.isAfter(page.charges.last.startTime));
    if (!gone) return;
    setState(() {
      _charges.removeAt(at);
      _deletedSincePage++;
    });
  }

  /// A session being recorded cannot be deleted: the server would drop the rest
  /// of it.
  static bool _deletable(ChargeSummary charge) => !charge.inProgress;

  Future<bool> _confirmDeleteCharge(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return confirmDelete(context,
        title: l10n.chargeLog_deleteConfirmTitle,
        message: l10n.chargeLog_deleteConfirmMessage);
  }

  /// Deletes [charge], already swiped off the list at [index], between
  /// [previousId] and [nextId].
  Future<void> _deleteCharge(ChargeSummary charge, int index,
      {String? previousId, String? nextId}) async {
    final l10n = AppLocalizations.of(context)!;
    final danger = AppColors.of(context).danger;
    final epoch = _listEpoch;
    final vehicleId = _vehicleId;
    _deletedChargeIds.add(charge.id);
    final outcome = await deleteSwipedRow('Charge session ${charge.id}',
        () => _apiService.deleteCharge(chargeId: charge.id),
        goneDetails: ChargeLogApiService.chargeGoneDetails);
    final recording = outcome == SwipeDeleteOutcome.recording;
    if (outcome == SwipeDeleteOutcome.deleted) {
      // Every later row moved up by one. Counted even after a refresh, whose
      // page may predate the delete: reading one page too many costs a request,
      // one too few loses a row. Not for another car's list.
      if (vehicleId == _vehicleId) _deletedSincePage++;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.chargeLog_deleteSuccess)),
        );
      }
      return;
    }
    _deletedChargeIds.remove(charge.id);
    if (!mounted) return;
    // Put the row back, unless a refresh already brought it (two rows under one
    // key) or the vehicle changed. In the same list it goes between its old
    // neighbours, in a re-read one by the server's order. A refresh still
    // loading brings it itself.
    if (vehicleId == _vehicleId && !_charges.any((c) => c.id == charge.id)) {
      if (epoch == _listEpoch) {
        final next = _charges.indexWhere((c) => c.id == nextId);
        final previous = _charges.indexWhere((c) => c.id == previousId);
        final at = next >= 0
            ? next
            : previous >= 0
                ? previous + 1
                : (index > _charges.length ? _charges.length : index);
        setState(() => _charges.insert(at, charge));
      } else if (!_isLoading && _loadError == null) {
        setState(() => _insertInOrder(charge, mayAppend: !_hasMore));
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(recording
            ? l10n.chargeLog_deleteRecording
            : l10n.chargeLog_deleteError),
        backgroundColor: danger,
      ),
    );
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
    // The hint needs a row the swipe works on.
    final firstDeletable = _charges.indexWhere(_deletable);

    Widget body;
    if (_isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_loadError != null) {
      // A failed load must not look like an empty list.
      body = ApiErrorView(error: _loadError, onRetry: _refresh);
    } else if (_charges.isEmpty && _stats == null) {
      // A scroll view, since `RefreshIndicator` needs a scrollable to pull.
      body = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: withBottomSystemInset(context, const EdgeInsets.all(16.0)),
              child: Center(
                child: Text(l10n.chargeLog_noData, textAlign: TextAlign.center),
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
          if (_stats != null)
            SliverToBoxAdapter(
              child: TotalChargeStatsCard(stats: _stats!.total),
            ),
          if (_stats != null)
            SliverToBoxAdapter(
              child: Card(
                elevation: 0,
                color: Colors.transparent,
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: TabBar(
                  controller: _tabController,
                  indicatorColor: AppColors.accentPrimary,
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelColor: AppColors.accentPrimary,
                  unselectedLabelColor: AppColors.textTertiary,
                  tabs: [Tab(text: l10n.trip_monthly)],
                  onTap: (index) => setState(() => _selectedTabIndex = index),
                ),
              ),
            ),
          if (_stats != null)
            SliverToBoxAdapter(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: ChargeStatsBarChart(
                  key: ValueKey<int>(_selectedTabIndex),
                  stats: _getMonthlyStatsForChart(
                    useDateCorrectMode:
                        settingsProvider.useDateCorrectStatisticsBars,
                  ),
                ),
              ),
            ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final charge = _charges[index];
                return Dismissible(
                  key: ValueKey(charge.id),
                  direction: _deletable(charge)
                      ? DismissDirection.endToStart
                      : DismissDirection.none,
                  confirmDismiss: (_) => _confirmDeleteCharge(context),
                  onDismissed: (_) {
                    // By id: the row's index may be outdated.
                    final at = _charges.indexWhere((c) => c.id == charge.id);
                    if (at < 0) return;
                    final previousId = at > 0 ? _charges[at - 1].id : null;
                    final nextId =
                        at + 1 < _charges.length ? _charges[at + 1].id : null;
                    setState(() => _charges.removeAt(at));
                    _deleteCharge(charge, at,
                        previousId: previousId, nextId: nextId);
                  },
                  background: const DeleteSwipeBackground(),
                  child: Card(
                    key: index == firstDeletable ? _firstChargeKey : null,
                    clipBehavior: Clip.antiAlias,
                    margin:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Semantics(
                      button: true,
                      child: InkWell(
                      onTap: () {
                      final chargeDetailScreen = ChargeLogDetailScreen(
                        chargeId: charge.id,
                        showAppBar: !widget.isTabletView,
                        onBackPressed: () {
                          if (widget.onFeatureSelected != null) {
                            widget.onFeatureSelected!(
                              ChargeLogListScreen(
                                  isTabletView: true,
                                  onFeatureSelected: widget.onFeatureSelected,
                                  apiService: widget.apiService),
                              l10n.chargeLog_title,
                            );
                          }
                        },
                      );
                      if (widget.onFeatureSelected != null) {
                        widget.onFeatureSelected!(
                            chargeDetailScreen, l10n.chargeLog_detailTitle);
                      } else {
                        final recording = charge.inProgress;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => chargeDetailScreen),
                        ).then((_) {
                          // It may have ended while its detail was open; without
                          // this the row stays "in progress" and unswipeable.
                          if (recording) _rereadCharge(charge);
                        });
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dateTimeFormat.format(charge.startTime.toLocal()),
                            style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _InfoChip(
                                  icon: Icons.local_gas_station_outlined,
                                  label: charge.energyAddedKwh != null
                                      ? '${settingsProvider.formatNumber(charge.energyAddedKwh!, precision: 2)} kWh'
                                      : '-.-- kWh'),
                              _InfoChip(
                                  icon: Icons.timer_outlined,
                                  // An open session nobody records any more has
                                  // no end.
                                  label: charge.durationSeconds != null
                                      ? formatters.formatDurationHHMMSS(
                                          charge.durationSeconds!)
                                      : charge.inProgress
                                          ? l10n.trip_inProgress
                                          : '–'),
                              _InfoChip(
                                  icon: Icons.battery_charging_full_outlined,
                                  // An unrecorded start is a bare dash, not 0 %
                                  // or "–%".
                                  label: l10n.metric_valueRange(
                                      charge.startSoc != null
                                          ? '${settingsProvider.formatNumber(charge.startSoc!, precision: 1)}%'
                                          : '–',
                                      charge.endSoc != null
                                          ? '${settingsProvider.formatNumber(charge.endSoc!, precision: 1)}%'
                                          : '...')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                ),
              );
            },
              childCount: _charges.length,
              // Keeps each row's element when another is inserted above it, and
              // with it a swipe under way or its confirm dialog.
              findChildIndexCallback: (key) {
                if (key is! ValueKey<String>) return null;
                final at = _charges.indexWhere((e) => e.id == key.value);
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
              title: Text(l10n.chargeLog_title,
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
        if (_showHint)
          FeatureHintOverlay(
            steps: _hintSteps(l10n),
            onDismissed: () => setState(() => _showHint = false),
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
