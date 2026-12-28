import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart' as latlong;
import 'package:maplibre/maplibre.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/controllers/map_feature_controller.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/services/maplibre_style_builder.dart';
import 'package:ovms_connect/core/theme/app_palette.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/charge_sites.dart';
import 'package:ovms_connect/core/utils/map_camera_fit.dart';
import 'package:ovms_connect/core/utils/vehicle_map_icons.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/trips/trip_list_screen.dart';
import 'package:ovms_connect/presentation/widgets/tab_visibility.dart';
import 'package:ovms_connect/presentation/widgets/map/map_action_buttons.dart';
import 'package:ovms_connect/presentation/widgets/map/map_attribution.dart';
import 'package:ovms_connect/presentation/widgets/map/map_bottom_sheets.dart';
import 'package:ovms_connect/presentation/widgets/map/map_marker_style.dart';
import 'package:ovms_connect/presentation/widgets/map/navigation_panel.dart';
import 'package:ovms_connect/presentation/widgets/map/polyline_memo.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// The metrics the map renders: position, heading, and the speed the heading
/// falls back on. Everything else comes from the [MapFeatureController] or the
/// settings, so no other metric may rebuild this screen.
const List<String> _metricTopics = [
  constants.topicVPDirection,
  constants.topicVPGpsSpeed,
  constants.topicVPLatitude,
  constants.topicVPLongitude,
  constants.topicVPSpeed,
];

/// The app's map screen, rendered by native MapLibre GL on the GPU.
///
/// Draws the shared [MapFeatureController]'s charge points, route, navigation
/// and tracking as native style layers and answers its camera requests. Serves
/// as the map tab, and as a standalone view onto a fixed point
/// ([initialCenter] plus [markerLabel], used by the charge log).
///
/// The PMTiles archive is served by `PmTilesLoopbackServer`, not through
/// MapLibre Native's `pmtiles://`, whose open bugs (e.g. maplibre-native#4421,
/// directory cache eviction on larger archives) intermittently leave map areas
/// blank.
class MapScreen extends StatefulWidget {
  /// Tablet master/detail: opens the trip list in the detail pane instead of
  /// pushing a route. Null on phones.
  final Function(Widget screen, String title)? onFeatureSelected;

  /// Opens the map on a fixed point rather than on the vehicle.
  final latlong.LatLng? initialCenter;
  final double? initialZoom;

  /// Labels the pin at [initialCenter] and titles the standalone app bar.
  final String? markerLabel;

  /// Whether the map's own action buttons are shown. Off for the fixed-point
  /// view, which has nothing to track or navigate to.
  final bool showControls;
  final bool showStandaloneAppBar;

  /// The action buttons' key for the home shell's one-off hint, which is drawn
  /// over the shell.
  final GlobalKey? hintButtonsKey;

  const MapScreen({
    super.key,
    this.onFeatureSelected,
    this.initialCenter,
    this.initialZoom,
    this.markerLabel,
    this.showControls = true,
    this.showStandaloneAppBar = false,
    this.hintButtonsKey,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

/// [minZoom] when fitting [bounds] into a map box of [size] would zoom out
/// further than that, else null (the fit stands). Also null while the box has
/// no size yet.
@visibleForTesting
double? fitZoomBelowFloor(
    LngLatBounds bounds, Size? size, EdgeInsets padding, double minZoom) {
  if (size == null) return null;
  final zoom = MapCameraFit.zoomFor(bounds, size, padding);
  if (zoom == null || zoom >= minZoom) return null;
  return minZoom;
}

class _MapScreenState extends State<MapScreen> implements MapFeatureHost {
  late final MapFeatureController _features =
      MapFeatureController(host: this);

  MapController? _controller;

  /// The active PMTiles style, built from the app's own map theme. Null on the
  /// OSM map: no archive configured, or it could not be opened.
  String? _protomapsStyleJson;

  /// Keeps [_protomapsStyleJson] in step with the settings; see
  /// [ProtomapsStyleSync] for which changes load and which answers count.
  late final ProtomapsStyleSync _styleSync =
      ProtomapsStyleSync(onStyle: _onStyleBuilt, onError: _onStyleFailed);

  /// Last style JSON handed to the map, to avoid redundant setStyle() calls.
  String? _appliedStyle;

  /// The style the platform view was created with. `MapOptions.initStyle` is read
  /// exactly once, so a later [_activeStyle] is not what the native map shows.
  ///
  /// [_appliedStyle] must start out as this. Otherwise the identical style is
  /// re-applied from inside the platform view's creation path, where on iOS the
  /// plugin's pending-style-load flag swallows the style-loaded event: no
  /// [StyleController], hence no marker images and no annotation layers.
  String? _mapInitStyle;

  latlong.LatLng _mapViewCenter = const latlong.LatLng(51.5074, -0.1278);
  double _mapViewZoom = 5.0;
  bool _mapIsReady = false;

  /// Whether the style is settled: a PMTiles style is in hand, or the attempt
  /// resolved to OSM (no archive configured, or unreachable).
  ///
  /// The native map is not built before that, because `MapOptions.initStyle` is
  /// read once and a map created on OSM would flash before the switch. False only
  /// on the first open of a run; later [cachedProtomapsStyleJson] answers
  /// synchronously.
  bool _styleResolved = false;

  AppSettingsProvider? _settingsProvider;

  /// Whether the last build was inside the visible tab.
  ///
  /// The home shell mounts this screen hidden, where a camera move is unreliable
  /// on iOS: a `UiKitView` is only sized when composited, so the `MLNMapView` is
  /// 0×0 until first painted, and `setCamera` drops the call because the altitude
  /// is derived from the view's size. The centre then stays at `initCenter` while
  /// the controller believes it moved. Android sizes its view at layout time.
  /// Hence [_confirmCameraAfterReveal].
  bool _wasVisible = true;

  /// An archive failure reported while the map was hidden; shown when the map is
  /// first visible, not over another tab.
  bool _styleFailurePending = false;
  final List<Timer> _revealChecks = [];

  /// When to re-run the vehicle camera check after the tab came on screen.
  ///
  /// [MapFeatureController.updateVehicleState] recentres when the reported camera
  /// is over a kilometre from the car. On iOS its run in the first visible build
  /// is still before the platform view is sized, and a parked car triggers no
  /// other. The delays bracket the composite; a check is a no-op once the camera
  /// agrees.
  static const List<Duration> _revealCheckDelays = [
    Duration(milliseconds: 50),
    Duration(milliseconds: 300),
    Duration(seconds: 1),
  ];

  void _confirmCameraAfterReveal() {
    for (final timer in _revealChecks) {
      timer.cancel();
    }
    _revealChecks.clear();
    for (final delay in _revealCheckDelays) {
      _revealChecks.add(Timer(delay, () {
        if (!mounted || !TabVisibility.read(context)) return;
        _features.updateVehicleState(context.read<OvmsDataProvider>());
      }));
    }
  }

  /// Vehicle/phone markers are native symbol layers (not [WidgetLayer]): widget
  /// markers lag one frame behind the GPU camera and visibly swim while panning.
  static const String _vehicleIconImageId = 'ovms-vehicle-marker';
  static const String _vehicleArrowImageId = 'ovms-vehicle-arrow';
  static const String _phonePinImageId = 'ovms-phone-pin';
  static const String _phoneArrowImageId = 'ovms-phone-arrow';
  static const String _chargeImagePrefix = 'ovms-charge-';
  static const String _poiPinImageId = 'ovms-poi-pin';

  /// Feature property carrying the index into [_chargeGroups], to resolve taps on
  /// the native symbols back to their data.
  static const String _chargeGroupIndexKey = 'ovmsChargeGroupIndex';

  /// The charge markers as last drawn, grouped for [_chargeGroupsZoom]. Kept so a
  /// tap resolves against what is on screen.
  List<ChargeSiteGroup> _chargeGroups = const [];
  List<ChargeSite>? _chargeGroupsSites;
  double? _chargeGroupsZoom;

  /// The zoom the charge markers are grouped for, in half steps, so the layers
  /// are not rebuilt on every camera frame.
  double get _chargeZoomStep => (_mapViewZoom * 2).roundToDouble() / 2;

  static const double _mapMinZoom = 3;
  static const double _mapMaxZoom = 18;

  /// Marker glyphs are rasterized at 3x their on-screen size and scaled down via
  /// icon-size, so they stay sharp on high-density displays.
  static const int _markerImagePx = 120;

  StyleController? _styleController;

  /// The vehicle icon (codepoint, color, palette of the phone images) registered
  /// with the style; null after a style (re)load, which discards all images.
  ///
  /// Set only once the whole pass has succeeded: set up front, it would survive an
  /// aborted pass and block every retry. Names the colors actually painted, so a
  /// pass overtaken by a theme change leaves a stale key.
  String? _registeredVehicleIconKey;

  /// Style a [_registerMarkerImages] pass is rasterizing for. Keeps passes from
  /// piling up, but lets one for a freshly loaded style start while the previous
  /// unwinds.
  StyleController? _markerImagePassStyle;

  /// The palette the [MapScreen.initialCenter] pin is registered in with the
  /// current style, or null. Separate from [_registeredVehicleIconKey], which
  /// skips its whole pass once current and would skip the pin with it.
  String? _registeredPinKey;

  /// Brightness the current style JSON was built for.
  Brightness? _styleBrightness;

  /// Charge marker image ids registered with the current style; cleared on style
  /// (re)load and when their palette ([_chargeImagePaletteKey]) changes.
  final Set<String> _registeredChargeImageIds = {};
  String? _chargeImagePaletteKey;

  /// Advanced whenever [_registeredChargeImageIds] is cleared: a pass begun
  /// before that must neither claim nor give back an id in the new set.
  int _chargeImageEpoch = 0;

  /// The palette roles the marker images are painted in, as one key.
  static String _imagePaletteKey(AppPalette p) => [
        p.accentPrimary,
        p.surfaceElevated,
        p.info,
        p.warning,
        p.textPrimary,
      ].map((c) => c.toARGB32().toRadixString(16)).join('-');

  void _clearChargeImages() {
    _registeredChargeImageIds.clear();
    _chargeImageEpoch++;
  }

  static Geographic _geo(latlong.LatLng p) =>
      Geographic(lon: p.longitude, lat: p.latitude);

  /// The three polylines' feature lists, kept until their line changes.
  final PolylineMemo _vehicleTrailLine = PolylineMemo();
  final PolylineMemo _phoneTrailLine = PolylineMemo();
  final PolylineMemo _routeLine = PolylineMemo();

  /// The marker layers' feature lists, kept until their point (or the charge
  /// markers' groups) changes; see [PointMemo].
  final PointMemo _vehicleArrowPoint = PointMemo();
  final PointMemo _vehicleIconPoint = PointMemo();
  final PointMemo _phoneArrowPoint = PointMemo();
  final PointMemo _phonePinPoint = PointMemo();
  final PointMemo _poiPoint = PointMemo();
  final FeatureListMemo<List<ChargeSiteGroup>, Point> _chargePoints =
      FeatureListMemo();

  /// Advanced each time a pass lands marker images in the style.
  ///
  /// The plugin adds the symbol layers before the images have rasterized, and a
  /// layer laid out against a missing image stays blank until it is added again.
  /// The memos above key on these, so the rebuild after a pass yields new lists
  /// and the layer manager re-adds the layers. Otherwise a parked car can have no
  /// marker at all.
  int _markerImageGeneration = 0;
  int _chargeImageGeneration = 0;

  String get _activeStyle => _protomapsStyleJson ?? osmRasterStyleJson;

  @override
  void initState() {
    super.initState();
    _features
      ..addListener(_onFeaturesChanged)
      ..init();
    // OSM needs no loading, so build the map at once. An archive waits for its
    // style, or for the cache below to have one.
    _styleResolved = !protomapsConfigured(context.read<AppSettingsProvider>());
    if (widget.initialCenter != null) {
      _mapViewCenter = widget.initialCenter!;
      // The camera belongs to the caller's point, not to the vehicle. The move
      // itself waits for onStyleLoaded, via attemptInitialCameraMove.
      _features.suppressAutoRecentering = true;
    }
    if (widget.initialZoom != null) {
      _mapViewZoom = widget.initialZoom!;
    }
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCenter != null &&
        widget.initialCenter != oldWidget.initialCenter) {
      _mapViewCenter = widget.initialCenter!;
      if (widget.initialZoom != null) {
        _mapViewZoom = widget.initialZoom!;
      }
      _features
        ..suppressAutoRecentering = true
        ..recenter();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Read, not watched: a dependency on the whole provider would rebuild this
    // screen on every settings write. Listened to below; the build selects what it
    // draws.
    final newSettingsProvider = context.read<AppSettingsProvider>();
    if (_settingsProvider != newSettingsProvider) {
      _settingsProvider?.removeListener(_onSettingsChanged);
      _settingsProvider = newSettingsProvider;
      _settingsProvider?.addListener(_onSettingsChanged);
    }
    // The native renderer gets the style once, so a day/night flip has to
    // re-request it. Also does the first load, right after initState.
    final brightness = Theme.of(context).brightness;
    if (brightness != _styleBrightness) {
      _styleBrightness = brightness;
      // Runs before the first build, the only moment `initStyle` can still be
      // influenced: with a cached style the map is created on it directly.
      final settings = context.read<AppSettingsProvider>();
      final cached = cachedProtomapsStyleJson(settings, brightness);
      if (cached != null) {
        _protomapsStyleJson = cached;
        _styleResolved = true;
      }
      _styleSync.update(settings, brightness);
      // Force a re-register, so the marker colors follow the new map theme.
      _registeredVehicleIconKey = null;
      _registeredPinKey = null;
      _clearChargeImages();
    }
  }

  @override
  void dispose() {
    _features
      ..removeListener(_onFeaturesChanged)
      ..dispose();
    _settingsProvider?.removeListener(_onSettingsChanged);
    _styleSync.dispose();
    for (final timer in _revealChecks) {
      timer.cancel();
    }
    // The loopback tile server is shared and stays alive for the next open.
    super.dispose();
  }

  void _onFeaturesChanged() {
    // Hidden tab: becoming visible rebuilds anyway (a [TabVisibility]
    // dependency).
    if (!mounted || !TabVisibility.read(context)) return;
    setState(() {});
  }

  /// Called on every settings notification; the sync only loads when one of the
  /// style's inputs changed.
  void _onSettingsChanged() {
    final brightness = _styleBrightness;
    if (!mounted || brightness == null) return;
    _styleSync.update(context.read<AppSettingsProvider>(), brightness);
  }

  /// The newest style load settled: the Protomaps style, or null for OSM.
  void _onStyleBuilt(String? style) {
    if (!mounted) return;
    _protomapsStyleJson = style;
    // Either a style was built or there is none to build (OSM); the placeholder
    // can go.
    _styleResolved = true;
    _applyActiveStyle();
  }

  void _onStyleFailed(Object error) {
    appLog('MapScreen: failed to open PMTiles archive: $error');
    if (!mounted) return;
    // Fall back to OSM, so the placeholder goes and an earlier archive the
    // settings no longer name is not kept.
    _protomapsStyleJson = null;
    _styleResolved = true;
    _applyActiveStyle();
    if (TabVisibility.read(context)) {
      _showStyleFailure();
    } else {
      _styleFailurePending = true;
    }
  }

  /// Reports the unreachable archive without the exception's text, which names
  /// the URL and the socket error.
  void _showStyleFailure() {
    _styleFailurePending = false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.map_pmTilesUnreachable)),
    );
  }

  /// Applies the style for the current mode. `setStyle` keeps the camera and
  /// re-applies the declarative annotation layers once the style has loaded.
  void _applyActiveStyle() {
    if (!mounted) return;
    final style = _activeStyle;
    if (style == _appliedStyle) return;
    final controller = _controller;
    if (controller != null) {
      _appliedStyle = style;
      // setStyle releases the old native style handle, and calling into it (e.g.
      // addImage) segfaults in release builds, so invalidate it first.
      // onStyleLoaded delivers the new controller.
      _styleController = null;
      controller.setStyle(style);
    }
    // No controller yet: leave _appliedStyle unset. The next build uses this
    // style as initStyle, and onMapCreated records it as applied.
    setState(() {});
  }

  // MapFeatureHost: what the shared controller needs from this screen.

  @override
  bool get isHostMounted => mounted;

  @override
  bool get isHostVisible => TabVisibility.read(context);

  @override
  AppLocalizations get l10n => AppLocalizations.of(context)!;

  @override
  AppSettingsProvider get settings => context.read<AppSettingsProvider>();

  @override
  OvmsDataProvider get ovms => context.read<OvmsDataProvider>();

  @override
  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  bool get isMapReady => _mapIsReady;

  @override
  latlong.LatLng? get cameraCenter {
    final center = _controller?.camera?.center;
    if (center == null) return null;
    return latlong.LatLng(center.lat, center.lon);
  }

  @override
  double? get cameraZoom => _controller?.camera?.zoom;

  @override
  double get viewZoom => _mapViewZoom;

  @override
  latlong.LatLng? get initialCenter => widget.initialCenter;

  @override
  Future<void> prepareChargeSites(List<ChargeSite> sites) =>
      _registerChargeImages(_groupsAtEveryZoom(sites));

  /// Every marker [sites] can be drawn as, at any zoom step the map allows.
  ///
  /// Registered before the places are shown: on iOS a symbol whose image arrives
  /// after its layer can stay blank. A few dozen images at most, since groups
  /// differ only by their session count.
  static List<ChargeSiteGroup> _groupsAtEveryZoom(List<ChargeSite> sites) => [
        for (var step = (_mapMinZoom * 2).floor();
            step <= (_mapMaxZoom * 2).ceil();
            step++)
          ...groupChargeSites(sites, step / 2),
      ];

  @override
  void moveCamera(latlong.LatLng center, {double? zoom}) {
    _controller?.moveCamera(center: _geo(center), zoom: zoom);
    _mapViewCenter = center;
    if (zoom != null) _mapViewZoom = zoom;
  }

  @override
  void animateCameraToFix(latlong.LatLng center, double zoom,
      {double? bearing}) {
    // Animate over roughly one GPS interval, so consecutive fixes chain into
    // continuous motion instead of 1 Hz jumps. Snap when far away (e.g. the
    // first fix).
    const dist = latlong.Distance();
    final farAway =
        dist.as(latlong.LengthUnit.Meter, _mapViewCenter, center) > 2000;
    if (farAway) {
      _controller?.moveCamera(
          center: _geo(center), zoom: zoom, bearing: bearing);
    } else {
      _controller?.animateCamera(
        center: _geo(center),
        zoom: zoom,
        bearing: bearing,
        nativeDuration: const Duration(milliseconds: 1000),
      ).ignore(); // fails when the next fix cancels it, every second
    }
    _mapViewCenter = center;
    _mapViewZoom = zoom;
  }

  @override
  void resetBearing() => _controller?.moveCamera(bearing: 0);

  @override
  void fitBounds(List<latlong.LatLng> points, {double minZoom = 3.0}) {
    if (points.isEmpty) return;
    final controller = _controller;
    if (controller == null) return;
    final bounds = LngLatBounds.fromPoints(points.map(_geo).toList());
    const padding = EdgeInsets.all(60);
    const duration = Duration(milliseconds: 600);
    final box = context.findRenderObject();
    final floor = fitZoomBelowFloor(bounds,
        box is RenderBox && box.hasSize ? box.size : null, padding, minZoom);
    if (floor != null) {
      // The fit would zoom out past the floor, and the native fit takes no lower
      // bound: centre the points at the floor instead.
      final center = MapCameraFit.center(bounds);
      controller.animateCamera(
          center: center, zoom: floor, nativeDuration: duration).ignore();
      _mapViewCenter = latlong.LatLng(center.lat, center.lon);
      _mapViewZoom = floor;
      return;
    }
    controller.fitBounds(
      bounds: bounds,
      padding: padding,
      nativeDuration: duration,
    ).ignore();
  }

  /// A tap on a charge marker: a place opens its sheet, a group of places zooms
  /// in until they come apart.
  void _handleMapClick(Offset screenPoint) {
    final groups = _chargeGroups;
    if (!_features.showChargePoints || groups.isEmpty) return;
    final features = _controller?.featuresAtPoint(screenPoint) ?? const [];
    for (final feature in features) {
      final raw = feature.properties[_chargeGroupIndexKey];
      final index =
          raw is num ? raw.toInt() : int.tryParse(raw?.toString() ?? '');
      if (index == null || index < 0 || index >= groups.length) {
        continue;
      }
      final group = groups[index];
      // At the deepest zoom a group of places a few metres apart cannot come
      // apart; open the busiest place's sheet instead.
      if (group.isSingle || _mapViewZoom >= _mapMaxZoom - 0.25) {
        showChargeSiteSheet(context, group.sites.first);
      } else {
        fitBounds([for (final site in group.sites) site.position]);
      }
      return;
    }
  }

  /// The groups to draw now; regrouped only when the places or the zoom step
  /// changed, so a pan keeps the list and the layer its features.
  List<ChargeSiteGroup> _currentChargeGroups() {
    if (!_features.showChargePoints) return _chargeGroups = const [];
    final sites = _features.chargeSites;
    final zoom = _chargeZoomStep;
    final same = _chargeGroupsZoom == zoom &&
        _chargeGroupsSites != null &&
        _chargeGroupsSites!.length == sites.length &&
        Iterable<int>.generate(sites.length)
            .every((i) => identical(_chargeGroupsSites![i], sites[i]));
    if (!same) {
      _chargeGroupsSites = sites;
      _chargeGroupsZoom = zoom;
      _chargeGroups = groupChargeSites(sites, zoom);
    }
    return _chargeGroups;
  }

  static String _countLabel(int count) => count > 99 ? '99+' : '$count';

  /// The style image a group is drawn with. Places differ by AC/DC and session
  /// count, groups only by their count.
  static String _chargeImageId(ChargeSiteGroup group) {
    if (!group.isSingle) {
      return '${_chargeImagePrefix}group-${_countLabel(group.sessionCount)}';
    }
    final site = group.sites.first;
    final count = site.count > 1 ? _countLabel(site.count) : '1';
    return '$_chargeImagePrefix${site.isFast ? 'dc' : 'ac'}-$count';
  }

  /// Paints a place's marker at 3x: a circle with drop shadow, a plug (AC) or
  /// bolt (DC) glyph and, for more than one session, a badge with the count.
  static void _paintChargeSiteMarker(
    Canvas canvas, {
    required double canvasPx,
    required Color color,
    required bool fast,
    required Color badgeFill,
    required Color badgeText,
    String? count,
  }) {
    final center = Offset(canvasPx / 2, canvasPx / 2 + 6);
    const radius = 48.0;
    canvas.drawCircle(
      center + const Offset(0, 5),
      radius,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(center, radius + 5, Paint()..color = Colors.white);
    canvas.drawCircle(center, radius, Paint()..color = color);
    _paintGlyph(
        canvas,
        fast ? Icons.bolt.codePoint : Icons.ev_station.codePoint,
        fast ? 64 : 56,
        Colors.white,
        center: center);

    if (count != null) {
      final tp = _countPainter(count, 28, badgeText);
      final badgeRadius = math.max(22.0, tp.width / 2 + 10);
      final badgeCenter = Offset(
          canvasPx - badgeRadius - 4, badgeRadius + 4);
      canvas.drawCircle(badgeCenter, badgeRadius, Paint()..color = color);
      canvas.drawCircle(
          badgeCenter, badgeRadius - 4, Paint()..color = badgeFill);
      tp.paint(canvas, badgeCenter - Offset(tp.width / 2, tp.height / 2));
    }
  }

  /// Paints a group of places at 3x: the session count in a ringed circle,
  /// without a glyph.
  static void _paintChargeGroupMarker(
    Canvas canvas, {
    required double canvasPx,
    required Color color,
    required String count,
  }) {
    final center = Offset(canvasPx / 2, canvasPx / 2);
    final radius = canvasPx / 2 - 18;
    canvas.drawCircle(
        center, radius + 14, Paint()..color = color.withValues(alpha: 0.3));
    canvas.drawCircle(center, radius + 4, Paint()..color = Colors.white);
    canvas.drawCircle(center, radius, Paint()..color = color);
    final tp = _countPainter(count, count.length > 2 ? 38 : 46, Colors.white);
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  static TextPainter _countPainter(String text, double size, Color color) =>
      TextPainter(textDirection: TextDirection.ltr)
        ..text = TextSpan(
          text: text,
          style: TextStyle(
            inherit: false,
            color: color,
            fontSize: size,
            fontWeight: FontWeight.bold,
            height: 1.0,
          ),
        )
        ..layout();

  /// Registers the style images [groups] are drawn with. No-op for ids already
  /// registered with the current style in the current palette.
  Future<void> _registerChargeImages(List<ChargeSiteGroup> groups) async {
    final style = _styleController;
    if (style == null || !mounted) return;
    // Read before the first await. A different palette starts the set over: on
    // the OSM style no new style loads for a theme change, so nothing else would.
    final palette = AppColors.of(context);
    final paletteKey = _imagePaletteKey(palette);
    if (paletteKey != _chargeImagePaletteKey) {
      _clearChargeImages();
      _chargeImagePaletteKey = paletteKey;
    }
    final epoch = _chargeImageEpoch;

    var addedAny = false;
    for (final group in groups) {
      // A newer style or palette started the set over; this pass is obsolete.
      if (epoch != _chargeImageEpoch) return;
      final id = _chargeImageId(group);
      if (!_registeredChargeImageIds.add(id)) continue;

      final site = group.isSingle ? group.sites.first : null;
      // Content at 3x; icon-size 1/3 brings it back to logical pixels.
      final canvasPx = site != null
          ? 132.0
          : group.sessionCount >= 100
              ? 168.0
              : group.sessionCount >= 10
                  ? 150.0
                  : 138.0;
      final added = await _addStyleImage(
        style,
        id: id,
        sizePx: canvasPx.toInt(),
        current: () => epoch == _chargeImageEpoch,
        painter: (canvas) => site != null
            ? _paintChargeSiteMarker(
                canvas,
                canvasPx: canvasPx,
                color: site.isFast ? palette.warning : palette.accentPrimary,
                fast: site.isFast,
                badgeFill: palette.surfaceElevated,
                badgeText: palette.textPrimary,
                count: site.count > 1 ? _countLabel(site.count) : null,
              )
            : _paintChargeGroupMarker(
                canvas,
                canvasPx: canvasPx,
                color: palette.info,
                count: _countLabel(group.sessionCount),
              ),
      );
      // Style replaced mid-pass: stop and give the id back, or the claim would
      // suppress every later attempt. Only to the same epoch: after a style load
      // the id may be the new style's own claim.
      if (!added) {
        if (epoch == _chargeImageEpoch) _registeredChargeImageIds.remove(id);
        return;
      }
      addedAny = true;
    }
    // As in _registerMarkerImages: the new generation makes the layer manager
    // re-add symbols that were laid out before their images.
    if (addedAny && mounted) setState(() => _chargeImageGeneration++);
  }

  /// Paints a single icon-font glyph centered at [center]. Drawn as text, like
  /// `DynamicIcon`, to avoid a non-const [IconData] for runtime codepoints.
  static void _paintGlyph(
    Canvas canvas,
    int codePoint,
    double fontSize,
    Color color, {
    required Offset center,
    String fontFamily = 'MaterialIcons',
  }) {
    final tp = TextPainter(textDirection: TextDirection.ltr)
      ..text = TextSpan(
        text: String.fromCharCode(codePoint),
        style: TextStyle(
          inherit: false,
          letterSpacing: 0,
          fontSize: fontSize,
          fontFamily: fontFamily,
          color: color,
          height: 1.0,
        ),
      )
      ..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  /// The fixed point's marker: a map pin with the charging glyph in its head and
  /// its tip on the image's bottom edge. It stands above its point, so a car
  /// parked there stays visible.
  static void _paintPoiPin(Canvas canvas, Color color, Color fill) {
    const px = _markerImagePx * 1.0;
    // `location_on` has a 24-unit grid: tip at y = 22, head a circle of radius 7
    // around (12, 9). Shifted down two units, the tip lands on the image's bottom
    // edge for `IconAnchor.bottom`.
    const unit = px / 24;
    _paintGlyph(canvas, Icons.location_on.codePoint, px, color,
        center: const Offset(px / 2, px / 2 + 2 * unit));
    const head = Offset(px / 2, 11 * unit);
    canvas.drawCircle(head, 5.5 * unit, Paint()..color = fill);
    _paintGlyph(canvas, Icons.ev_station.codePoint, 8 * unit, color,
        center: head);
  }

  /// Rasterizes [painter] and registers the result as style image [id].
  ///
  /// Deliberately NOT [StyleController.addImageFromCanvas]: if setStyle replaces
  /// the style during the async rasterizing, addImage runs against the released
  /// native handle, a SIGSEGV in Android release builds. The staleness check must
  /// therefore stay after the last await.
  ///
  /// Returns false when the image was not registered (style replaced, screen
  /// disposed, or [current] false because a newer pass overtook this one); callers
  /// must then abort their pass.
  Future<bool> _addStyleImage(
    StyleController style, {
    required String id,
    required int sizePx,
    required void Function(Canvas canvas) painter,
    bool Function()? current,
  }) async {
    final recorder = ui.PictureRecorder();
    painter(Canvas(recorder));
    final picture = recorder.endRecording();
    final ui.Image image;
    try {
      image = await picture.toImage(sizePx, sizePx);
    } finally {
      picture.dispose();
    }
    final Uint8List? bytes;
    try {
      bytes = (await image.toByteData(format: ui.ImageByteFormat.png))
          ?.buffer
          .asUint8List();
    } finally {
      image.dispose();
    }
    if (bytes == null) return false;
    if (!mounted || !identical(_styleController, style)) return false;
    if (current != null && !current()) return false;
    try {
      await style.addImage(id, bytes);
    } catch (e) {
      // A style torn down during the call counts as replaced; the caller gives
      // the claim back, so the next pass tries again.
      appLog('MapScreen: adding style image $id failed: $e');
      return false;
    }
    return true;
  }

  /// Rasterizes a single icon-font glyph into a style image.
  Future<bool> _addGlyphImage(
    StyleController style, {
    required String id,
    required int codePoint,
    required String fontFamily,
    required Color color,
  }) =>
      _addStyleImage(
        style,
        id: id,
        sizePx: _markerImagePx,
        painter: (canvas) => _paintGlyph(
          canvas,
          codePoint,
          _markerImagePx.toDouble(),
          color,
          fontFamily: fontFamily,
          center: Offset(_markerImagePx / 2, _markerImagePx / 2),
        ),
      );

  /// Registers the marker glyphs as style images for the native symbol layers.
  /// Must rerun after every style load (setStyle discards images) and when the
  /// vehicle icon or a theme color changes.
  ///
  /// Runs post-frame on every build, so an aborted pass is retried by the next
  /// one. The registered keys may therefore only be set once their images are in.
  Future<void> _registerMarkerImages() async {
    final style = _styleController;
    // A pass for this style is already running. One for an older style does not
    // block: its staleness check aborts it.
    if (style == null || !mounted || identical(_markerImagePassStyle, style)) {
      return;
    }

    // Read everything off the context before the first await.
    final provider = context.read<OvmsDataProvider>();
    // Via the catalog, not by parsing the stored hex: a codepoint the
    // tree-shaker never saw is missing from the shipped font. See
    // `vehicleMapIcons`.
    final vehicleIcon =
        vehicleMapIconFromHex(provider.activeVehicle?.mapIconCodepoint) ??
            defaultVehicleMapIcon;
    final vehicleCodePoint = vehicleIcon.codePoint;
    final color = vehicleMarkerColor(
      context.read<AppSettingsProvider>(),
      isOsm: _protomapsStyleJson == null,
      brightness: Theme.of(context).brightness,
      vehicle: provider.activeVehicle,
    );

    // Part of both keys: a theme change at the same brightness, or on the OSM
    // style where no new style loads, must repaint the phone glyphs and the pin.
    final palette = AppColors.of(context);
    final paletteKey = _imagePaletteKey(palette);

    // The pin has its own key; sharing the vehicle's would leave it unregistered
    // whenever that one is already current.
    final needsPin =
        widget.initialCenter != null && _registeredPinKey != paletteKey;
    final key = '$vehicleCodePoint-${color.toARGB32()}-$paletteKey';
    final needsVehicle = key != _registeredVehicleIconKey;
    if (!needsPin && !needsVehicle) return;

    _markerImagePassStyle = style;
    try {
      // Every `false` below means the style was replaced mid-pass: abort without
      // committing, the replacement's onStyleLoaded starts a fresh pass.
      if (needsPin) {
        final pinColor = palette.accentPrimary;
        final pinFill = palette.surfaceElevated;
        if (!await _addStyleImage(
          style,
          id: _poiPinImageId,
          sizePx: _markerImagePx,
          painter: (canvas) => _paintPoiPin(canvas, pinColor, pinFill),
        )) {
          return;
        }
        _registeredPinKey = paletteKey;
      }

      if (needsVehicle) {
        if (!await _addGlyphImage(
          style,
          id: _vehicleIconImageId,
          codePoint: vehicleCodePoint,
          fontFamily: 'MaterialIcons',
          color: color,
        )) {
          return;
        }
        // Same color as the vehicle glyph, which it replaces while the car drives.
        if (!await _addGlyphImage(
          style,
          id: _vehicleArrowImageId,
          codePoint: Icons.navigation_rounded.codePoint,
          fontFamily: 'MaterialIcons',
          color: color,
        )) {
          return;
        }
        if (!await _addGlyphImage(
          style,
          id: _phonePinImageId,
          codePoint: Icons.person_pin_circle_rounded.codePoint,
          fontFamily: 'MaterialIcons',
          color: palette.info,
        )) {
          return;
        }
        if (!await _addGlyphImage(
          style,
          id: _phoneArrowImageId,
          codePoint: Icons.navigation_rounded.codePoint,
          fontFamily: 'MaterialIcons',
          color: palette.info,
        )) {
          return;
        }
        _registeredVehicleIconKey = key;
      }
    } finally {
      if (identical(_markerImagePassStyle, style)) _markerImagePassStyle = null;
    }
    // The layers may have been applied while the images were still rasterizing.
    // The new generation changes the memoised feature lists, so the layer manager
    // re-adds the blank symbol layers.
    if (mounted) setState(() => _markerImageGeneration++);
  }

  /// The map's annotation layers, in draw order.
  ///
  /// The list must keep a **fixed length and order**; a layer with nothing to show
  /// has an empty feature list. The plugin's layer manager identifies layers and
  /// sources by list position, so a conditional entry would renumber and recreate
  /// every layer behind it, and the vehicle marker would blink.
  List<Layer> _buildAnnotationLayers() {
    final chargeGroups = _currentChargeGroups();
    // A new zoom step or a changed palette needs its images registered; they
    // arrive with a rebuild of their own.
    final paletteChanged = chargeGroups.isNotEmpty &&
        _imagePaletteKey(AppColors.of(context)) != _chargeImagePaletteKey;
    if (paletteChanged ||
        chargeGroups.any(
            (g) => !_registeredChargeImageIds.contains(_chargeImageId(g)))) {
      // A new palette repaints every step at once, as in `prepareChargeSites`: an
      // image registered after the zoom that needed it stays blank on iOS.
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted
          ? _registerChargeImages(paletteChanged
              ? _groupsAtEveryZoom(_features.chargeSites)
              : _chargeGroups)
          : null);
    }
    final vehiclePosition = _features.vehiclePosition;
    final vehicleHeading = _features.vehicleHeading;
    final phonePosition = _features.phonePosition;
    final phoneHeading = _features.phoneHeading;

    final vehicleTrailColor = AppColors.accentHighlight.withValues(alpha: 0.8);
    final phoneTrailColor = AppColors.info.withValues(alpha: 0.7);
    final routeColor = AppColors.accentPrimary.withValues(alpha: 0.85);

    return [
      PolylineLayer(
        polylines: _vehicleTrailLine.of(_features.vehicleTrailRevision,
            vehicleTrailColor, () => _features.vehicleTrailPoints),
        color: vehicleTrailColor,
        width: 4,
      ),
      PolylineLayer(
        polylines: _phoneTrailLine.of(_features.phoneTrailRevision,
            phoneTrailColor, () => _features.phoneTrailPoints,
            visible: _features.isTrackingPhoneLocation),
        color: phoneTrailColor,
        width: 4,
      ),
      PolylineLayer(
        polylines: _routeLine.of(
            _features.routeRevision, routeColor, () => _features.routePoints),
        color: routeColor,
        width: 5,
      ),
      MarkerLayer(
        points: _chargePoints.of(
          chargeGroups,
          (groups) => [
            for (final (index, group) in groups.indexed)
              Feature<Point>(
                geometry: Point(_geo(group.position)),
                properties: {
                  _chargeGroupIndexKey: index,
                  // Resolved per feature via the {icon} token in iconImage.
                  'icon': _chargeImageId(group),
                },
              ),
          ],
          imageGeneration: _chargeImageGeneration,
        ),
        iconImage: '{icon}',
        iconSize: 1 / 3,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      // Position markers last, above the trails and the route. The vehicle has two
      // layers, of which one holds a feature: the arrow is aligned to the map to
      // point in travel direction, the glyph stays upright on screen.
      _MapAlignedMarkerLayer(
        // Shown while moving under an active follow.
        points: _vehicleArrowPoint
            .of(vehicleHeading == null ? null : vehiclePosition,
            imageGeneration: _markerImageGeneration),
        iconImage: _vehicleArrowImageId,
        iconSize: 34 / _markerImagePx,
        iconRotate: vehicleHeading ?? 0,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      MarkerLayer(
        points: _vehicleIconPoint
            .of(vehicleHeading == null ? vehiclePosition : null,
            imageGeneration: _markerImageGeneration),
        iconImage: _vehicleIconImageId,
        iconSize: 30 / _markerImagePx,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      _MapAlignedMarkerLayer(
        points:
            _phoneArrowPoint.of(phoneHeading == null ? null : phonePosition,
            imageGeneration: _markerImageGeneration),
        iconImage: _phoneArrowImageId,
        iconSize: 40 / _markerImagePx,
        iconRotate: phoneHeading ?? 0,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      MarkerLayer(
        points: _phonePinPoint.of(phoneHeading == null ? phonePosition : null,
            imageGeneration: _markerImageGeneration),
        iconImage: _phonePinImageId,
        iconSize: 40 / _markerImagePx,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      // The point the screen was opened on, above everything.
      MarkerLayer(
        points: _poiPoint.of(widget.initialCenter,
            imageGeneration: _markerImageGeneration),
        iconImage: _poiPinImageId,
        // Tip on the point, head above it, clear of a vehicle standing there.
        iconAnchor: IconAnchor.bottom,
        iconSize: 52 / _markerImagePx,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
    ];
  }

  /// Opens the trip list, in the tablet detail pane when the host provides one,
  /// as a pushed route otherwise.
  void _openTripList(AppLocalizations l10n) {
    final tripListScreen = TripListScreen(
      isTabletView: widget.onFeatureSelected != null,
      onFeatureSelected: widget.onFeatureSelected,
    );
    if (widget.onFeatureSelected != null) {
      widget.onFeatureSelected!(tripListScreen, l10n.tripList_title);
    } else {
      Navigator.push(
          context, MaterialPageRoute(builder: (context) => tripListScreen));
    }
  }

  void _onMapEvent(MapEvent event) {
    switch (event) {
      case MapEventClick(:final screenPoint):
        _handleMapClick(screenPoint);
      case MapEventStartMoveCamera(:final reason):
        if (reason == CameraChangeReason.apiGesture) {
          _features.handleUserGesture();
        }
      case MapEventMoveCamera(:final camera):
        _mapViewCenter = latlong.LatLng(camera.center.lat, camera.center.lon);
        _mapViewZoom = camera.zoom;
        // Compared with the step last drawn, not the previous zoom: a
        // programmatic move sets the zoom before its camera event arrives.
        if (mounted &&
            _features.showChargePoints &&
            _chargeGroupsZoom != _chargeZoomStep) {
          setState(() {});
        }
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ovmsProvider = context.watchMetrics(_metricTopics);
    // Only what this build draws from the settings: the map style (marker color)
    // and the visible buttons, which the buttons read unsubscribed. The style and
    // the navigation panel have listeners of their own.
    final brightness = Theme.of(context).brightness;
    context.select<AppSettingsProvider, (MapStyleType, Color, Set<MapButton>)>(
        (s) => (
              s.mapStyleFor(brightness),
              s.customMapThemeColorsFor(brightness).boundaries,
              s.visibleMapButtons,
            ));

    final visible = TabVisibility.of(context);
    if (visible != _wasVisible) _features.hostVisibilityChanged();
    if (visible && !_wasVisible) _confirmCameraAfterReveal();
    _wasVisible = visible;
    if (visible && _styleFailurePending) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _styleFailurePending && TabVisibility.read(context)) {
          _showStyleFailure();
        }
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _features
          ..updateVehicleState(ovmsProvider)
          ..handleConnectionStatusChange(ovmsProvider.connectionStatus);
        // Vehicle icon or theme color may have changed (no-op otherwise).
        _registerMarkerImages();
      }
    });

    final maneuver = _features.displayedManeuver;

    return Scaffold(
      appBar: widget.showStandaloneAppBar
          ? AppBar(
              title: Text(widget.markerLabel ?? l10n.bottomNav_map,
                  style: Theme.of(context).appBarTheme.titleTextStyle),
            )
          : null,
      body: Stack(
        children: [
          if (!_styleResolved)
            // Cold open only: opening a remote PMTiles archive costs several network
            // roundtrips.
            const _MapStylePlaceholder()
          else
          MapLibreMap(
            options: MapOptions(
              // Pinned on the build that creates the platform view, the only one
              // whose value the native map sees.
              initStyle: _mapInitStyle ??= _activeStyle,
              initCenter: _geo(_mapViewCenter),
              initZoom: _mapViewZoom,
              minZoom: _mapMinZoom,
              maxZoom: _mapMaxZoom,
            ),
            onMapCreated: (c) {
              _controller = c;
              // Record the style the map was created with, or the catch-up below
              // re-applies it, which breaks iOS; see [_mapInitStyle].
              _appliedStyle = _mapInitStyle;
              // Catch up on a style that finished after the platform view was
              // created. Post-frame: from inside this callback, the view's creation
              // path, iOS loses setStyle's style-loaded event.
              WidgetsBinding.instance
                  .addPostFrameCallback((_) => _applyActiveStyle());
            },
            onStyleLoaded: (style) {
              if (!mounted) return;
              _styleController = style;
              // setStyle discards all images; force re-registration.
              _registeredVehicleIconKey = null;
              _registeredPinKey = null;
              _clearChargeImages();
              _registerMarkerImages();
              _registerChargeImages(
                  _groupsAtEveryZoom(_features.chargeSites));
              if (!_mapIsReady) {
                setState(() => _mapIsReady = true);
                _features.attemptInitialCameraMove();
              }
            },
            onEvent: _onMapEvent,
            layers: _buildAnnotationLayers(),
            children: const [
              // Bottom left, above the scalebar: the action buttons would cover the
              // plugin's default place at the bottom right.
              MapAttribution(
                alignment: Alignment.bottomLeft,
                padding: EdgeInsets.fromLTRB(10, 10, 10, 44),
              ),
              MapScalebar(),
            ],
          ),
          if (_features.isNavigating && maneuver != null)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 8,
              left: 8,
              right: 8,
              child: NavigationPanel(
                currentManeuver: maneuver,
                distanceToNextM: _features.distanceToNextManeuverM,
                totalRemainingM: _features.totalRemainingM,
                remainingTimeS: _features.remainingTimeS,
                isRerouting: _features.isRerouting,
                onStop: _features.stopNavigation,
              ),
            ),
        ],
      ),
      floatingActionButton: !widget.showControls
          ? null
          : MapActionButtons(
              hintKey: widget.hintButtonsKey,
              controller: _features,
              onTripListPressed: () => _openTripList(l10n),
            ),
    );
  }
}

/// [MarkerLayer] whose icon rotation is relative to map north instead of the
/// viewport, so [iconRotate] can be an absolute compass heading at any camera
/// bearing, course-up navigation included.
class _MapAlignedMarkerLayer extends MarkerLayer {
  const _MapAlignedMarkerLayer({
    required super.points,
    required super.iconImage,
    super.iconSize,
    super.iconRotate,
    super.iconAllowOverlap,
    super.iconIgnorePlacement,
  });

  @override
  Map<String, Object> getLayout() => {
        ...super.getLayout(),
        'icon-rotation-alignment': 'map',
      };
}

/// Stands in for the map while its style is still being built. A flat surface in
/// the app's background colour, so nothing map-like appears before the real map.
class _MapStylePlaceholder extends StatelessWidget {
  const _MapStylePlaceholder();

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: const Center(child: CircularProgressIndicator()),
      );
}

