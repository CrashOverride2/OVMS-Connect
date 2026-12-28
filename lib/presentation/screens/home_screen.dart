import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/release_notes.dart';
import 'package:ovms_connect/presentation/screens/dashboard_screen.dart';
import 'package:ovms_connect/presentation/screens/welcome_screen.dart';
import 'package:ovms_connect/presentation/screens/whats_new_screen.dart';
import 'package:ovms_connect/presentation/screens/vehicle_management_screen.dart';
import 'package:ovms_connect/presentation/screens/map_screen.dart';
import 'package:ovms_connect/presentation/screens/remote_features_screen.dart';
import 'package:ovms_connect/presentation/screens/more_views.dart';
import 'package:ovms_connect/presentation/screens/vehicle_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/vehicle_detail_screen.dart'
    show VehicleDetailScreenController;
import 'package:ovms_connect/presentation/widgets/connection_status_widget.dart';
import 'package:ovms_connect/presentation/widgets/direct_connection_sheet.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:ovms_connect/presentation/widgets/notification_bell_icon.dart';
import 'package:ovms_connect/presentation/widgets/tab_swipe_detector.dart';
import 'package:ovms_connect/presentation/widgets/tab_visibility.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_swipe_title.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/presentation/screens/settings_screen.dart';
import 'package:ovms_connect/presentation/screens/trips/trip_list_screen.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// The `open` parameter of a tapped home screen widget's `ovms://vehicle`
  /// link, until a shell on screen takes it. A notifier, because on a cold start
  /// the link is handled before any shell exists.
  static final ValueNotifier<String?> widgetTapTarget = ValueNotifier(null);

  /// Brings the shell to the top of [navigator]: pops back to it when screens lie
  /// above it, and pushes a fresh one only when the stack holds none, so the
  /// tabs keep their state.
  ///
  /// The shell is the route named `/home`, or the initial route `/`, which is the
  /// shell whenever a server is configured.
  static void bringToFront(NavigatorState navigator) {
    bool isShell(Route<dynamic> route) =>
        route.settings.name == '/home' || route.settings.name == '/';
    Route<dynamic>? top;
    navigator.popUntil((route) {
      top = route;
      return isShell(route) || route.isFirst;
    });
    if (top != null && isShell(top!)) return;
    navigator.pushNamedAndRemoveUntil('/home', (route) => false);
  }

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = 0;

  /// The selected tab's horizontal offset as a fraction of the width: negative to
  /// the left (the next tab showing), positive to the right. Phone layout only. A
  /// drag over the tab body moves it and letting go runs it back to 0; a tap on
  /// the bar never does.
  late final AnimationController _swipeSlide =
      AnimationController(vsync: this, lowerBound: -1, upperBound: 1, value: 0);

  /// The tab showing beside the selected one while [_swipeSlide] is off 0: the
  /// one being dragged in, or the one sliding out after the switch.
  int? _peekIndex;

  /// A swiped-to tab's hint waits for the slide to end, since its targets are
  /// still moving.
  bool _hintOwedAfterSlide = false;

  static const Duration _swipeSettleDuration = Duration(milliseconds: 260);
  bool _isConnecting = false;
  StreamSubscription? _newNotificationSubscription;
  final VehicleDetailScreenController _vehicleDetailController =
      VehicleDetailScreenController();
  late final List<Widget> _phoneWidgetOptions;

  /// Tabs opened at least once.
  ///
  /// [IndexedStack] builds every child, not just the painted one, so an unopened
  /// tab stays out of the tree (the map would otherwise load tiles during app
  /// launch). Once selected, or for the map after [_mapWarmUp], a tab stays
  /// mounted and keeps its state.
  final Set<int> _visitedTabs = {0};

  /// The map destination.
  static const int _mapTabIndex = 2;

  /// Mounts the map tab hidden, [_mapWarmUpDelay] after the connection was made.
  ///
  /// Without it the vehicle trail would only begin at the first tap on the map.
  /// The delay lets the retained metrics land and be drawn first. The hidden tab
  /// does not rebuild; the map controller's own listener keeps the trail.
  /// Cancelled by [dispose], skipped when the tab was already opened.
  Timer? _mapWarmUp;
  static const Duration _mapWarmUpDelay = Duration(seconds: 5);

  /// The tablet layout's tab screens, mounted in an [IndexedStack] like the
  /// phone's. Rebuilding a tab on every rail tap would lose its state, and with
  /// the map's `MapFeatureController` a running vehicle follow.
  late final List<Widget> _tabletWidgetOptions;

  /// A screen opened *into* the tablet detail pane, or null while the tab owns
  /// the pane itself. Cleared on every tab switch.
  Widget? _tabletDetailScreen;
  String? _tabletDetailTitle;

  /// Whether the tablet navigation rail is shown (icons with labels) or gone,
  /// which gives the panes the full width. When hidden, the menu button in the
  /// floating chrome brings it back. Persisted.
  bool _railVisible = true;
  static const String _prefsKeyRailVisible = 'tablet_nav_rail_visible';

  /// Set while the rail is off screen because the settings are open, not because
  /// the user hid it.
  ///
  /// The settings need the rail's width for their two panes. The rail comes back
  /// on leaving them, unless the user toggled it meanwhile, which clears this.
  bool _railAutoHidden = false;

  /// The settings destination.
  static const int _settingsTabIndex = 4;

  /// Rail destinations from here on are lists in a narrow master pane that open
  /// their pages beside it; 0-2 fill the whole pane.
  static const int _firstMasterTabIndex = 3;

  /// Width of that master pane for the width [available] to both panes: a share
  /// with a floor for legibility and a ceiling of 380 dp. A constant 380 dp would
  /// leave the detail pane too narrow on an 11" tablet in portrait.
  static double _tabletMasterWidth(double available) {
    final double share = (available * 0.38).clamp(260.0, 380.0);
    // Never more than 45 %: on a small tablet the floor alone would squeeze the
    // detail pane.
    final double half = available * 0.45;
    return share > half ? half : share;
  }

  /// Height the floating chrome row reserves where the content below it is a
  /// list rather than a centred composition.
  static const double _tabletChromeHeight = 52.0;

  /// Gap between the floating chrome and the edges of the content area.
  static const double _tabletChromeMargin = 4.0;

  /// Width of the rail while it is shown.
  static const double _railWidth = 112.0;

  /// The one-off hints of each tab, by tab index. Hosted here, because most
  /// point at this shell's chrome, which an overlay inside a tab cannot reach.
  /// Tabs hand their own targets up through the keys below.
  ///
  /// A tab's first hint is the tab itself; later ones announce additions. An
  /// install that has seen the first is shown only the new ones, a fresh install
  /// all of them in one overlay.
  static const List<List<FeatureHint>> _tabHints = [
    [
      FeatureHint.homeOverview,
      FeatureHint.dashboardGrid,
      FeatureHint.vehicleTitleSwipe,
      FeatureHint.pullToRefresh,
      FeatureHint.tabSwipe,
    ],
    [FeatureHint.homeVehicle, FeatureHint.directConnectLine],
    [FeatureHint.homeMap],
    [FeatureHint.homeMore, FeatureHint.timelineEntry],
    [FeatureHint.homeSettings],
  ];

  /// The hints on screen, empty for none. Decided in [_maybeShowTabHint]: for the
  /// overview once the shell is staying (a first run leaves for the welcome
  /// flow), for the other tabs on each tap until the store says seen.
  List<FeatureHint> _activeHints = const [];
  SharedPreferences? _prefs;

  /// Set while the tour runs: each tab's hints are followed by the next tab's,
  /// settings last, and the tour ends on the overview. See [_maybeOfferTour].
  bool _touring = false;

  /// Targets in this shell's chrome, shared by the two layouts, of which only one
  /// is ever built.
  final GlobalKey _bellKey = GlobalKey();
  final GlobalKey _vehicleSwitcherKey = GlobalKey();
  final GlobalKey _vehicleTitleKey = GlobalKey();
  final GlobalKey _editLayoutKey = GlobalKey();
  final GlobalKey _directConnectKey = GlobalKey();

  /// The connection line: the pull-to-refresh step points at it, since the
  /// gesture has no control of its own.
  final GlobalKey _connectionLineKey = GlobalKey();

  /// The phone's bottom bar: target of the tab swipe's step, and the test for
  /// whether that swipe exists, since the tablet builds no bar.
  final GlobalKey _bottomBarKey = GlobalKey();

  /// Targets inside the tabs, handed down at construction. Shared by the phone
  /// and tablet lists, of which a device mounts only one.
  final GlobalKey _dashboardActionBarKey = GlobalKey();
  final GlobalKey _vehicleStageKey = GlobalKey();
  final GlobalKey _mapButtonsKey = GlobalKey();
  final GlobalKey _featureSearchKey = GlobalKey();
  final GlobalKey _timelineEntryKey = GlobalKey();
  final GlobalKey _settingsSearchKey = GlobalKey();

  bool get _isMasterTab => _selectedIndex >= _firstMasterTabIndex;

  @override
  void initState() {
    super.initState();
    _phoneWidgetOptions = <Widget>[
      DashboardScreen(hintActionBarKey: _dashboardActionBarKey),
      VehicleInfoScreen(
          controller: _vehicleDetailController, hintStageKey: _vehicleStageKey),
      _MapTab(hintButtonsKey: _mapButtonsKey),
      RemoteFeaturesScreen(
          hintSearchKey: _featureSearchKey,
          hintTimelineKey: _timelineEntryKey),
      SettingsScreen(hintSearchKey: _settingsSearchKey),
    ];
    // The same screens wired for the master/detail shell. Separate instances only
    // because the constructor arguments differ; just one list is ever mounted.
    _tabletWidgetOptions = <Widget>[
      DashboardScreen(hintActionBarKey: _dashboardActionBarKey),
      VehicleInfoScreen(
          controller: _vehicleDetailController, hintStageKey: _vehicleStageKey),
      _MapTab(
          onFeatureSelected: _onMapDetailSelected,
          hintButtonsKey: _mapButtonsKey),
      RemoteFeaturesScreen(
          isTabletView: true,
          onFeatureSelected: onTabletDetailSelected,
          hintSearchKey: _featureSearchKey,
          hintTimelineKey: _timelineEntryKey),
      SettingsScreen(
          isTabletView: true,
          onSettingSelected: onTabletDetailSelected,
          hintSearchKey: _settingsSearchKey),
    ];
    _restoreRailState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initializeScreen();
      }
    });
    HomeScreen.widgetTapTarget.addListener(_takeWidgetTapTarget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeWidgetTapTarget());
  }

  @override
  void dispose() {
    HomeScreen.widgetTapTarget.removeListener(_takeWidgetTapTarget);
    _mapWarmUp?.cancel();
    _swipeSlide.dispose();
    _vehicleDetailController.dispose();
    _newNotificationSubscription?.cancel();
    super.dispose();
  }

  /// The tabs a widget's tap may open, by the id its settings store.
  static const Map<String, int> _widgetTabTargets = {
    'overview': 0,
    'vehicle': 1,
    'map': _mapTabIndex,
  };

  /// The "More" views a widget's tap may open, by the same ids; only where the
  /// menu offers them.
  static const Map<String, String> _widgetViewTargets = {
    'charging': 'view_charging',
    'battery': 'view_hv_battery',
    'climate': 'view_climate_scheduler',
    'trips': 'view_trips',
    'charge_logs': 'view_charge_logs',
  };

  /// Opens what [HomeScreen.widgetTapTarget] names. Only a shell whose route is
  /// on top takes it, since a replaced shell can still be mounted and listening.
  void _takeWidgetTapTarget() {
    final target = HomeScreen.widgetTapTarget.value;
    if (target == null || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    HomeScreen.widgetTapTarget.value = null;

    final viewId = _widgetViewTargets[target];
    if (viewId != null) {
      final view = moreViewById(viewId);
      if (view != null && view.isAvailable(context.read<OvmsDataProvider>())) {
        _onItemTapped(0);
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => view.builder(false, null)));
        return;
      }
      // A view this server or vehicle lacks: stay on the overview.
      appLog('HomeScreen: Widget target $target is not available here');
    }
    final tab = _widgetTabTargets[target] ?? 0;
    if (tab != _selectedIndex) _onItemTapped(tab);
  }

  void _initializeScreen() {
    _initialCheckAndConnect();
    final ovmsProvider = Provider.of<OvmsDataProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;

    _newNotificationSubscription =
        ovmsProvider.newNotificationStream.listen((notification) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.surfaceInput,
            content: Text(
                "${notification.type.toUpperCase()}: ${notification.message}",
                style: TextStyle(color: AppColors.textPrimary)),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: l10n.homeScreen_snackbar_newNotification,
              textColor: AppColors.accentPrimary,
              onPressed: () {
                final provider =
                    Provider.of<OvmsDataProvider>(context, listen: false);
                Navigator.pushNamed(context, '/notifications').then((_) {
                  provider.markNotificationsAsRead();
                });
              },
            ),
          ),
        );
      }
    });
  }

  Future<void> _initialCheckAndConnect() async {
    if (!mounted) return;
    setState(() => _isConnecting = true);

    final ovmsProvider = context.read<OvmsDataProvider>();

    if (!ovmsProvider.isInitialized) {
      appLog('HomeScreen: Waiting for OvmsDataProvider initialization...');
      await ovmsProvider.initializationComplete;
      appLog('HomeScreen: OvmsDataProvider initialization complete');
    }

    if (!mounted) return;

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    final server = prefs.getString('mqtt_server');

    if (server == null || server.isEmpty) {
      // Nothing configured: the welcome flow. A fresh install is not an update,
      // so the running version's release notes are marked seen.
      final version = await ReleaseNotes.currentVersion();
      if (version != null) await ReleaseNotes.markSeen(prefs, version);
      if (mounted) {
        Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const WelcomeScreen()));
      }
    } else if (ovmsProvider.savedVehicles.isEmpty) {
      // A server but no vehicle: the vehicle screen knows how to add one for each
      // kind of server.
      if (mounted) {
        Navigator.pushReplacement(
            context,
            MaterialPageRoute(
                builder: (context) => const VehicleManagementScreen()));
      }
    } else {
      // The shell is staying: show the release notes and the overview's hint now.
      // The connection can take long, so neither waits for the other.
      _prefs = prefs;
      final connect = ovmsProvider.initialConnectFromPrefs();
      await maybeShowWhatsNew(context, prefs);
      if (mounted) await _maybeOfferTour(prefs);
      // The hint checks whether its title is built, and the provider can finish
      // initialising without a frame in between, so wait for that frame.
      if (mounted) await WidgetsBinding.instance.endOfFrame;
      if (mounted) _maybeShowTabHint(0);
      await connect;
      _scheduleMapWarmUp();
    }

    if (mounted) {
      setState(() => _isConnecting = false);
    }
  }

  void _scheduleMapWarmUp() {
    if (!mounted || _visitedTabs.contains(_mapTabIndex)) return;
    _mapWarmUp?.cancel();
    _mapWarmUp = Timer(_mapWarmUpDelay, () {
      if (!mounted || _visitedTabs.contains(_mapTabIndex)) return;
      setState(() => _visitedTabs.add(_mapTabIndex));
    });
  }

  void _onItemTapped(int index, {bool bySwipe = false}) {
    // A switch ends any half-finished swipe.
    _swipeSlide.value = 0;
    _hintOwedAfterSlide = bySwipe;
    setState(() {
      _selectedIndex = index;
      _peekIndex = null;
      // Mounts the tab on its first selection and keeps it mounted after.
      _visitedTabs.add(index);
      // The tablet detail pane belongs to the tab that opened it; tapping any
      // destination, that tab's included, clears it.
      _tabletDetailScreen = null;
      _tabletDetailTitle = null;
      _applyRailAutoHide(index);
    });
    if (!bySwipe) _maybeShowTabHint(index);
  }

  /// Whether a drag over the phone's tab body may bring in the tab [step] away
  /// (+1 next, -1 previous). The ends do not wrap.
  ///
  /// Only drags nothing in the tab wanted arrive here ([TabSwipeDetector]). The
  /// map is left out, and so is the layout editor, whose elements are dragged
  /// sideways: a drag that misses one must not leave the editor.
  bool _canSwipeTo(int step) {
    final target = _selectedIndex + step;
    if (target < 0 || target >= _phoneWidgetOptions.length) return false;
    if (_activeHints.isNotEmpty) return false;
    if (_selectedIndex == 1 && _vehicleDetailController.isEditing.value) {
      return false;
    }
    return true;
  }

  /// One step of a drag over the tab body: the selected tab follows the finger,
  /// with the neighbour beside it. A drag towards a tab that may not be swiped to
  /// moves nothing.
  void _onTabDragUpdate(double delta) {
    final width = MediaQuery.sizeOf(context).width;
    if (width <= 0) return;
    var slide = (_swipeSlide.value + delta / width).clamp(-1.0, 1.0);
    // A slide to the left uncovers the next tab, to the right the previous one.
    final step = slide < 0 ? 1 : -1;
    if (slide != 0 && !_canSwipeTo(step)) slide = 0;
    if (slide != 0 && _peekIndex != _selectedIndex + step) {
      setState(() {
        _peekIndex = _selectedIndex + step;
        // Mounts a neighbour never opened, as selecting it would.
        _visitedTabs.add(_peekIndex!);
      });
    }
    _swipeSlide.value = slide;
  }

  /// The end of a drag that counts as a swipe: [step] is +1 for the next tab, -1
  /// for the previous one. Switches through [_onItemTapped] like a tap, then
  /// carries the slide over, with the old tab as the neighbour going out.
  ///
  /// A swipe against the side the drag has uncovered only takes the drag back.
  void _onTabSwipe(int step) {
    final slide = _swipeSlide.value;
    final target = _selectedIndex + step;
    if (slide != 0 && slide.sign == -step && _peekIndex == target) {
      final left = _selectedIndex;
      _onItemTapped(target, bySwipe: true);
      setState(() => _peekIndex = left);
      _swipeSlide.value = slide + step;
    }
    _settleTabSlide();
  }

  /// Runs the slide back to rest, then drops the neighbour and shows the hint a
  /// swiped-to tab is owed. A drag that interrupts the slide leaves that to the
  /// next settle.
  void _settleTabSlide() {
    unawaited(_swipeSlide
        .animateTo(0,
            duration: _swipeSettleDuration, curve: Curves.easeOutCubic)
        .then((_) {
      if (!mounted) return;
      if (_peekIndex != null) setState(() => _peekIndex = null);
      if (_hintOwedAfterSlide) {
        _hintOwedAfterSlide = false;
        _maybeShowTabHint(_selectedIndex);
      }
    }));
  }

  /// The phone's tab body under the swipe.
  Widget _buildSwipeableTabStack() {
    return ValueListenableBuilder<bool>(
      valueListenable: _vehicleDetailController.isZoomed,
      builder: (context, zoomed, child) => TabSwipeDetector(
        enabled: _selectedIndex != _mapTabIndex,
        // The zoomed vehicle pans under one finger; unzoomed there is nothing to
        // pan.
        yieldToPan: _selectedIndex == 1 && zoomed,
        onDragStart: _swipeSlide.stop,
        onDragUpdate: _onTabDragUpdate,
        onDragSettle: _settleTabSlide,
        onSwipe: _onTabSwipe,
        child: child!,
      ),
      child: _buildTabStack(_phoneWidgetOptions, slide: _swipeSlide),
    );
  }

  /// Takes the rail off screen for the settings and puts it back afterwards.
  ///
  /// Must be called inside the [setState] of a tab switch. Does not touch the
  /// stored preference, because this is not the user's choice.
  void _applyRailAutoHide(int index) {
    if (index == _settingsTabIndex) {
      if (_railVisible) {
        _railVisible = false;
        _railAutoHidden = true;
      }
    } else if (_railAutoHidden) {
      _railVisible = true;
      _railAutoHidden = false;
    }
  }

  void _clearTabletDetail() {
    setState(() {
      _tabletDetailScreen = null;
      _tabletDetailTitle = null;
    });
  }

  String _tabTitle(AppLocalizations l10n, int index) => switch (index) {
        1 => l10n.bottomNav_vehicle,
        2 => l10n.bottomNav_map,
        3 => l10n.bottomNav_more,
        4 => l10n.bottomNav_config,
        _ => l10n.bottomNav_overview,
      };

  Future<void> _restoreRailState() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    // Kept for the hint decisions, which are made on a tap without an await.
    _prefs = prefs;
    final visible = prefs.getBool(_prefsKeyRailVisible);
    if (visible == null || visible == _railVisible) return;
    setState(() => _railVisible = visible);
  }

  /// Shows the hints of the tab at [index] that this install has not seen.
  ///
  /// Marked as seen when shown, not when dismissed, so a killed app does not show
  /// them again. Before the preferences are loaded nothing is shown; the next tap
  /// asks again.
  ///
  /// A hint for an entry *in* a tab ([_announcedTarget]) needs that entry built
  /// (the timeline's card needs a PyOVMS server and no active search). It is
  /// decided after the frame that shows the tab, by checking the target itself,
  /// and joins the overlay; an entry not built is neither shown nor marked.
  void _maybeShowTabHint(int index) {
    final prefs = _prefs;
    if (prefs == null || _activeHints.isNotEmpty) return;
    final unseen = [
      for (final hint in _tabHints[index])
        if (!FeatureHintStore.wasSeen(prefs, hint)) hint,
    ];
    // A follow-up hint ([_followUpOf]) waits while its control is absent. If the
    // tab's own hint is still to come, the follow-up is marked seen with it,
    // whose step says the same. Exception: the grid's stays when the bar is empty,
    // since the overview's step then does not mention moving buttons.
    final covered = <FeatureHint>[];
    for (final hint in [...unseen]) {
      final parent = _followUpOf[hint];
      if (parent == null) continue;
      if (!_followUpAvailable(hint)) {
        unseen.remove(hint);
      } else if (unseen.contains(parent)) {
        unseen.remove(hint);
        covered.add(hint);
      }
    }
    final now = [
      for (final hint in unseen)
        if (_announcedTarget(hint) == null) hint,
    ];
    final later = [
      for (final hint in unseen)
        if (_announcedTarget(hint) != null) hint,
    ];
    _showHints(prefs, now);
    for (final hint in covered) {
      FeatureHintStore.markSeen(prefs, hint);
    }
    if (later.isEmpty) return;
    final shown = _activeHints;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Another tab, or another overlay than the one put up above.
      if (!mounted ||
          _selectedIndex != index ||
          !identical(_activeHints, shown)) {
        return;
      }
      final built = [
        for (final hint in later)
          if (_announcedTarget(hint)!.currentContext != null) hint,
      ];
      if (built.isNotEmpty) _showHints(prefs, [...shown, ...built]);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Hints about a control that changed after a tab's own hint was seen, mapped
  /// to the hint they follow up.
  static const Map<FeatureHint, FeatureHint> _followUpOf = {
    FeatureHint.dashboardGrid: FeatureHint.homeOverview,
    FeatureHint.vehicleTitleSwipe: FeatureHint.homeOverview,
    FeatureHint.pullToRefresh: FeatureHint.homeOverview,
    FeatureHint.tabSwipe: FeatureHint.homeOverview,
    FeatureHint.directConnectLine: FeatureHint.homeVehicle,
  };

  /// Whether the control a follow-up hint points at is there. The title and the
  /// WiFi button are checked directly: both live in this shell's chrome, built
  /// before any tab is tapped.
  bool _followUpAvailable(FeatureHint hint) {
    final provider = context.read<OvmsDataProvider>();
    return switch (hint) {
      FeatureHint.dashboardGrid => provider.dashboardCommandSlots.isNotEmpty,
      FeatureHint.vehicleTitleSwipe => _vehicleTitleKey.currentContext != null,
      FeatureHint.pullToRefresh => provider.supportsMetricRefresh,
      FeatureHint.tabSwipe => _bottomBarKey.currentContext != null,
      FeatureHint.directConnectLine =>
        _directConnectKey.currentContext != null,
      _ => true,
    };
  }

  /// Asks once per install whether the tour is wanted: the first time the shell
  /// stays, unless the overview's hint was already seen. "No" marks every hint
  /// seen, other screens' included; "Show hints again" (Settings → Getting
  /// started) brings them back without asking again.
  Future<void> _maybeOfferTour(SharedPreferences prefs) async {
    if (prefs.getBool(prefsKeyFeatureTourOffered) ?? false) return;
    await prefs.setBool(prefsKeyFeatureTourOffered, true);
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.homeOverview)) return;
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final wanted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.tour_outlined),
        title: Text(l10n.featureTour_title),
        content: Text(l10n.featureTour_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.featureTour_decline),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.featureTour_start),
          ),
        ],
      ),
    );
    if (wanted == true) {
      _touring = true;
    } else {
      await FeatureHintStore.markAllSeen(prefs);
    }
  }

  /// Moves on to the tour's next tab with something to show, or back to the
  /// overview past the last.
  void _continueTour() {
    for (var next = _selectedIndex + 1; next < _tabHints.length; next++) {
      _onItemTapped(next);
      if (_activeHints.isNotEmpty) return;
    }
    _touring = false;
    _onItemTapped(0);
  }

  /// "End tour": marks the hints of the tabs not reached yet as seen and returns
  /// to the overview.
  void _endTour() {
    final prefs = _prefs;
    _touring = false;
    if (prefs != null) {
      for (final hints in _tabHints) {
        for (final hint in hints) {
          FeatureHintStore.markSeen(prefs, hint);
        }
      }
    }
    setState(() => _activeHints = const []);
    _onItemTapped(0);
  }

  /// The entry [hint] announces, if the tab may not have it; null for a hint
  /// whose target is always there.
  GlobalKey? _announcedTarget(FeatureHint hint) => switch (hint) {
        FeatureHint.timelineEntry => _timelineEntryKey,
        _ => null,
      };

  void _showHints(SharedPreferences prefs, List<FeatureHint> hints) {
    if (hints.isEmpty) return;
    setState(() => _activeHints = hints);
    for (final hint in hints) {
      FeatureHintStore.markSeen(prefs, hint);
    }
  }

  void _dismissHint() {
    setState(() => _activeHints = const []);
    if (_touring) _continueTour();
  }

  /// The steps of [hint] for the layout on screen. A step is only included when
  /// its control exists (vehicle switcher, refresh).
  List<FeatureHintStep> _hintSteps(
    FeatureHint hint,
    AppLocalizations l10n, {
    required bool hasSwitcher,
    required bool hasSwipeTitle,
    required bool hasRefresh,
    required bool hasDirectConnect,
    required bool hasActionButtons,
    required bool hasTabSwipe,
  }) {
    switch (hint) {
      case FeatureHint.homeOverview:
        return [
          FeatureHintStep(
            target: _bellKey,
            title: l10n.notifications_title,
            text: l10n.homeHint_bell,
          ),
          // The phone's switcher is the title, the tablet's a button.
          if (hasSwipeTitle)
            FeatureHintStep(
              target: _vehicleTitleKey,
              title: l10n.homeScreen_switchVehicleTooltip,
              text: l10n.homeHint_vehicleTitle,
            )
          else if (hasSwitcher)
            FeatureHintStep(
              target: _vehicleSwitcherKey,
              title: l10n.homeScreen_switchVehicleTooltip,
              text: l10n.homeHint_vehicleSwitcher,
            ),
          // Without buttons (a fresh install) the bar invites to choose some; the
          // long press comes after.
          FeatureHintStep(
            target: _dashboardActionBarKey,
            title: l10n.commands_title,
            text: hasActionButtons
                ? l10n.homeHint_actionBar
                : l10n.homeHint_actionBarEmpty,
          ),
          if (hasRefresh)
            FeatureHintStep(
              target: _connectionLineKey,
              title: l10n.homeScreen_refreshDataTooltip,
              text: l10n.homeHint_pullToRefresh,
            ),
          if (hasTabSwipe)
            FeatureHintStep(
              target: _bottomBarKey,
              title: l10n.homeHint_tabSwipeTitle,
              text: l10n.homeHint_tabSwipe,
            ),
        ];
      case FeatureHint.dashboardGrid:
        return [
          FeatureHintStep(
            target: _dashboardActionBarKey,
            title: l10n.commands_title,
            text: l10n.homeHint_actionBarGrid,
          ),
        ];
      case FeatureHint.vehicleTitleSwipe:
        return [
          FeatureHintStep(
            target: _vehicleTitleKey,
            title: l10n.homeScreen_switchVehicleTooltip,
            text: l10n.homeHint_vehicleTitleNew,
          ),
        ];
      case FeatureHint.pullToRefresh:
        return [
          FeatureHintStep(
            target: _connectionLineKey,
            title: l10n.homeScreen_refreshDataTooltip,
            text: l10n.homeHint_pullToRefreshNew,
          ),
        ];
      case FeatureHint.tabSwipe:
        return [
          FeatureHintStep(
            target: _bottomBarKey,
            title: l10n.homeHint_tabSwipeTitle,
            text: l10n.homeHint_tabSwipeNew,
          ),
        ];
      case FeatureHint.directConnectLine:
        return [
          FeatureHintStep(
            target: _directConnectKey,
            title: l10n.directConnection_menuItem,
            text: l10n.vehicleHint_directConnectMoved,
          ),
        ];
      case FeatureHint.homeVehicle:
        return [
          FeatureHintStep(
            target: _editLayoutKey,
            title: l10n.layoutEditor_editInline,
            text: l10n.vehicleHint_edit,
          ),
          FeatureHintStep(
            target: _vehicleStageKey,
            title: l10n.bottomNav_vehicle,
            text: l10n.vehicleHint_stage,
          ),
          if (hasDirectConnect)
            FeatureHintStep(
              target: _directConnectKey,
              title: l10n.directConnection_menuItem,
              text: l10n.vehicleHint_directConnect,
            ),
        ];
      case FeatureHint.homeMap:
        return [
          FeatureHintStep(
            target: _mapButtonsKey,
            title: l10n.bottomNav_map,
            text: l10n.mapHint_buttons,
          ),
        ];
      case FeatureHint.homeMore:
        return [
          FeatureHintStep(
            target: _featureSearchKey,
            title: l10n.remoteFeatures_searchHint,
            text: l10n.moreHint_search,
          ),
        ];
      case FeatureHint.timelineEntry:
        return [
          FeatureHintStep(
            target: _timelineEntryKey,
            title: l10n.remoteFeatures_timeline,
            text: l10n.moreHint_timeline,
          ),
        ];
      case FeatureHint.homeSettings:
        return [
          FeatureHintStep(
            target: _settingsSearchKey,
            title: l10n.settingsSearchHint,
            text: l10n.settingsHint_search,
          ),
        ];
      default:
        return const [];
    }
  }

  /// The layout under the hint, if one is up. The scaffold is always a child of
  /// this stack, hint or no hint: moving it would rebuild the whole shell with
  /// every mounted tab.
  Widget _withHint(
    Widget scaffold,
    AppLocalizations l10n, {
    required bool hasSwitcher,
    required bool hasSwipeTitle,
    required bool hasRefresh,
    required bool hasDirectConnect,
    bool hasTabSwipe = false,
  }) {
    final hints = _activeHints;
    // Inside the tour every tab but the last hands on to the next one.
    final tourGoesOn = _touring && _selectedIndex < _tabHints.length - 1;
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (hints.isNotEmpty)
          FeatureHintOverlay(
            // A fresh overlay per set: in the tour the next tab's hints replace the
            // last ones in the same frame, and a reused state would start on its last
            // step.
            key: ObjectKey(hints),
            steps: [
              for (final hint in hints)
                ..._hintSteps(
                  hint,
                  l10n,
                  hasSwitcher: hasSwitcher,
                  hasSwipeTitle: hasSwipeTitle,
                  hasRefresh: hasRefresh,
                  hasDirectConnect: hasDirectConnect,
                  hasTabSwipe: hasTabSwipe,
                  // Read, not watched: only matters when the step is built, and the
                  // chrome subscription does not cover the slots.
                  hasActionButtons: context
                      .read<OvmsDataProvider>()
                      .dashboardCommandSlots
                      .isNotEmpty,
                ),
            ],
            onDismissed: _dismissHint,
            lastStepLabel: tourGoesOn ? l10n.featureHint_next : null,
            onSkip: _touring ? _endTour : null,
          ),
      ],
    );
  }

  Future<void> _toggleRail() async {
    final visible = !_railVisible;
    setState(() {
      _railVisible = visible;
      // The user's own choice, so leaving the settings must not undo it.
      _railAutoHidden = false;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKeyRailVisible, visible);
  }

  void onTabletDetailSelected(Widget screen, String title) {
    setState(() {
      _tabletDetailScreen = screen;
      _tabletDetailTitle = title;
    });
  }

  /// The map's pane callback. The map's trip button toggles: it closes the list
  /// it opened. Everything else, such as a trip from that list, is shown.
  void _onMapDetailSelected(Widget screen, String title) {
    if (screen is TripListScreen && _tabletDetailScreen is TripListScreen) {
      _clearTabletDetail();
    } else {
      onTabletDetailSelected(screen, title);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shortestSide = MediaQuery.sizeOf(context).shortestSide;
    final bool isTablet = shortestSide >= 600;

    if (isTablet) {
      return _buildTabletLayout();
    } else {
      return _buildPhoneLayout();
    }
  }

  /// Opens the direct WiFi link for [activeVehicle]; null (no button in the
  /// connection line) for a vehicle without one configured.
  VoidCallback? _directConnectAction(Vehicle? activeVehicle) =>
      _hasDirectConnectAction(activeVehicle)
          ? () => showDirectConnectionSheet(context, activeVehicle!)
          : null;

  /// Whether the connection line has the WiFi button; the hint step that points
  /// at it depends on it.
  bool _hasDirectConnectAction(Vehicle? activeVehicle) =>
      activeVehicle?.hasDirectConnectionConfig ?? false;

  /// The tablet chrome's active-vehicle switcher. On the phone a swipe on the
  /// title switches ([VehicleSwipeTitle]).
  Widget _buildVehicleSwitcher(List<Vehicle> savedVehicles,
      Vehicle? activeVehicle, AppLocalizations l10n) {
    return PopupMenuButton<Vehicle>(
      key: _vehicleSwitcherKey,
      icon: const Icon(Icons.swap_horiz_outlined),
      tooltip: l10n.homeScreen_switchVehicleTooltip,
      onSelected: (Vehicle vehicle) {
        context.read<OvmsDataProvider>().setActiveVehicle(vehicle);
      },
      itemBuilder: (_) => _vehicleMenuItems(savedVehicles, activeVehicle),
    );
  }

  /// One row per saved vehicle, the active one marked and disabled.
  List<PopupMenuEntry<Vehicle>> _vehicleMenuItems(
      List<Vehicle> savedVehicles, Vehicle? activeVehicle) {
        return savedVehicles.map((Vehicle vehicle) {
          final imagePath = vehicle.getSideImagePath();
          final isCustomImage =
              vehicle.customSideImagePath?.isNotEmpty ?? false;
          return PopupMenuItem<Vehicle>(
            value: vehicle,
            enabled: vehicle.id != activeVehicle?.id,
            child: Row(
              children: [
                Icon(
                  vehicle.id == activeVehicle?.id
                      ? Icons.radio_button_checked_outlined
                      : Icons.radio_button_unchecked_outlined,
                  color: vehicle.id == activeVehicle?.id
                      ? AppColors.accentPrimary
                      : AppColors.textPrimary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 48,
                  height: 36,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: imagePath != null
                        ? (isCustomImage
                            ? Image.file(
                                File(imagePath),
                                fit: BoxFit.contain,
                                // Bounded decode for a 48x36 slot.
                                cacheWidth: 192,
                                errorBuilder: (ctx, err, st) => Icon(
                                    Icons.no_photography_outlined,
                                    color: AppColors.textTertiary,
                                    size: 24),
                              )
                            : Image.asset(
                                imagePath,
                                fit: BoxFit.contain,
                                cacheWidth: 192,
                                errorBuilder: (ctx, err, st) => Icon(
                                    Icons.no_photography_outlined,
                                    color: AppColors.textTertiary,
                                    size: 24),
                              ))
                        : Icon(Icons.no_photography_outlined,
                            color: AppColors.textTertiary, size: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    vehicle.displayName,
                    style: TextStyle(
                      fontWeight: vehicle.id == activeVehicle?.id
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: vehicle.id == activeVehicle?.id
                          ? AppColors.accentPrimary
                          : AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        }).toList();
  }

  /// The phone's app bar: one row of 48 dp tap targets.
  static const double _phoneToolbarHeight = 48;

  Widget _buildPhoneLayout() {
    final l10n = AppLocalizations.of(context)!;
    // Chrome only: the tabs and the connection line subscribe themselves.
    // Watching the whole provider would repaint the bars on every MQTT message.
    final ovmsDataProvider = context.watchVehicleChrome();
    final Vehicle? activeVehicle = ovmsDataProvider.activeVehicle;
    final List<Vehicle> savedVehicles = ovmsDataProvider.savedVehicles;
    final theme = Theme.of(context);
    // As tall as the connection line it stands in for
    // ([ConnectionStatusWidget]), so the tabs do not jump when it is replaced.
    Widget connectionWidget = _isConnecting
        ? Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
            child: Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (mounted)
                    SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.0, color: AppColors.accentPrimary)),
                  const SizedBox(width: 10),
                  Text(l10n.homeScreen_connecting,
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: AppColors.textTertiary))
                ],
              ),
            ),
          )
        : ConnectionStatusWidget(
            onDirectConnect: _directConnectAction(activeVehicle),
            directConnectKey: _directConnectKey,
          );

    String appBarTitle;
    if (_selectedIndex == 4) {
      appBarTitle = l10n.homeScreen_settingsTitle;
    } else {
      appBarTitle = activeVehicle?.displayName.toUpperCase() ?? l10n.appTitle;
    }

    // The app bar holds the bell, the name and at most one tab action (the layout
    // pencil), so the name stays centred on every tab. Everything else is
    // elsewhere: switching vehicles is a swipe on the name, refresh a pull, the
    // direct WiFi link a button in the connection line.
    final bool hasSwipeTitle =
        _selectedIndex != _settingsTabIndex && savedVehicles.length > 1;

    final scaffold = Scaffold(
      appBar: AppBar(
        // One row of 48 dp controls; the default 56 dp would waste height.
        toolbarHeight: _phoneToolbarHeight,
        leadingWidth: 48,
        leading: Padding(
          padding: const EdgeInsets.only(left: 4.0),
          child: NotificationBellIcon(key: _bellKey),
        ),
        // On every tab but the settings the vehicle's name swipes to the next or
        // previous vehicle.
        title: hasSwipeTitle
            ? VehicleSwipeTitle(
                key: _vehicleTitleKey,
                vehicles: savedVehicles,
                activeVehicle: activeVehicle,
                title: appBarTitle,
                style: theme.appBarTheme.titleTextStyle,
                onSwitch: (vehicle) => context
                    .read<OvmsDataProvider>()
                    .setActiveVehicle(vehicle),
              )
            : Text(appBarTitle, style: theme.appBarTheme.titleTextStyle),
        centerTitle: true,
        actions: [
          if (_selectedIndex == 1)
            ValueListenableBuilder<bool>(
              valueListenable: _vehicleDetailController.isEditing,
              builder: (context, isEditing, _) {
                return IconButton(
                  key: _editLayoutKey,
                  icon: Icon(isEditing
                      ? Icons.check_circle_outline
                      : Icons.edit_outlined),
                  tooltip: isEditing
                      ? l10n.layoutEditor_saveAndClose
                      : l10n.layoutEditor_editInline,
                  onPressed: _vehicleDetailController.toggleEdit,
                );
              },
            ),
          if (savedVehicles.isEmpty && _selectedIndex != _settingsTabIndex)
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              tooltip: l10n.homeScreen_addVehicleTooltip,
              onPressed: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) =>
                            const VehicleManagementScreen()));
              },
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          KeyedSubtree(key: _connectionLineKey, child: connectionWidget),
          Expanded(child: _buildSwipeableTabStack()),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: BottomNavigationBar(
          key: _bottomBarKey,
          items: <BottomNavigationBarItem>[
            BottomNavigationBarItem(
              icon: const Icon(Icons.space_dashboard_outlined),
              activeIcon: const Icon(Icons.space_dashboard_rounded),
              label: l10n.bottomNav_overview,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.directions_car_outlined),
              activeIcon: const Icon(Icons.directions_car_filled_rounded),
              label: l10n.bottomNav_vehicle,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.map_outlined),
              activeIcon: const Icon(Icons.map),
              label: l10n.bottomNav_map,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.widgets_outlined),
              activeIcon: const Icon(Icons.widgets),
              label: l10n.bottomNav_more,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.settings_outlined),
              activeIcon: const Icon(Icons.settings_rounded),
              label: l10n.bottomNav_config,
            ),
          ],
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
        ),
      ),
    );

    return _withHint(
      scaffold,
      l10n,
      hasSwitcher: false,
      hasSwipeTitle: hasSwipeTitle,
      hasTabSwipe: true,
      hasRefresh: ovmsDataProvider.supportsMetricRefresh,
      hasDirectConnect: _hasDirectConnectAction(activeVehicle) &&
          !ovmsDataProvider.isDirectMode &&
          !_isConnecting,
    );
  }

  Widget _buildTabletLayout() {
    final l10n = AppLocalizations.of(context)!;
    final ovmsDataProvider = context.watchVehicleChrome();
    final Vehicle? activeVehicle = ovmsDataProvider.activeVehicle;
    final List<Vehicle> savedVehicles = ovmsDataProvider.savedVehicles;
    final theme = Theme.of(context);
    final bool hasDetailOverride = _tabletDetailScreen != null;

    // The vehicle stage and the map run the whole height behind the floating
    // chrome; everything else is a list or page that starts below it.
    final bool contentUnderChrome =
        !hasDetailOverride && (_selectedIndex == 1 || _selectedIndex == 2);

    final scaffold = Scaffold(
      // No app bar: it would cost some 90 logical pixels on a layout whose detail
      // screens have a title bar of their own. The chrome floats over the content
      // instead.
      body: SafeArea(
        bottom: false,
        child: Row(
          children: [
            if (_railVisible) _buildNavigationRail(l10n),
            Expanded(
              child: Stack(
                // Tight constraints for the panes; a loose Stack child would size to
                // its content.
                fit: StackFit.expand,
                children: [
                  _tabletContentInset(
                    underChrome: contentUnderChrome,
                    child: LayoutBuilder(
                      builder: (context, constraints) => Row(
                        children: [
                          // One slot whatever the tab: master pane on a list tab, the whole
                          // content pane otherwise. The same position in the same Row keeps
                          // its elements, and the map's follow, alive across a switch.
                          Flexible(
                            flex:
                                _isMasterTab ? 0 : (hasDetailOverride ? 2 : 1),
                            fit: _isMasterTab ? FlexFit.loose : FlexFit.tight,
                            child: SizedBox(
                              width: _isMasterTab
                                  ? _tabletMasterWidth(constraints.maxWidth)
                                  : null,
                              child: Material(
                                color: _isMasterTab
                                    ? theme.colorScheme.surface
                                        .withValues(alpha: 0.5)
                                    : Colors.transparent,
                                child: _buildTabStack(_tabletWidgetOptions),
                              ),
                            ),
                          ),
                          if (_isMasterTab || hasDetailOverride)
                            Expanded(
                              flex: 3,
                              child: _tabletDetailScreen ??
                                  _buildTabletPlaceholder(
                                      _tabTitle(l10n, _selectedIndex)),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: _tabletChromeMargin,
                    left: _tabletChromeMargin,
                    right: _tabletChromeMargin,
                    child: _buildTabletChrome(
                        l10n, ovmsDataProvider, activeVehicle, savedVehicles),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return _withHint(
      scaffold,
      l10n,
      hasSwitcher: savedVehicles.length > 1 && _selectedIndex != 4,
      hasSwipeTitle: false,
      hasRefresh: ovmsDataProvider.supportsMetricRefresh,
      hasDirectConnect: _hasDirectConnectAction(activeVehicle) &&
          !ovmsDataProvider.isDirectMode,
    );
  }

  /// Keeps the tablet's content clear of the floating chrome.
  ///
  /// A pane that draws behind the chrome is not padded but told how much of its
  /// top is covered, so what floats inside it (the map's navigation panel) can
  /// avoid the bar.
  Widget _tabletContentInset(
      {required bool underChrome, required Widget child}) {
    if (!underChrome) {
      return Padding(
        padding: const EdgeInsets.only(top: _tabletChromeHeight),
        child: child,
      );
    }
    final mediaQuery = MediaQuery.of(context);
    return MediaQuery(
      data: mediaQuery.copyWith(
        padding: mediaQuery.padding.copyWith(top: _tabletChromeHeight),
      ),
      child: child,
    );
  }

  /// Title, connection state and the shell's actions in one floating row over the
  /// content. The rail names the tab, so the title only appears for a screen
  /// opened into the detail pane.
  Widget _buildTabletChrome(
    AppLocalizations l10n,
    OvmsDataProvider provider,
    Vehicle? activeVehicle,
    List<Vehicle> savedVehicles,
  ) {
    final theme = Theme.of(context);
    final bool canCloseDetail = _tabletDetailScreen != null && !_isMasterTab;
    final String title = _tabletDetailTitle ?? _tabTitle(l10n, _selectedIndex);

    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.92),
      elevation: 2,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _tabletChromeHeight - 8),
        child: Row(
          children: [
            // The only way to bring a hidden rail back, so it sits first.
            if (!_railVisible)
              IconButton(
                icon: const Icon(Icons.menu),
                tooltip: l10n.homeScreen_expandMenuTooltip,
                onPressed: _toggleRail,
              ),
            if (canCloseDetail)
              IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: l10n.a11y_close,
                onPressed: _clearTabletDetail,
              )
            else if (_railVisible)
              const SizedBox(width: 14),
            // Title and connection state as one centred group. The connection widget
            // spreads over whatever width it is given, so it gets its intrinsic one.
            Expanded(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: theme.textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: KeyedSubtree(
                      key: _connectionLineKey,
                      child: ConnectionStatusWidget(
                        compact: true,
                        onDirectConnect: _directConnectAction(activeVehicle),
                        directConnectKey: _directConnectKey,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_selectedIndex == 1)
              ValueListenableBuilder<bool>(
                valueListenable: _vehicleDetailController.isEditing,
                builder: (context, isEditing, _) {
                  return IconButton(
                    key: _editLayoutKey,
                    icon: Icon(isEditing
                        ? Icons.check_circle_outline
                        : Icons.edit_outlined),
                    tooltip: isEditing
                        ? l10n.layoutEditor_saveAndClose
                        : l10n.layoutEditor_editInline,
                    onPressed: _vehicleDetailController.toggleEdit,
                  );
                },
              ),
            // Not on the settings tab, whose page is about the app, not a vehicle.
            if (savedVehicles.length > 1 && _selectedIndex != 4)
              _buildVehicleSwitcher(savedVehicles, activeVehicle, l10n),
            NotificationBellIcon(key: _bellKey),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }

  /// The five tabs, each mounted from its first visit on ([_visitedTabs]).
  ///
  /// Hidden tabs stay mounted, so [TabVisibility] pauses their metric
  /// subscriptions and [TickerMode] their animations, which [IndexedStack] would
  /// keep running (`Visibility.maintain`).
  ///
  /// With a [slide] (the phone) the stack is a plain [Stack] of [Offstage]s,
  /// because a swipe paints two tabs at once. The selected tab stands [slide]
  /// widths off its place and [_peekIndex] one width beside it; the neighbour
  /// counts as visible while it shows.
  ///
  /// Exception: the map, when only peeked at, is painted but stays hidden to
  /// itself. Becoming visible starts its position stream and confirms its camera,
  /// which a passing drag must not do.
  ///
  /// Per tick only the translation is rebuilt and repainted: each tab, and the
  /// stack, is a layer of its own.
  Widget _buildTabStack(List<Widget> tabs, {Animation<double>? slide}) {
    bool shown(int i) =>
        i == _selectedIndex || (slide != null && i == _peekIndex);
    bool awake(int i) =>
        i == _selectedIndex || (shown(i) && i != _mapTabIndex);
    Widget slot(int i) => _visitedTabs.contains(i)
        ? TickerMode(
            enabled: awake(i),
            child: TabVisibility(isVisible: awake(i), child: tabs[i]),
          )
        // Keeps the slot of a tab never opened, since the stacks address their
        // children by position.
        : const SizedBox.shrink();

    if (slide == null) {
      return IndexedStack(
        index: _selectedIndex,
        children: [for (var i = 0; i < tabs.length; i++) slot(i)],
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final selected = _selectedIndex;
    return RepaintBoundary(
        child: Stack(
      children: [
        for (var i = 0; i < tabs.length; i++)
          Offstage(
            offstage: !shown(i),
            child: AnimatedBuilder(
              animation: slide,
              child: RepaintBoundary(child: slot(i)),
              builder: (context, child) {
                final double at = i == selected
                    ? slide.value
                    : shown(i)
                        ? slide.value + (i > selected ? 1 : -1)
                        : 0;
                return Transform.translate(
                    offset: Offset(at * width, 0), child: child);
              },
            ),
          ),
      ],
    ));
  }

  /// The tablet navigation rail: icons with labels, plus the button that hides
  /// it.
  Widget _buildNavigationRail(AppLocalizations l10n) {
    return NavigationRail(
      selectedIndex: _selectedIndex,
      onDestinationSelected: _onItemTapped,
      minWidth: _railWidth,
      labelType: NavigationRailLabelType.all,
      leading: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: IconButton(
          icon: const Icon(Icons.menu_open),
          tooltip: l10n.homeScreen_collapseMenuTooltip,
          onPressed: _toggleRail,
        ),
      ),
      destinations: [
        NavigationRailDestination(
          icon: const Icon(Icons.space_dashboard_outlined),
          selectedIcon: const Icon(Icons.space_dashboard_rounded),
          label: Text(l10n.bottomNav_overview),
        ),
        NavigationRailDestination(
          icon: const Icon(Icons.directions_car_outlined),
          selectedIcon: const Icon(Icons.directions_car_filled_rounded),
          label: Text(l10n.bottomNav_vehicle),
        ),
        NavigationRailDestination(
          icon: const Icon(Icons.map_outlined),
          selectedIcon: const Icon(Icons.map),
          label: Text(l10n.bottomNav_map),
        ),
        NavigationRailDestination(
          icon: const Icon(Icons.widgets_outlined),
          selectedIcon: const Icon(Icons.widgets),
          label: Text(l10n.bottomNav_more),
        ),
        NavigationRailDestination(
          icon: const Icon(Icons.settings_outlined),
          selectedIcon: const Icon(Icons.settings_rounded),
          label: Text(l10n.bottomNav_config),
        ),
      ],
    );
  }

  Widget _buildTabletPlaceholder(String title) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.touch_app_outlined,
              size: 60, color: AppColors.textTertiary),
          const SizedBox(height: 16),
          Text(
            l10n.homeScreen_tabletPlaceholder(title),
            style: theme.textTheme.titleMedium
                ?.copyWith(color: AppColors.textTertiary),
          ),
        ],
      ),
    );
  }
}

/// Map tab. Its own widget so the tablet layout can hand the map its detail-pane
/// callback without rebuilding the rest of the shell.
class _MapTab extends StatelessWidget {
  final Function(Widget screen, String title)? onFeatureSelected;
  final GlobalKey? hintButtonsKey;

  const _MapTab({this.onFeatureSelected, this.hintButtonsKey});

  @override
  Widget build(BuildContext context) => MapScreen(
      onFeatureSelected: onFeatureSelected, hintButtonsKey: hintButtonsKey);
}
