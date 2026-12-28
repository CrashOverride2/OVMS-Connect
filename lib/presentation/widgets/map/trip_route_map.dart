import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart' as latlong;
import 'package:maplibre/maplibre.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/maplibre_style_builder.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/map_camera_fit.dart';
import 'package:ovms_connect/presentation/widgets/map/map_attribution.dart';
import 'package:ovms_connect/presentation/widgets/map/polyline_memo.dart';

/// Route preview map for a recorded trip: the track plus start/finish markers,
/// fitted to the route bounds. A trip still running ends in a vehicle marker.
///
/// Uses the same native MapLibre engine, styles and markers as `MapScreen`.
class TripRouteMap extends StatefulWidget {
  /// Track points in travel order; may be empty (shows a plain map then).
  final List<latlong.LatLng> points;

  /// The trip is still running: its last point is where the vehicle is now and
  /// gets no finish flag.
  final bool inProgress;

  const TripRouteMap({
    super.key,
    required this.points,
    this.inProgress = false,
  });

  /// The theme's highlight accent, visible on the light map styles too. A
  /// getter, because the palette is live.
  static Color get _trackColor =>
      AppColors.accentHighlight.withValues(alpha: 0.8);

  /// Track width in logical pixels. Int because native MapLibre's `line-width`
  /// takes one.
  static const int _trackWidth = 5;

  /// Gap in logical pixels between route and box edge, capped in
  /// `_fitPaddingFor`.
  static const double _fitPadding = 50.0;

  /// Camera animation of a fit. Must stay > 0: MapLibre Android rejects zero.
  static const Duration _fitDuration = Duration(milliseconds: 300);

  static const double _minZoom = 3.0;
  static const double _maxZoom = 18.0;

  @override
  State<TripRouteMap> createState() => _TripRouteMapState();
}

class _TripRouteMapState extends State<TripRouteMap> {
  MapController? _controller;
  StyleController? _styleController;

  /// Protomaps style; null until the archive is open, or when none is set.
  String? _protomapsStyleJson;

  /// Keeps [_protomapsStyleJson] in step with the settings; see
  /// [ProtomapsStyleSync].
  late final ProtomapsStyleSync _styleSync =
      ProtomapsStyleSync(onStyle: _onStyleBuilt, onError: _onStyleFailed);

  /// Feature lists kept until they change: to the plugin a fresh list is a
  /// changed layer, which re-serialises the whole route.
  final PolylineMemo _track = PolylineMemo();
  final PointMemo _startPoint = PointMemo();
  final PointMemo _endPoint = PointMemo();

  /// Advances when [TripRouteMap.points] describes another route, not for a
  /// fresh copy of the same one (a running trip's re-read).
  int _trackRevision = 0;

  /// Last style JSON handed to the map, to avoid redundant setStyle() calls.
  String? _appliedStyle;

  /// The style the platform view was created with; see the same field on
  /// `MapScreen`. A redundant setStyle costs iOS its style-loaded event, and
  /// with it the markers and the track.
  String? _mapInitStyle;

  AppSettingsProvider? _settingsProvider;

  /// Style the marker images are registered against, and the style a pass is
  /// rasterizing for. The first is committed only once the images are in, or an
  /// aborted pass would block every retry.
  StyleController? _markerImageStyle;
  StyleController? _markerImagePassStyle;

  /// Size of the map box, from the `LayoutBuilder` in `build`.
  Size? _layoutSize;

  /// Camera the platform view was created with; read on that one build only.
  (Geographic, double)? _initCamera;

  /// Box size the last fit was issued for; null while none has run. The native
  /// fit uses the native view's size, so a new size needs a new fit.
  Size? _fittedSize;

  /// Serial of the running fit; a superseded fit's verification does nothing.
  int _fitSerial = 0;

  /// Corrections applied to the current fit, capped so a route that cannot fit
  /// (minZoom) does not loop.
  int _fitCorrections = 0;
  static const int _maxFitCorrections = 2;

  /// Overflow factor tolerated before correcting: 2 % of the route span.
  static const double _fitTolerance = 1.02;

  /// Whether the style question is settled; see the same flag on `MapScreen`.
  /// `MapOptions.initStyle` is read only on the first build, so a map created
  /// before the PMTiles style exists would visibly swap from OSM.
  bool _styleResolved = false;

  static const String _startImageId = 'ovms-trip-start';
  static const String _endImageId = 'ovms-trip-end';
  static const String _currentImageId = 'ovms-trip-current';

  /// Marker glyphs are rasterized at 3x their on-screen size and scaled down
  /// via icon-size to stay sharp on high-density displays.
  static const double _markerImagePx = 120;
  static const double _markerScreenPx = 40;

  static Geographic _geo(latlong.LatLng p) =>
      Geographic(lon: p.longitude, lat: p.latitude);

  String get _activeStyle => _protomapsStyleJson ?? osmRasterStyleJson;

  /// Brightness the current style JSON was built for.
  Brightness? _styleBrightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = context.read<AppSettingsProvider>();
    if (_settingsProvider != settings) {
      _settingsProvider?.removeListener(_onSettingsChanged);
      _settingsProvider = settings;
      settings.addListener(_onSettingsChanged);
    }
    // The style is applied imperatively, so a day/night flip has to re-request
    // it. Also covers the first load (runs right after initState).
    final brightness = Theme.of(context).brightness;
    if (brightness != _styleBrightness) {
      _styleBrightness = brightness;
      // Only before the first build can initStyle be influenced; a cache hit
      // here avoids the style swap.
      final cached = cachedProtomapsStyleJson(settings, brightness);
      if (cached != null) {
        _protomapsStyleJson = cached;
        _styleResolved = true;
      } else if (!protomapsConfigured(settings)) {
        _styleResolved = true;
      }
      _styleSync.update(settings, brightness);
    }
  }

  @override
  void didUpdateWidget(covariant TripRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!RouteFraming.sameRoute(oldWidget.points, widget.points)) {
      _trackRevision++;
    }
    // A running trip is re-read every 30 s, each read a new list. Re-frame only
    // while the camera is still this widget's, not one the user has zoomed.
    if (_framing.refitsFor(oldWidget.points, widget.points)) {
      _fittedSize = null;
      _fitCorrections = 0;
      _fitBounds();
    }
  }

  /// Whose camera it is, and so whether a new route re-frames it.
  final RouteFraming _framing = RouteFraming();

  final CameraMoveAttribution _moves = CameraMoveAttribution();

  void _onMapEvent(MapEvent event) {
    if (event case MapEventStartMoveCamera(:final reason)
        when _moves.isUserMove(reason)) {
      _framing.userMoved();
    }
  }

  @override
  void dispose() {
    _settingsProvider?.removeListener(_onSettingsChanged);
    _styleSync.dispose();
    super.dispose();
  }

  void _onSettingsChanged() {
    final brightness = _styleBrightness;
    if (!mounted || brightness == null) return;
    _styleSync.update(context.read<AppSettingsProvider>(), brightness);
  }

  /// The newest style load settled: the Protomaps style, or null for OSM.
  void _onStyleBuilt(String? style) {
    if (!mounted) return;
    _protomapsStyleJson = style;
    _styleResolved = true;
    _applyActiveStyle();
  }

  void _onStyleFailed(Object error) {
    // Falls back to the OSM raster style.
    appLog('TripRouteMap: failed to open PMTiles archive: $error');
    if (!mounted) return;
    _protomapsStyleJson = null;
    _styleResolved = true;
    _applyActiveStyle();
  }

  /// Applies the style for the current settings. `setStyle` keeps the camera
  /// and re-applies the declarative annotation layers once the style loaded.
  void _applyActiveStyle() {
    if (!mounted) return;
    final style = _activeStyle;
    if (style == _appliedStyle) return;
    final controller = _controller;
    if (controller != null) {
      _appliedStyle = style;
      // setStyle releases the old native style handle; calling into it (e.g.
      // addImage) segfaults in release builds. Invalidate now; onStyleLoaded
      // delivers the new controller.
      _styleController = null;
      controller.setStyle(style);
    }
    // No controller yet: leave _appliedStyle unset so onMapCreated applies the
    // style.
    setState(() {});
  }

  /// Frames the whole route.
  ///
  /// Runs once per map box size and again when that changes (rotation, split
  /// screen, a style load before the view was measured): the native fit uses
  /// the native view's own size, so a stale one leaves route off screen.
  void _fitBounds({bool force = false}) {
    final points = widget.points;
    if (!mounted || points.isEmpty) return;
    final controller = _controller;
    // No camera to move before the first style load; onStyleLoaded repeats the
    // call.
    if (controller == null || _styleController == null) return;
    final size = _layoutSize;
    if (size == null || size.isEmpty || !size.isFinite) return;
    if (!force) {
      if (_fittedSize == size) return;
      _fitCorrections = 0;
    }
    _fittedSize = size;
    // The camera is this widget's again, after a new box size too.
    _framing.fitIssued();
    final padding = _fitPaddingFor(size);
    final bounds = LngLatBounds.fromPoints(points.map(_geo).toList());
    if (MapCameraFit.isPointLike(bounds)) {
      // Fitting a zero-sized box is undefined; the platforms answer with
      // maximum zoom.
      _moves.ownMoveStarted(TripRouteMap._fitDuration);
      controller.animateCamera(
        center: MapCameraFit.center(bounds),
        zoom: _pointZoom,
        nativeDuration: TripRouteMap._fitDuration,
      ).ignore(); // fails when a newer move cancels it
      return;
    }
    _moves.ownMoveStarted(TripRouteMap._fitDuration);
    controller.fitBounds(
      bounds: bounds,
      padding: padding,
      nativeDuration: TripRouteMap._fitDuration,
    );
    _verifyFit(bounds, size, padding);
  }

  /// The fit padding, at most a sixth of the shorter side, so a small preview
  /// box keeps space for the route.
  static EdgeInsets _fitPaddingFor(Size size) =>
      EdgeInsets.all(math.min(TripRouteMap._fitPadding, size.shortestSide / 6));

  /// Checks after the animation whether the route is inside the viewport and
  /// zooms out by the shortfall if not.
  ///
  /// Compares the route's span with the visible span, so it does not depend on
  /// how a platform turns bounds into a zoom level.
  void _verifyFit(LngLatBounds bounds, Size size, EdgeInsets padding) {
    final serial = ++_fitSerial;
    Future.delayed(
        TripRouteMap._fitDuration + const Duration(milliseconds: 150), () {
      if (!mounted || serial != _fitSerial) return;
      if (_fitCorrections >= _maxFitCorrections) return;
      // The user touched the map during the fit: do not take the camera back.
      if (!_framing.mayCorrect) return;
      final controller = _controller;
      if (controller == null || _styleController == null) return;

      final double zoom;
      final LngLatBounds visible;
      try {
        zoom = controller.getCamera().zoom;
        visible = controller.getVisibleRegion();
      } catch (e) {
        appLog('TripRouteMap: cannot read camera for fit check: $e');
        return;
      }

      final overflow = MapCameraFit.overflow(bounds, visible, size, padding);
      if (overflow <= _fitTolerance) return;
      _fitCorrections++;
      _moves.ownMoveStarted(TripRouteMap._fitDuration);
      controller.animateCamera(
        center: MapCameraFit.center(bounds),
        zoom: (zoom - math.log(overflow) / math.ln2)
            .clamp(TripRouteMap._minZoom, TripRouteMap._maxZoom),
        nativeDuration: TripRouteMap._fitDuration,
      ).ignore();
      _verifyFit(bounds, size, padding);
    });
  }

  /// Zoom for a point-like route: street level, not the platforms' maximum.
  static const double _pointZoom = 15.0;

  /// Center and zoom framing the whole route in a box of [size], or null
  /// without a route. Only needs to be close: the native fit refines it and
  /// `_verifyFit` corrects it.
  (Geographic, double)? _initialCamera(Size size) {
    final points = widget.points;
    if (points.isEmpty) return null;
    final bounds = LngLatBounds.fromPoints(points.map(_geo).toList());
    if (MapCameraFit.isPointLike(bounds)) {
      return (MapCameraFit.center(bounds), _pointZoom);
    }
    final zoom = MapCameraFit.zoomFor(
      bounds,
      size,
      _fitPaddingFor(size),
      minZoom: TripRouteMap._minZoom,
      maxZoom: TripRouteMap._maxZoom,
    );
    if (zoom == null) return null;
    return (MapCameraFit.center(bounds), zoom);
  }

  /// Rasterizes the start/finish markers as style images for the native symbol
  /// layer. Must rerun after every style load: setStyle discards all images.
  Future<void> _registerMarkerImages() async {
    final style = _styleController;
    if (style == null ||
        !mounted ||
        identical(_markerImageStyle, style) ||
        // A pass for this style is already running. One for an older style does
        // not block; its staleness check aborts it.
        identical(_markerImagePassStyle, style)) {
      return;
    }

    _markerImagePassStyle = style;
    try {
      // The style is gone: abort without committing. onStyleLoaded of the
      // replacement starts a fresh pass.
      if (!await _addMarkerImage(style,
          id: _startImageId,
          icon: Icons.flag_rounded,
          color: AppColors.success)) {
        return;
      }
      if (!await _addMarkerImage(style,
          id: _endImageId,
          icon: Icons.sports_score_rounded,
          color: AppColors.danger)) {
        return;
      }
      if (!await _addMarkerImage(style,
          id: _currentImageId,
          icon: Icons.directions_car_rounded,
          color: AppColors.accentPrimary)) {
        return;
      }
      _markerImageStyle = style;
    } finally {
      if (identical(_markerImagePassStyle, style)) _markerImagePassStyle = null;
    }
    // The annotation layers may have been applied while the images were still
    // rasterizing; rebuild so the symbols resolve their icons.
    if (mounted) setState(() {});
  }

  /// Paints a colored circle with a white glyph into a style image. False when
  /// the style was replaced meanwhile: registering against a released native
  /// handle crashes release builds.
  Future<bool> _addMarkerImage(
    StyleController style, {
    required String id,
    required IconData icon,
    required Color color,
  }) async {
    const double size = _markerImagePx;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(size / 2, size / 2);
    // Leave room for the drop shadow.
    const radius = size / 2 - size * 0.08;
    canvas.drawCircle(
      center.translate(0, size * 0.02),
      radius,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, size * 0.04),
    );
    canvas.drawCircle(center, radius, Paint()..color = color);

    // Drawn as text, like `DynamicIcon`, to avoid a non-const IconData for
    // runtime codepoints.
    final tp = TextPainter(textDirection: TextDirection.ltr)
      ..text = TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          inherit: false,
          letterSpacing: 0,
          fontSize: size * 0.6,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: Colors.white,
          height: 1.0,
        ),
      )
      ..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));

    final picture = recorder.endRecording();
    final ui.Image image;
    try {
      image = await picture.toImage(
          _markerImagePx.toInt(), _markerImagePx.toInt());
    } finally {
      picture.dispose();
    }
    final ByteData? byteData;
    try {
      byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    } finally {
      image.dispose();
    }
    if (byteData == null) return false;
    // Must stay after the last await, so nothing can invalidate the style
    // between check and call.
    if (!mounted || !identical(_styleController, style)) return false;
    try {
      await style.addImage(id, byteData.buffer.asUint8List());
    } catch (e) {
      // Style torn down under the call: abort uncommitted, the next pass
      // retries.
      appLog('TripRouteMap: adding style image $id failed: $e');
      return false;
    }
    return true;
  }

  /// Track and end markers, in draw order.
  ///
  /// Fixed length and order: the plugin identifies layers and sources by list
  /// position, so an omitted entry would recreate every layer behind it. A
  /// layer with nothing to show carries an empty feature list.
  List<Layer> _buildAnnotationLayers() {
    final points = widget.points;
    // Never create a symbol layer whose `icon-image` is not registered yet:
    // MapLibre records the miss per tile, and later tiles keep skipping the
    // icon. The layers are built right after `onStyleLoaded`, so the marker
    // layers stay empty and image-less until the registration pass commits; its
    // `setState` re-adds them.
    final markersReady = _markerImageStyle != null &&
        identical(_markerImageStyle, _styleController);

    return [
      PolylineLayer(
        polylines: _track.of(
            _trackRevision, TripRouteMap._trackColor, () => points),
        color: TripRouteMap._trackColor,
        width: TripRouteMap._trackWidth,
      ),
      // Markers last so they render above the track.
      MarkerLayer(
        points: _startPoint
            .of(markersReady && points.isNotEmpty ? points.first : null),
        iconImage: markersReady ? _startImageId : null,
        iconSize: _markerScreenPx / _markerImagePx,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      MarkerLayer(
        points:
            _endPoint.of(markersReady && points.isNotEmpty ? points.last : null),
        iconImage: markersReady
            ? (widget.inProgress ? _currentImageId : _endImageId)
            : null,
        iconSize: _markerScreenPx / _markerImagePx,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.points.isNotEmpty
        ? widget.points.first
        : const latlong.LatLng(51.5, -0.09);

    if (!_styleResolved) {
      // Cold open only; see `MapScreen`. Avoids flashing the raster map first.
      return ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    // Retries a registration pass aborted by a style swap; a no-op once the
    // images are in.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _registerMarkerImages();
    });

    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest;
      if (size != _layoutSize) {
        _layoutSize = size;
        // Post-frame: the platform view takes this size with the current frame,
        // and the native fit reads it back.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fitBounds();
        });
      }
      return _buildMap(size, start);
    });
  }

  Widget _buildMap(Size size, latlong.LatLng start) {
    // Frames the route from the first frame, instead of opening on the start
    // point and animating out. Computed once, like initStyle: the native map
    // reads it only on creation.
    final camera = _initCamera ??= _initialCamera(size) ??
        (_geo(start), widget.points.isEmpty ? 5.0 : 12.0);

    // Fingers on the map, for [CameraMoveAttribution]. Flutter hit-tests a
    // platform view before forwarding the pointer, so this sees every touch.
    return Listener(
      onPointerDown: (e) => _moves.pointerDown(e.pointer),
      onPointerUp: (e) => _moves.pointerUp(e.pointer),
      onPointerCancel: (e) => _moves.pointerUp(e.pointer),
      child: MapLibreMap(
        options: MapOptions(
          // Pinned on the build that creates the platform view, the only one
          // whose value the native map reads.
          initStyle: _mapInitStyle ??= _activeStyle,
          initCenter: camera.$1,
          initZoom: camera.$2,
          minZoom: TripRouteMap._minZoom,
          maxZoom: TripRouteMap._maxZoom,
        ),
        onMapCreated: (c) {
          _controller = c;
          // The map already shows the style it was created with. Re-applying
          // the identical one makes iOS drop the style-loaded event.
          _appliedStyle = _mapInitStyle;
          // Catch up on a style finished after the platform view was created.
          // Post-frame: setStyle is unsafe inside the view's creation path.
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _applyActiveStyle());
        },
        onStyleLoaded: (style) {
          if (!mounted) return;
          _styleController = style;
          // setStyle discards all images; the new style has none registered.
          _registerMarkerImages();
          _fitBounds();
        },
        onEvent: _onMapEvent,
        layers: _buildAnnotationLayers(),
        children: const [MapAttribution()],
      ),
    );
  }
}

/// Whose camera the route map shows: the widget's own fit, or one the user has
/// panned or zoomed. Only the widget's own is re-framed when the route grows or
/// corrected after a fit; any fit the widget issues takes it back.
@visibleForTesting
class RouteFraming {
  bool _userMoved = false;

  bool get userMovedCamera => _userMoved;

  /// A user gesture took the camera.
  void userMoved() => _userMoved = true;

  /// The widget issued a fit of its own.
  void fitIssued() => _userMoved = false;

  /// Whether a fit's follow-up correction may still move the camera.
  bool get mayCorrect => !_userMoved;

  /// Whether [next] replacing [previous] re-frames the map.
  bool refitsFor(List<latlong.LatLng> previous, List<latlong.LatLng> next) =>
      !sameRoute(previous, next) && !_userMoved;

  /// Whether two point lists describe the same route. Ends and length are
  /// enough: points are only ever appended to a running trip.
  static bool sameRoute(List<latlong.LatLng> a, List<latlong.LatLng> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    if (a.isEmpty) return true;
    return a.first == b.first && a.last == b.last;
  }
}

/// Tells the user's camera moves from the map's own.
///
/// The change reason alone cannot: maplibre_ios reports
/// `MLNCameraChangeReasonTransitionCancelled` as [CameraChangeReason.apiGesture],
/// so a fit cut short by the next one looks like a gesture. While one of the
/// map's own moves is animating, a gesture therefore counts only with a pointer
/// down; outside it always counts, as a double tap zooms after the finger lifts.
@visibleForTesting
class CameraMoveAttribution {
  CameraMoveAttribution({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// Added to an animation's length: the platform reports a cancelled
  /// transition after the call that cancelled it.
  static const Duration settle = Duration(milliseconds: 150);

  final Set<int> _pointers = {};
  DateTime? _ownMoveUntil;

  /// The map is about to move its own camera. Call before the platform call,
  /// which is what cancels the previous move.
  void ownMoveStarted(Duration animation) {
    final until = _clock().add(animation + settle);
    final current = _ownMoveUntil;
    if (current == null || until.isAfter(current)) _ownMoveUntil = until;
  }

  void pointerDown(int pointer) => _pointers.add(pointer);
  void pointerUp(int pointer) => _pointers.remove(pointer);

  /// Whether a camera move starting for [reason] is the user's.
  bool isUserMove(CameraChangeReason reason) {
    if (reason != CameraChangeReason.apiGesture) return false;
    if (_pointers.isNotEmpty) return true;
    final until = _ownMoveUntil;
    return until == null || !_clock().isBefore(until);
  }
}
