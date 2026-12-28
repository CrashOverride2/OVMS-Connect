import 'dart:async';
import 'dart:collection';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as latlong;

import 'package:ovms_connect/core/api/charge_log_api_service.dart';
import 'package:ovms_connect/core/api/route_api_service.dart';
import 'package:ovms_connect/core/models/route_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider_base.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart' show OvmsMqttState;
import 'package:ovms_connect/core/services/routing_availability_service.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/auto_zoom.dart';
import 'package:ovms_connect/core/utils/charge_sites.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart'
    show localizeApiError;

/// Routing profile offered in the route options sheet.
enum MapRouteProfile {
  car,
  bike,
  foot;

  String get valhallaCosting => switch (this) {
        MapRouteProfile.car => 'auto',
        MapRouteProfile.bike => 'bicycle',
        MapRouteProfile.foot => 'pedestrian',
      };

  IconData get icon => switch (this) {
        MapRouteProfile.car => Icons.directions_car_rounded,
        MapRouteProfile.bike => Icons.directions_bike_rounded,
        MapRouteProfile.foot => Icons.directions_walk_rounded,
      };

  String labelOf(AppLocalizations l10n) => switch (this) {
        MapRouteProfile.car => l10n.map_routeProfileCar,
        MapRouteProfile.bike => l10n.map_routeProfileBike,
        MapRouteProfile.foot => l10n.map_routeProfileWalk,
      };

  /// Base off-route distance before a reroute is considered.
  double get offRouteBaseThresholdM => switch (this) {
        MapRouteProfile.car => 100.0,
        MapRouteProfile.bike => 60.0,
        MapRouteProfile.foot => 40.0,
      };
}

/// Everything [MapFeatureController] needs from the screen that hosts it.
///
/// The host moves the camera and resolves localization, providers and snackbars,
/// so the controller holds no map engine type and no [BuildContext].
abstract class MapFeatureHost {
  /// False once the hosting [State] is disposed. Every async continuation in
  /// the controller checks it before touching the host.
  bool get isHostMounted;

  /// Whether the hosting screen is on view. False for a mounted but hidden tab,
  /// whose build, and so [updateVehicleState], does not run (see
  /// [MapFeatureController.init]).
  bool get isHostVisible;

  AppLocalizations get l10n;
  AppSettingsProvider get settings;
  OvmsDataProvider get ovms;

  /// Shows a transient message (snackbar) to the user.
  void showMessage(String message);

  /// True once the renderer has a usable camera.
  bool get isMapReady;

  /// Current camera center/zoom, or null before the map is ready.
  latlong.LatLng? get cameraCenter;
  double? get cameraZoom;

  /// Zoom the screen last committed. Unlike [cameraZoom] it is the *target* of
  /// a running follow animation, so chained GPS fixes don't ratchet the zoom.
  double get viewZoom;

  /// Center the screen was opened on (e.g. a charge point deep link), or null
  /// if the screen picks its own.
  latlong.LatLng? get initialCenter;

  /// Runs before the grouped charge sites are shown, so a renderer can prepare
  /// resources (MapLibre registers its symbol images here; a marker without one
  /// has no icon).
  Future<void> prepareChargeSites(List<ChargeSite> sites);

  void moveCamera(latlong.LatLng center, {double? zoom});

  /// Follows a GPS fix: animates over about one GPS interval, snaps if the
  /// target is far away. [bearing] rotates the map course-up; null keeps the
  /// current rotation.
  void animateCameraToFix(latlong.LatLng center, double zoom, {double? bearing});

  /// Back to north-up.
  void resetBearing();

  void fitBounds(List<latlong.LatLng> points, {double minZoom = 3.0});
}

/// Requests a route: [RouteApiService.getRoute], or a test's own.
typedef MapRouteRequest = Future<RouteResult> Function({
  required String server,
  required latlong.LatLng start,
  required latlong.LatLng end,
  required String costing,
  required String localeCode,
});

/// Charge points, routing, turn-by-turn navigation and location tracking for
/// the map screens; rendering and camera control stay in [MapFeatureHost].
/// Every state change notifies, so hosts listen instead of copying fields.
class MapFeatureController extends ChangeNotifier {
  MapFeatureController({
    required this.host,
    @visibleForTesting ChargeLogApiService? chargeLogApi,
    @visibleForTesting MapRouteRequest? requestRoute,
    @visibleForTesting Future<latlong.LatLng?> Function()? locatePhone,
  })  : _chargeLogApiService = chargeLogApi ?? ChargeLogApiService(),
        _requestRoute = requestRoute ?? _requestRouteFromServer,
        _locatePhoneOverride = locatePhone;

  final MapFeatureHost host;
  final ChargeLogApiService _chargeLogApiService;
  final MapRouteRequest _requestRoute;

  /// The phone's position for a route's start: null when location access was
  /// refused (already shown), an error when no fix came.
  final Future<latlong.LatLng?> Function()? _locatePhoneOverride;

  static Future<RouteResult> _requestRouteFromServer({
    required String server,
    required latlong.LatLng start,
    required latlong.LatLng end,
    required String costing,
    required String localeCode,
  }) =>
      RouteApiService.getRoute(
        server: server,
        start: start,
        end: end,
        costing: costing,
        localeCode: localeCode,
      );

  /// Longest trail kept, phone and vehicle alike (about a working day of
  /// driving). Trails are queues because a full one drops its oldest point on
  /// every fix.
  static const int _maxTrailPoints = 5000;

  /// Minimum distance in metres between vehicle trail points. Filters the GPS
  /// jitter of a parked car, which would push the drive out of the trail.
  static const double _vehicleTrailMinStepM = 10;

  bool _disposed = false;

  bool _initialCameraMoveAttempted = false;
  bool _userHasInteracted = false;
  bool _suppressAutoRecentering = false;

  bool get initialCameraMoveAttempted => _initialCameraMoveAttempted;
  bool get userHasInteracted => _userHasInteracted;

  /// Set by screens opened on an explicit position, which recentering on the
  /// vehicle would leave.
  set suppressAutoRecentering(bool value) => _suppressAutoRecentering = value;

  /// Recenter button: re-arms the one-shot initial camera move and runs it.
  void recenter() {
    _initialCameraMoveAttempted = false;
    _userHasInteracted = false;
    _suppressAutoRecentering = false;
    notifyListeners();
    attemptInitialCameraMove();
  }

  final ListQueue<latlong.LatLng> _vehicleTrailPoints = ListQueue();
  final ListQueue<latlong.LatLng> _phoneTrailPoints = ListQueue();

  /// Change counters of the three polylines, so a renderer re-sends their
  /// geometry (up to [_maxTrailPoints] points) only when a line changed.
  int _vehicleTrailRevision = 0;
  int _phoneTrailRevision = 0;
  int _routeRevision = 0;
  int get vehicleTrailRevision => _vehicleTrailRevision;
  int get phoneTrailRevision => _phoneTrailRevision;
  int get routeRevision => _routeRevision;
  latlong.LatLng? _vehiclePosition;
  latlong.LatLng? _phonePosition;
  double? _phoneHeading;
  double? _vehicleHeading;
  String? _activeVehicleId;

  /// The trails, as copies: read them when the matching revision moved, not on
  /// every build.
  List<latlong.LatLng> get vehicleTrailPoints =>
      List.unmodifiable(_vehicleTrailPoints);
  List<latlong.LatLng> get phoneTrailPoints =>
      List.unmodifiable(_phoneTrailPoints);
  latlong.LatLng? get vehiclePosition => _vehiclePosition;
  latlong.LatLng? get phonePosition => _phonePosition;

  /// Compass heading of the phone in degrees, or null while stationary.
  double? get phoneHeading => _phoneHeading;

  /// Driving direction of the vehicle in degrees while it is followed and
  /// moving, else null. When set, screens draw a direction arrow and the camera
  /// turns course-up.
  double? get vehicleHeading => _vehicleHeading;

  StreamSubscription<Position>? _phoneLocationSubscription;
  Position? _lastStreamPosition;
  bool _isTrackingPhoneLocation = false;
  bool _isGettingPhoneLocation = false;
  bool _isTrackingVehicleLocation = false;

  /// The permission request under way, shared by all callers: the plugin
  /// refuses a second one while one is open (e.g. on a double tap).
  Future<bool>? _permissionRequest;

  /// Speed-driven zoom, shared by both follows since only one runs at a time.
  final AutoZoomTracker _autoZoom = AutoZoomTracker();

  /// Set when the user zooms or pans while a follow keeps running (only during
  /// navigation), so auto zoom does not undo it on the next fix.
  bool _autoZoomSuspended = false;

  bool get isTrackingPhoneLocation => _isTrackingPhoneLocation;
  bool get isGettingPhoneLocation => _isGettingPhoneLocation;
  bool get isTrackingVehicleLocation => _isTrackingVehicleLocation;

  bool get _autoZoomEnabled =>
      !_autoZoomSuspended && host.isHostMounted && host.settings.mapAutoZoom;

  /// Follow zoom for [speedKmh], or null when auto zoom is off, suspended or
  /// has no speed yet; the caller then keeps its own zoom.
  double? _autoZoomFor(double? speedKmh) {
    if (!_autoZoomEnabled) return null;
    return _autoZoom.update(speedKmh, host.settings.autoZoomCurve);
  }

  /// Re-arms auto zoom for a new follow, dropping the previous one's speed and
  /// suspension.
  void _restartAutoZoom() {
    _autoZoomSuspended = false;
    _autoZoom.reset();
  }

  List<ChargeSite> _chargeSites = [];
  bool _showChargePoints = false;
  bool _isLoadingChargePoints = false;

  /// Serial of the charge point load whose answer counts. Advanced by every
  /// load, by hiding the points and by a vehicle switch, so a late answer
  /// cannot show another car's places or points the user just hid.
  int _chargeRequest = 0;

  /// The places of the loaded sessions, busiest first, independent of zoom
  /// ([groupChargeSites]). A view, since the list is replaced, never mutated.
  List<ChargeSite> get chargeSites => UnmodifiableListView(_chargeSites);
  bool get showChargePoints => _showChargePoints;
  bool get isLoadingChargePoints => _isLoadingChargePoints;

  bool _isLoadingRoute = false;

  /// Serial of the route request whose answer counts (see [fetchRoute]).
  int _routeRequest = 0;
  List<latlong.LatLng> _routePoints = [];
  List<RouteManeuver> _maneuvers = [];
  MapRouteProfile _selectedRouteProfile = MapRouteProfile.car;
  OvmsMqttState? _lastConnectionStatus;

  bool _isNavigating = false;
  int _currentManeuverIndex = 0;
  double _distanceToNextManeuverM = 0.0;
  double _totalRemainingM = 0.0;
  double _remainingTimeS = 0.0;
  bool _isRerouting = false;
  DateTime? _lastRerouteTime;
  int _offRouteCount = 0;

  // Route geometry caches, rebuilt per fetched route.
  // _routeCumulativeM[i] = distance in meters from route start to point i.
  List<double> _routeCumulativeM = [];
  // _maneuverTimeSuffixS[i] = summed travel time of maneuvers i..end.
  List<double> _maneuverTimeSuffixS = [];
  double _routeTotalM = 0.0;
  // Anchor for the windowed route-matching search (monotonic progress).
  int _lastRouteSegmentIndex = 0;

  /// Provider holding the navigation wakelock. Captured on start so [dispose]
  /// can release it without a live host.
  AppSettingsProvider? _wakelockOwner;

  bool get isLoadingRoute => _isLoadingRoute;
  // Views, not copies: the lists are replaced, never mutated, and are read on
  // every rebuild.
  List<latlong.LatLng> get routePoints => UnmodifiableListView(_routePoints);
  List<RouteManeuver> get maneuvers => UnmodifiableListView(_maneuvers);
  bool get hasRoute => _routePoints.isNotEmpty;
  MapRouteProfile get selectedRouteProfile => _selectedRouteProfile;
  bool get isNavigating => _isNavigating;
  bool get isRerouting => _isRerouting;
  double get distanceToNextManeuverM => _distanceToNextManeuverM;
  double get totalRemainingM => _totalRemainingM;
  double get remainingTimeS => _remainingTimeS;

  /// The maneuver the navigation panel shows: the UPCOMING one (index + 1), or
  /// the arrive instruction after the last turn.
  RouteManeuver? get displayedManeuver {
    if (_maneuvers.length < 2) return null;
    return _currentManeuverIndex + 1 < _maneuvers.length
        ? _maneuvers[_currentManeuverIndex + 1]
        : _maneuvers.last;
  }

  /// Whether the server is a PyOVMS server, which provides the trip and charge
  /// log APIs. Independent of the direct WiFi link, which only changes the
  /// transport to the module.
  bool get showTripsButton => ServerProfile.isPyovms.value;

  /// The provider listened to while the host is off screen; held so [dispose]
  /// can unsubscribe without the host.
  OvmsDataProvider? _ovms;

  /// Delays the off-screen trail read by the provider's coalescing window.
  /// Latitude and longitude are two messages and the provider notifies for the
  /// first at once, which would pair a new latitude with the old longitude.
  Timer? _offScreenTrailTimer;

  void init() {
    RoutingAvailabilityService.server.addListener(_onRoutingAvailabilityChanged);
    ServerProfile.isPyovms.addListener(_onRoutingAvailabilityChanged);
    _ovms = host.ovms..addListener(_onOvmsChangedOffScreen);
  }

  /// Keeps the vehicle trail growing while the host is a hidden tab, whose
  /// build (and so [updateVehicleState]) does not run.
  ///
  /// Records without notifying, since the rebuild on becoming visible draws the
  /// trail. Also makes the initial camera move, so the map is already framed
  /// when the tab opens.
  void _onOvmsChangedOffScreen() {
    if (_disposed || !host.isHostMounted || host.isHostVisible) return;
    _offScreenTrailTimer ??= Timer(
        OvmsDataProviderBase.notifyCoalesceWindow, _recordOffScreenPosition);
  }

  void _recordOffScreenPosition() {
    _offScreenTrailTimer = null;
    final provider = _ovms;
    if (_disposed || provider == null || !host.isHostMounted) return;
    // The tab was opened meanwhile: its build records from here on.
    if (host.isHostVisible) return;
    _recordVehiclePosition(
        provider.activeVehicle?.id, vehicleLatLngFrom(provider));
    if (!_initialCameraMoveAttempted) attemptInitialCameraMove();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_isNavigating) {
      _wakelockOwner?.setNavigationWakelock(false);
    }
    RoutingAvailabilityService.server
        .removeListener(_onRoutingAvailabilityChanged);
    ServerProfile.isPyovms.removeListener(_onRoutingAvailabilityChanged);
    _ovms?.removeListener(_onOvmsChangedOffScreen);
    _offScreenTrailTimer?.cancel();
    _phoneLocationSubscription?.cancel();
    _chargeLogApiService.dispose();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  /// The routing probe and the server type decide which FABs show, so they
  /// follow a server switch.
  void _onRoutingAvailabilityChanged() => notifyListeners();

  void handleConnectionStatusChange(OvmsMqttState status) {
    if (status == _lastConnectionStatus) return;
    _lastConnectionStatus = status;
    if (status == OvmsMqttState.connected) {
      // No-op unless the server config changed or an earlier probe had no
      // network.
      RoutingAvailabilityService.ensureChecked();
    }
    // No teardown on other states: routing depends on the configured server,
    // not the MQTT session, and a reconnect would otherwise drop a drawn route.
    // Direct mode hides the FAB anyway.
  }

  /// Reads a numeric metric, which may arrive as a number or a string.
  static double? _numericMetric(OvmsDataProvider provider, String topic) {
    final raw = provider.getMetric(topic);
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw);
    return null;
  }

  /// Vehicle position from the GPS metrics, or null without a usable fix
  /// (missing, unparsable or 0/0).
  static latlong.LatLng? vehicleLatLngFrom(OvmsDataProvider provider) {
    final lat = _numericMetric(provider, constants.topicVPLatitude);
    final lon = _numericMetric(provider, constants.topicVPLongitude);
    if (lat == null || lon == null) return null;
    if (lat.abs() < 0.1 && lon.abs() < 0.1) return null;
    return latlong.LatLng(lat, lon);
  }

  /// Below this speed the reported course is GPS noise and would spin the arrow
  /// and the map. OVMS reports km/h regardless of the app's unit system.
  static const double _vehicleMovingSpeedKmh = 3.0;

  /// Ground speed in km/h, or null when the module reports none. Prefers the
  /// GPS speed, which every module has; v/p/speed comes from the ECU and is
  /// missing on some vehicles.
  static double? vehicleSpeedKmhFrom(OvmsDataProvider provider) {
    final speed = _numericMetric(provider, constants.topicVPGpsSpeed) ??
        _numericMetric(provider, constants.topicVPSpeed);
    if (speed == null || !speed.isFinite || speed < 0) return null;
    return speed;
  }

  /// Driving direction of the vehicle, or null while it stands or reports no
  /// usable course.
  static double? vehicleHeadingFrom(OvmsDataProvider provider) {
    final speed = vehicleSpeedKmhFrom(provider);
    if (speed == null || speed < _vehicleMovingSpeedKmh) return null;

    final direction = _numericMetric(provider, constants.topicVPDirection);
    if (direction == null || !direction.isFinite || direction < 0) return null;
    return direction % 360;
  }

  /// Post-frame vehicle update: marker position, trail, tracking camera and
  /// auto-recentering.
  void updateVehicleState(OvmsDataProvider provider) {
    if (!host.isHostMounted) return;

    final vehiclePos = vehicleLatLngFrom(provider);
    // Only needed while following; otherwise it would just rotate the marker.
    final heading =
        _isTrackingVehicleLocation ? vehicleHeadingFrom(provider) : null;
    // Likewise: only drives the zoom of a running follow.
    final speedKmh =
        _isTrackingVehicleLocation ? vehicleSpeedKmhFrom(provider) : null;
    bool changed =
        _recordVehiclePosition(provider.activeVehicle?.id, vehiclePos);
    // Follow only on real updates: restarting the animation on every rebuild
    // would keep the camera one interpolation behind.
    bool followTargetChanged = false;

    if (_vehiclePosition != vehiclePos) {
      _vehiclePosition = vehiclePos;
      changed = true;
      followTargetChanged = true;
    }
    if (_vehicleHeading != heading) {
      _vehicleHeading = heading;
      changed = true;
      followTargetChanged = true;
    }

    // Camera before the notification: the direction arrow is drawn against the
    // rotation the camera is heading for, known only after this call.
    _moveCameraForVehicleUpdate(
        vehiclePos, heading, speedKmh, followTargetChanged);

    if (changed) notifyListeners();
  }

  /// Extends the vehicle trail by a fix, starting a new trail on a vehicle
  /// switch. Returns whether anything changed. Shared by the build path and the
  /// off-screen listener.
  bool _recordVehiclePosition(String? vehicleId, latlong.LatLng? vehiclePos) {
    bool changed = false;
    if (vehicleId != _activeVehicleId) {
      _activeVehicleId = vehicleId;
      _vehicleTrailPoints.clear();
      _forgetVehicleFeatures();
      changed = true;
    }
    if (vehiclePos != null &&
        (_vehicleTrailPoints.isEmpty ||
            const latlong.Distance().as(latlong.LengthUnit.Meter,
                    _vehicleTrailPoints.last, vehiclePos) >=
                _vehicleTrailMinStepM)) {
      _vehicleTrailPoints.addLast(vehiclePos);
      if (_vehicleTrailPoints.length > _maxTrailPoints) {
        _vehicleTrailPoints.removeFirst();
      }
      changed = true;
    }
    if (changed) _vehicleTrailRevision++;
    return changed;
  }

  /// Drops the previous vehicle's charge points, route and navigation, and
  /// disowns loads under way. Does not notify: the build path does so for the
  /// switch itself.
  void _forgetVehicleFeatures() {
    _chargeRequest++;
    _showChargePoints = false;
    _isLoadingChargePoints = false;
    _chargeSites = [];
    _cancelRouteRequest();
    if (_routePoints.isNotEmpty || _maneuvers.isNotEmpty) {
      _routePoints = [];
      _routeRevision++;
      _maneuvers = [];
    }
    if (_isNavigating) stopNavigation();
  }

  void _moveCameraForVehicleUpdate(latlong.LatLng? vehiclePos, double? heading,
      double? speedKmh, bool followTargetChanged) {
    if (!host.isMapReady) return;

    if (!_initialCameraMoveAttempted) {
      attemptInitialCameraMove();
    } else if (_isTrackingVehicleLocation && vehiclePos != null) {
      // Course-up while the car moves; while it stands the rotation stays put
      // instead of following GPS noise.
      if (followTargetChanged) {
        host.animateCameraToFix(
            vehiclePos, _autoZoomFor(speedKmh) ?? host.viewZoom,
            bearing: heading);
      }
    } else if (vehiclePos != null &&
        !_isTrackingPhoneLocation &&
        !_isGettingPhoneLocation &&
        !_userHasInteracted &&
        !_showChargePoints &&
        !_suppressAutoRecentering) {
      final currentCenter = host.cameraCenter;
      if (currentCenter != null) {
        const distance = latlong.Distance();
        if (distance(vehiclePos, currentCenter) > 1000) {
          host.moveCamera(vehiclePos, zoom: 15.0);
        }
      }
    }
  }

  /// Moves the camera once onto the vehicle or, lacking a vehicle fix, the
  /// phone.
  void attemptInitialCameraMove() {
    if (!host.isHostMounted || !host.isMapReady || _initialCameraMoveAttempted) {
      return;
    }

    final override = host.initialCenter;
    if (override != null) {
      host.moveCamera(override, zoom: host.viewZoom);
      _initialCameraMoveAttempted = true;
      notifyListeners();
      return;
    }

    final vehiclePos = vehicleLatLngFrom(host.ovms);

    latlong.LatLng? targetCenter;
    double? targetZoom;
    if (vehiclePos != null) {
      targetCenter = vehiclePos;
      targetZoom = 15.0;
    } else if (_phonePosition != null) {
      targetCenter = _phonePosition;
      targetZoom = 16.0;
    }

    if (targetCenter != null && targetZoom != null) {
      host.moveCamera(targetCenter, zoom: targetZoom);
      _initialCameraMoveAttempted = true;
      notifyListeners();
    }
  }

  /// The user panned/zoomed/rotated the map: stop following.
  void handleUserGesture() {
    _userHasInteracted = true;
    // A pinch picks a zoom: auto zoom stays off until the next follow starts.
    _autoZoomSuspended = true;
    // During navigation the location stream must stay alive: only detach the
    // camera, which re-snaps on the next GPS update.
    if (_isTrackingPhoneLocation && !_isNavigating) {
      stopPhoneLocationTracking();
    }
    if (_isTrackingVehicleLocation) {
      // Keep the rotation the user set by hand.
      _disableVehicleTracking(restoreNorth: false);
      notifyListeners();
    }
  }

  void togglePhoneLocationTracking() {
    if (_isTrackingPhoneLocation) {
      stopPhoneLocationTracking();
    } else {
      startPhoneLocationTracking();
    }
  }

  void toggleVehicleLocationTracking() {
    if (!host.isHostMounted) return;
    if (_isTrackingVehicleLocation) {
      _disableVehicleTracking();
    } else {
      _isTrackingVehicleLocation = true;
      _suppressAutoRecentering = false;
      _userHasInteracted = false;
      stopPhoneLocationTracking();
      _restartAutoZoom();
      final vehiclePos = vehicleLatLngFrom(host.ovms);
      if (vehiclePos != null) {
        final currentZoom = host.cameraZoom ?? host.viewZoom;
        host.moveCamera(vehiclePos,
            zoom: _autoZoomFor(vehicleSpeedKmhFrom(host.ovms)) ??
                (currentZoom > 15 ? currentZoom : 16.0));
      }
      // The heading stays null here, so the first post-frame update counts as a
      // change and turns the camera course-up.
    }
    notifyListeners();
  }

  /// Ends the vehicle follow. [restoreNorth] turns the map back north-up; false
  /// when the user just rotated the map themselves.
  void _disableVehicleTracking({bool restoreNorth = true}) {
    if (!_isTrackingVehicleLocation) return;
    _isTrackingVehicleLocation = false;
    _vehicleHeading = null;
    if (restoreNorth &&
        !_isNavigating &&
        host.isHostMounted &&
        host.isMapReady) {
      host.resetBearing();
    }
  }

  /// Whether the phone's location may be read, asking if need be. Concurrent
  /// callers share one request ([_permissionRequest]).
  Future<bool> _checkAndRequestLocationPermissions() =>
      _permissionRequest ??= _askLocationPermission()
          .whenComplete(() => _permissionRequest = null);

  Future<bool> _askLocationPermission() async {
    final l10n = host.l10n;
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (host.isHostMounted) {
        host.showMessage(l10n.map_locationServicesDisabled);
      }
      return false;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (host.isHostMounted) {
          host.showMessage(l10n.map_locationPermissionDenied);
        }
        return false;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      if (host.isHostMounted) {
        host.showMessage(l10n.map_locationPermissionPermanentlyDenied);
      }
      return false;
    }
    return true;
  }

  /// Starts following the phone's location. Completes with false when location
  /// access was refused (already shown).
  Future<bool> startPhoneLocationTracking() async {
    if (!host.isHostMounted) return false;
    if (_isGettingPhoneLocation || _isTrackingPhoneLocation) return true;

    final permissionsGranted = await _checkAndRequestLocationPermissions();
    if (!permissionsGranted || _disposed || !host.isHostMounted) return false;
    // Another start that waited for the same answer got here first.
    if (_isTrackingPhoneLocation) return true;

    _isGettingPhoneLocation = true;
    _isTrackingPhoneLocation = true;
    _disableVehicleTracking();
    _userHasInteracted = false;
    _restartAutoZoom();
    _phoneTrailPoints.clear();
    _phoneTrailRevision++;
    notifyListeners();

    // Not subscribed directly: the tab may have been hidden while the
    // permission request was open.
    _syncPositionStream();
    return true;
  }

  /// Call when [MapFeatureHost.isHostVisible] changed. A phone follow on a
  /// hidden map would cost a GPS fix a second, so its stream pauses; navigation
  /// keeps it, since rerouting and arrival work off screen too.
  void hostVisibilityChanged() => _syncPositionStream();

  /// Runs the position stream exactly while tracking and the host is visible or
  /// navigating.
  void _syncPositionStream() {
    if (_disposed || !host.isHostMounted || !_isTrackingPhoneLocation) return;
    final wanted = _isNavigating || host.isHostVisible;
    final running = _phoneLocationSubscription != null;
    if (wanted && !running) {
      _subscribeToPositionStream();
    } else if (!wanted && running) {
      _phoneLocationSubscription!.cancel();
      _phoneLocationSubscription = null;
    }
  }

  // No foreground service: updates run only while the app is in the foreground
  // (as on iOS). Navigation re-syncs, or reroutes, on the first fix after the
  // app returns.
  LocationSettings _locationSettingsFor() {
    // ~1 Hz fixes without a distance filter: a 10 m filter made the camera move
    // in visible 10 m steps.
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
      );
    }
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 0,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );
  }

  /// (Re)creates the position stream subscription, keeping tracking state and
  /// trail.
  void _subscribeToPositionStream() {
    _phoneLocationSubscription?.cancel();

    final l10n = host.l10n;

    _phoneLocationSubscription = Geolocator.getPositionStream(
      locationSettings: _locationSettingsFor(),
    ).listen((Position position) {
      if (!host.isHostMounted) return;

      if (position.latitude.abs() < 0.1 &&
          position.longitude.abs() < 0.1 &&
          position.accuracy > 1000) {
        return;
      }

      final phoneLatLng = latlong.LatLng(position.latitude, position.longitude);
      _lastStreamPosition = position;

      // Heading is only valid while the phone is moving.
      final newHeading = position.heading;
      final newHasHeading =
          position.speed > 0.5 && newHeading.isFinite && newHeading >= 0;

      // Camera first, so the marker is built against the rotation the camera
      // animates towards.
      bool cameraMoved = false;
      // Geolocator reports m/s, the zoom curve takes km/h. Without a speed (-1
      // on some platforms) the tracker keeps its last value.
      final double? speedKmh =
          position.speed.isFinite && position.speed >= 0
              ? position.speed * 3.6
              : null;
      final double zoom = _autoZoomFor(speedKmh) ??
          (host.viewZoom > 15 ? host.viewZoom : 16.0);
      if (host.isMapReady && (_isTrackingPhoneLocation || _isNavigating)) {
        // Course-up during navigation.
        final double? bearing =
            (_isNavigating && newHasHeading) ? newHeading : null;
        host.animateCameraToFix(phoneLatLng, zoom, bearing: bearing);
        cameraMoved = true;
      }

      bool arrived = false;
      if (_isNavigating) {
        arrived = _updateNavigationState(phoneLatLng, position.accuracy);
      }

      // One notification per GPS fix: marker, trail, camera and nav state.
      _phonePosition = phoneLatLng;
      _phoneHeading = newHasHeading ? newHeading : null;
      // Fixes also arrive while stationary: extend the trail only after real
      // movement.
      if (_phoneTrailPoints.isEmpty ||
          const latlong.Distance().as(latlong.LengthUnit.Meter,
                  _phoneTrailPoints.last, phoneLatLng) >=
              5) {
        _phoneTrailPoints.addLast(phoneLatLng);
        if (_phoneTrailPoints.length > _maxTrailPoints) {
          _phoneTrailPoints.removeFirst();
        }
        _phoneTrailRevision++;
      }
      if (_isGettingPhoneLocation) _isGettingPhoneLocation = false;
      if (cameraMoved) _initialCameraMoveAttempted = true;
      notifyListeners();

      if (arrived) {
        stopNavigation();
        if (host.isHostMounted) host.showMessage(host.l10n.nav_arrived);
      }
    }, onError: (Object error) {
      appLog('Error in phone location stream: $error');
      if (host.isHostMounted) {
        host.showMessage(l10n.map_locationStreamError(error.toString()));
        _isGettingPhoneLocation = false;
        _isTrackingPhoneLocation = false;
        notifyListeners();
      }
      stopPhoneLocationTracking();
    });
  }

  void stopPhoneLocationTracking() {
    _phoneLocationSubscription?.cancel();
    _phoneLocationSubscription = null;
    _lastStreamPosition = null;
    if (_isTrackingPhoneLocation || _isGettingPhoneLocation) {
      _isTrackingPhoneLocation = false;
      _isGettingPhoneLocation = false;
      notifyListeners();
    }
    // Navigation cannot continue without position updates.
    if (_isNavigating) stopNavigation();
  }

  void toggleChargePointsVisibility() {
    if (_showChargePoints || _isLoadingChargePoints) {
      // A load still under way would otherwise show them again.
      _chargeRequest++;
      _showChargePoints = false;
      _isLoadingChargePoints = false;
      _chargeSites = [];
      notifyListeners();
    } else {
      fetchChargePoints();
    }
  }

  /// Loads the recent charge sessions with a location and clusters them.
  Future<void> fetchChargePoints() async {
    final vehicle = host.ovms.activeVehicle;
    if (vehicle == null) return;

    final request = ++_chargeRequest;
    // Whether this load still counts and the vehicle is unchanged.
    bool current() =>
        !_disposed &&
        request == _chargeRequest &&
        host.isHostMounted &&
        host.ovms.activeVehicle?.id == vehicle.id;

    final limit = host.settings.chargePointMapLimit;
    _isLoadingChargePoints = true;
    notifyListeners();

    try {
      final result = await _chargeLogApiService.getCharges(
        vehicleId: vehicle.id,
        page: 1,
        limit: limit,
      );
      if (!current()) return;

      final sites = chargeSitesOf(result.charges);
      await host.prepareChargeSites(sites);
      if (!current()) return;

      _chargeSites = sites;
      _showChargePoints = true;
      _isLoadingChargePoints = false;
      notifyListeners();

      // Small delay so the markers exist before the camera fits them.
      Future.delayed(const Duration(milliseconds: 300), () {
        if (current()) zoomToFitChargePoints();
      });
    } catch (e) {
      appLog('Error fetching charge points: $e');
      if (current()) {
        _isLoadingChargePoints = false;
        _showChargePoints = false;
        notifyListeners();
        host.showMessage(
            host.l10n.map_chargePointLoadError(localizeApiError(host.l10n, e)));
      }
    }
  }

  void zoomToFitChargePoints() {
    if (_chargeSites.isEmpty || !host.isMapReady) return;
    host.fitBounds([for (final site in _chargeSites) site.position],
        minZoom: 3.0);
    _userHasInteracted = false;
    notifyListeners();
  }

  void selectRouteProfile(MapRouteProfile profile) {
    _selectedRouteProfile = profile;
    notifyListeners();
    fetchRoute();
  }

  void clearRoute() {
    // A request still under way would otherwise draw the route again.
    _cancelRouteRequest();
    _routePoints = [];
    _routeRevision++;
    _maneuvers = [];
    if (_isNavigating) {
      stopNavigation();
    } else {
      notifyListeners();
    }
  }

  /// Disowns the route request under way, if any.
  void _cancelRouteRequest() {
    _routeRequest++;
    _isLoadingRoute = false;
  }

  /// Requests a route from the phone to the vehicle with the selected profile.
  ///
  /// Only the newest request applies its answer or ends the spinner: requests
  /// overlap when the profile changes or a reroute starts meanwhile.
  /// [clearRoute] and a vehicle switch disown a request too.
  Future<void> fetchRoute() async {
    final routingServer = RoutingAvailabilityService.server.value;
    if (routingServer == null || !host.isHostMounted) return;

    final request = ++_routeRequest;
    final vehicleId = host.ovms.activeVehicle?.id;
    bool current() =>
        !_disposed &&
        request == _routeRequest &&
        host.isHostMounted &&
        host.ovms.activeVehicle?.id == vehicleId;

    // Stamped first so GPS updates during the fetch don't trigger another
    // reroute.
    _lastRerouteTime = DateTime.now();

    // Before the wait for a GPS fix, which can take several seconds.
    _isLoadingRoute = true;
    notifyListeners();

    final localeCode = host.settings.localeCode;
    final costing = _selectedRouteProfile.valhallaCosting;
    final carPos = vehicleLatLngFrom(host.ovms);

    if (carPos == null) {
      _isLoadingRoute = false;
      notifyListeners();
      host.showMessage(host.l10n.map_noVehicleLocation);
      return;
    }

    // Prefer the latest stream fix: during a mid-drive reroute a
    // getCurrentPosition round trip can lag by hundreds of meters.
    final latlong.LatLng start;
    final streamPos = _lastStreamPosition;
    if (streamPos != null &&
        DateTime.now().difference(streamPos.timestamp).inSeconds < 15) {
      start = latlong.LatLng(streamPos.latitude, streamPos.longitude);
    } else {
      final latlong.LatLng? located;
      try {
        located = await (_locatePhoneOverride ?? _locatePhoneNow)();
      } catch (e) {
        if (!current()) return;
        _isLoadingRoute = false;
        notifyListeners();
        host.showMessage(host.l10n.map_locationFetchError(e.toString()));
        return;
      }
      if (!current()) return;
      if (located == null) {
        _isLoadingRoute = false;
        notifyListeners();
        return;
      }
      start = located;
    }

    try {
      final result = await _requestRoute(
        server: routingServer,
        start: start,
        end: carPos,
        costing: costing,
        localeCode: localeCode,
      );

      if (!current()) return;

      _routePoints = result.points;
      _routeRevision++;
      _maneuvers = result.maneuvers;
      _prepareRouteGeometry(result);
      _isLoadingRoute = false;
      _currentManeuverIndex = 0;
      _offRouteCount = 0;
      // Seed the panel from route totals until the next GPS fix.
      _totalRemainingM = _routeTotalM;
      _remainingTimeS = result.totalTimeSeconds;
      if (result.maneuvers.isNotEmpty) {
        final firstEnd = result.maneuvers.first.endShapeIndex
            .clamp(0, result.points.length - 1);
        _distanceToNextManeuverM = _routeCumulativeM[firstEnd];
      }
      notifyListeners();

      // Don't re-fit the camera on a reroute during navigation.
      if (result.points.length > 1 && host.isMapReady && !_isNavigating) {
        host.fitBounds(result.points, minZoom: 5.0);
      }
    } catch (e) {
      appLog('Route fetch error: $e');
      if (!current()) return;
      _isLoadingRoute = false;
      notifyListeners();
      host.showMessage(e is NoRouteException
          ? host.l10n.map_noRouteFound
          : host.l10n.map_routingFailed(localizeApiError(host.l10n, e)));
    }
  }

  /// The phone's position for a route's start, asking for location access if
  /// need be: null when refused (already shown).
  Future<latlong.LatLng?> _locatePhoneNow() async {
    if (!await _checkAndRequestLocationPermissions()) return null;
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    ).timeout(const Duration(seconds: 10));
    return latlong.LatLng(position.latitude, position.longitude);
  }

  /// Starts turn-by-turn navigation along the current route.
  ///
  /// Location permission comes first: a refusal afterwards would leave the
  /// panel up and the screen awake with no fixes.
  Future<void> startNavigation() async {
    if (_routePoints.isEmpty || _maneuvers.isEmpty || _isNavigating) return;
    if (!_isTrackingPhoneLocation && !await startPhoneLocationTracking()) {
      return;
    }
    // The route may have been cleared, or navigation started, meanwhile.
    if (_disposed ||
        !host.isHostMounted ||
        _isNavigating ||
        _routePoints.isEmpty ||
        _maneuvers.isEmpty) {
      return;
    }
    _isNavigating = true;
    _restartAutoZoom();
    _currentManeuverIndex = 0;
    _lastRouteSegmentIndex = 0;
    _offRouteCount = 0;
    _isRerouting = false;
    _totalRemainingM = _routeTotalM;
    notifyListeners();

    _wakelockOwner = host.settings..setNavigationWakelock(true);
  }

  void stopNavigation() {
    _isNavigating = false;
    _currentManeuverIndex = 0;
    _isRerouting = false;
    _remainingTimeS = 0.0;
    notifyListeners();

    (_wakelockOwner ?? (host.isHostMounted ? host.settings : null))
        ?.setNavigationWakelock(false);
    _wakelockOwner = null;
    if (host.isHostMounted && host.isMapReady) host.resetBearing();
    // A phone follow left behind on a hidden map must stop now.
    _syncPositionStream();
  }

  /// Rebuilds the per-route caches (distance prefix sums, maneuver time suffix
  /// sums). Must be called whenever a new route is stored.
  void _prepareRouteGeometry(RouteResult result) {
    const dist = latlong.Distance();
    final pts = result.points;
    _routeCumulativeM = List<double>.filled(pts.length, 0.0);
    for (int i = 1; i < pts.length; i++) {
      _routeCumulativeM[i] = _routeCumulativeM[i - 1] + dist(pts[i - 1], pts[i]);
    }
    _routeTotalM = pts.isEmpty ? 0.0 : _routeCumulativeM.last;

    final n = result.maneuvers.length;
    _maneuverTimeSuffixS = List<double>.filled(n + 1, 0.0);
    for (int i = n - 1; i >= 0; i--) {
      _maneuverTimeSuffixS[i] =
          _maneuverTimeSuffixS[i + 1] + result.maneuvers[i].timeSeconds;
    }
    _lastRouteSegmentIndex = 0;
  }

  /// Distance from [p] to the segment [a]-[b] and the position on it (t in
  /// 0..1). Local equirectangular approximation, accurate at typical segment
  /// lengths.
  static ({double distM, double t}) _distanceToSegment(
      latlong.LatLng p, latlong.LatLng a, latlong.LatLng b) {
    const mPerDegLat = 111320.0;
    final cosLat = math.cos(p.latitude * math.pi / 180);
    final ax = (a.longitude - p.longitude) * mPerDegLat * cosLat;
    final ay = (a.latitude - p.latitude) * mPerDegLat;
    final bx = (b.longitude - p.longitude) * mPerDegLat * cosLat;
    final by = (b.latitude - p.latitude) * mPerDegLat;
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    double t = len2 > 0 ? -(ax * dx + ay * dy) / len2 : 0.0;
    t = t.clamp(0.0, 1.0);
    final px = ax + t * dx, py = ay + t * dy;
    return (distM: math.sqrt(px * px + py * py), t: t);
  }

  /// Matches [p] to the nearest route *segment*. [windowed] limits the search
  /// to ~300 m behind and ~1500 m ahead of the last match, which avoids
  /// snapping to a distant part of a self-overlapping route and keeps the
  /// per-fix cost low.
  ({int segIdx, double t, double distM}) _matchToRoute(latlong.LatLng p,
      {required bool windowed}) {
    int startSeg = 0;
    int endSeg = _routePoints.length - 2;
    if (windowed) {
      final anchor = _lastRouteSegmentIndex;
      startSeg = anchor;
      while (startSeg > 0 &&
          _routeCumulativeM[anchor] - _routeCumulativeM[startSeg] < 300.0) {
        startSeg--;
      }
      endSeg = anchor;
      while (endSeg < _routePoints.length - 2 &&
          _routeCumulativeM[endSeg + 1] - _routeCumulativeM[anchor] < 1500.0) {
        endSeg++;
      }
    }

    var best = (segIdx: startSeg, t: 0.0, distM: double.infinity);
    for (int i = startSeg; i <= endSeg; i++) {
      final r = _distanceToSegment(p, _routePoints[i], _routePoints[i + 1]);
      if (r.distM < best.distM) {
        best = (segIdx: i, t: r.t, distM: r.distM);
      }
    }
    return best;
  }

  /// Updates the navigation state for a GPS fix and returns true on arrival.
  /// Does not notify; the caller does so once per fix.
  bool _updateNavigationState(latlong.LatLng phonePos, double accuracyM) {
    if (!_isNavigating || _routePoints.length < 2 || _maneuvers.isEmpty) {
      return false;
    }

    var match = _matchToRoute(phonePos, windowed: true);

    // Per-profile base, widened by the (capped) GPS accuracy so a poor fix in a
    // tunnel or urban canyon doesn't cascade into reroutes.
    final offRouteThresholdM =
        _selectedRouteProfile.offRouteBaseThresholdM + math.min(accuracyM, 30.0);

    if (match.distM > offRouteThresholdM) {
      // Progress may have left the search window (e.g. app was backgrounded):
      // retry against the whole route before calling it off-route.
      final full = _matchToRoute(phonePos, windowed: false);
      if (full.distM < match.distM) match = full;
    }

    const dist = latlong.Distance();
    final distToDestDirectM = dist(phonePos, _routePoints.last);

    if (match.distM > offRouteThresholdM) {
      // Don't reroute when practically at the destination.
      if (distToDestDirectM > 150.0) {
        _offRouteCount++;
        if (_offRouteCount >= 3) {
          _offRouteCount = 0;
          _triggerReroute();
        }
      }
      return false;
    }
    _offRouteCount = 0;
    _lastRouteSegmentIndex = match.segIdx;

    // Distance traveled from route start, and the fractional shape index used
    // for maneuver advancement.
    final segLenM =
        _routeCumulativeM[match.segIdx + 1] - _routeCumulativeM[match.segIdx];
    final traveledM = _routeCumulativeM[match.segIdx] + match.t * segLenM;
    final shapePos = match.segIdx + match.t;

    // _currentManeuverIndex is the maneuver whose leg is being driven; the
    // panel shows the UPCOMING one at index+1.
    while (_currentManeuverIndex < _maneuvers.length - 1 &&
        shapePos >= _maneuvers[_currentManeuverIndex].endShapeIndex) {
      _currentManeuverIndex++;
    }

    final cur = _maneuvers[_currentManeuverIndex];
    final endIdx = cur.endShapeIndex.clamp(0, _routePoints.length - 1);

    final distToNextM = math.max(0.0, _routeCumulativeM[endIdx] - traveledM);
    final totalRemainingM = math.max(0.0, _routeTotalM - traveledM);

    // Remaining time: the maneuvers still ahead plus the distance-proportional
    // rest of the current leg.
    double remainingS = _maneuverTimeSuffixS[_currentManeuverIndex + 1];
    final curLegM = _routeCumulativeM[endIdx] -
        _routeCumulativeM[cur.beginShapeIndex.clamp(0, _routePoints.length - 1)];
    if (curLegM > 0) {
      remainingS += cur.timeSeconds * (distToNextM / curLegM).clamp(0.0, 1.0);
    }

    _distanceToNextManeuverM = distToNextM;
    _totalRemainingM = totalRemainingM;
    _remainingTimeS = remainingS;

    // Arrived: past the last maneuver's start and close to the destination. The
    // radius widens with GPS accuracy so a noisy final fix still counts.
    return _currentManeuverIndex >= _maneuvers.length - 1 &&
        distToDestDirectM < math.max(30.0, accuracyM + 15.0);
  }

  Future<void> _triggerReroute() async {
    if (_isRerouting || _isLoadingRoute) return;
    final now = DateTime.now();
    if (_lastRerouteTime != null &&
        now.difference(_lastRerouteTime!).inSeconds < 15) {
      return;
    }

    _isRerouting = true;
    notifyListeners();

    await fetchRoute(); // fetchRoute stamps _lastRerouteTime and resets nav state

    _isRerouting = false;
    notifyListeners();
  }
}
