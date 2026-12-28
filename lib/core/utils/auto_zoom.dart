import 'dart:convert';

import 'package:ovms_connect/core/utils/app_log.dart';

/// One breakpoint of the auto-zoom curve: at [speedKmh] the follow camera sits at
/// [zoom]. Between stops see [AutoZoomCurve.zoomForSpeedKmh].
class AutoZoomStop {
  const AutoZoomStop(this.speedKmh, this.zoom);

  /// Always km/h, as on `v/p/gpsspeed`; phone fixes (m/s) are converted and the UI
  /// may show mph.
  final double speedKmh;
  final double zoom;

  AutoZoomStop copyWith({double? speedKmh, double? zoom}) =>
      AutoZoomStop(speedKmh ?? this.speedKmh, zoom ?? this.zoom);

  Map<String, dynamic> toJson() => {'speed': speedKmh, 'zoom': zoom};

  static AutoZoomStop? fromJson(Object? json) {
    if (json is! Map) return null;
    final speed = json['speed'];
    final zoom = json['zoom'];
    if (speed is! num || zoom is! num) return null;
    if (!speed.isFinite || !zoom.isFinite) return null;
    return AutoZoomStop(speed.toDouble(), zoom.toDouble());
  }

  @override
  bool operator ==(Object other) =>
      other is AutoZoomStop && other.speedKmh == speedKmh && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(speedKmh, zoom);

  @override
  String toString() => 'AutoZoomStop($speedKmh km/h, z$zoom)';
}

/// Speed-dependent zoom for the follow camera ("auto zoom"): the faster the target,
/// the more look-ahead and the less detail. Flat outside its range.
///
/// [defaults] ships with the app, but the user edits the stops, so assume neither
/// these numbers nor that the curve descends.
class AutoZoomCurve {
  const AutoZoomCurve(this.stops);

  /// The editor's bounds. Wider than the defaults need, so a stored curve from a
  /// future, wider editor survives [normalized].
  static const double minZoom = 8.0;
  static const double maxZoom = 19.0;
  static const double maxSpeedKmh = 250.0;

  /// Smallest gap between two stops, so a speed slider cannot cross its neighbour.
  static const double minSpeedGapKmh = 5.0;

  static const AutoZoomCurve defaults = AutoZoomCurve([
    AutoZoomStop(0.0, 17.0), // standing / walking
    AutoZoomStop(30.0, 16.0), // town
    AutoZoomStop(60.0, 15.0), // country road
    AutoZoomStop(100.0, 14.0), // motorway
    AutoZoomStop(140.0, 13.5),
  ]);

  /// Ascending in speed, at least two entries, the first at 0 km/h; [normalized]
  /// guarantees this for stored curves.
  final List<AutoZoomStop> stops;

  /// Zoom at a standstill and at or beyond the last stop. On a user's curve the
  /// second may be the larger.
  double get standingZoom => stops.first.zoom;
  double get topSpeedZoom => stops.last.zoom;

  /// Zoom level for [speedKmh]. Negative and non-finite speeds count as standing: a
  /// GPS fix without a speed must not zoom the map out.
  ///
  /// Smoothstep between stops, not linear: slope corners would show as zoom steps in
  /// the once-a-second follow. The slope is zero at each stop, so a standing phone's
  /// speed jitter does not move the camera.
  double zoomForSpeedKmh(double speedKmh) {
    if (!speedKmh.isFinite || speedKmh <= stops.first.speedKmh) {
      return stops.first.zoom;
    }
    for (var i = 1; i < stops.length; i++) {
      final stop = stops[i];
      if (speedKmh >= stop.speedKmh) continue;
      final previous = stops[i - 1];
      final t = (speedKmh - previous.speedKmh) /
          (stop.speedKmh - previous.speedKmh);
      final eased = t * t * (3 - 2 * t);
      return previous.zoom + (stop.zoom - previous.zoom) * eased;
    }
    return stops.last.zoom;
  }

  /// A copy with stop [index] changed. Its speed is clamped between its neighbours
  /// ([speedRangeAt]), so the editor never has to re-sort.
  AutoZoomCurve withStop(int index, {double? speedKmh, double? zoom}) {
    if (index < 0 || index >= stops.length) return this;
    final updated = List<AutoZoomStop>.of(stops);
    final (minSpeed, maxSpeed) = speedRangeAt(index);
    updated[index] = updated[index].copyWith(
      speedKmh: speedKmh?.clamp(minSpeed, maxSpeed),
      zoom: zoom?.clamp(minZoom, maxZoom),
    );
    return AutoZoomCurve(updated);
  }

  /// The speed range stop [index] may move in: between its neighbours. The first
  /// stop is the standstill, pinned to 0.
  (double, double) speedRangeAt(int index) {
    if (index == 0) return (0.0, 0.0);
    final lower = stops[index - 1].speedKmh + minSpeedGapKmh;
    final upper = index + 1 < stops.length
        ? stops[index + 1].speedKmh - minSpeedGapKmh
        : maxSpeedKmh;
    // A stored curve can be tighter than the gap allows; never hand a slider an
    // inverted range.
    return (lower, lower > upper ? lower : upper);
  }

  /// Repairs a stored curve: clamped values, ascending distinct speeds, first stop
  /// at 0. Returns [defaults] when too few usable stops remain.
  AutoZoomCurve normalized() {
    final cleaned = <AutoZoomStop>[];
    for (final stop in stops) {
      if (!stop.speedKmh.isFinite || !stop.zoom.isFinite) continue;
      cleaned.add(AutoZoomStop(
        stop.speedKmh.clamp(0.0, maxSpeedKmh),
        stop.zoom.clamp(minZoom, maxZoom),
      ));
    }
    if (cleaned.length < 2) return defaults;
    cleaned.sort((a, b) => a.speedKmh.compareTo(b.speedKmh));

    final result = <AutoZoomStop>[cleaned.first.copyWith(speedKmh: 0.0)];
    for (final stop in cleaned.skip(1)) {
      final minSpeed = result.last.speedKmh + minSpeedGapKmh;
      if (stop.speedKmh < minSpeed) continue; // too close to its predecessor
      result.add(stop);
    }
    return result.length < 2 ? defaults : AutoZoomCurve(result);
  }

  String encode() => jsonEncode(stops.map((s) => s.toJson()).toList());

  /// Decodes what [encode] wrote; anything unreadable yields [defaults].
  static AutoZoomCurve decode(String? json) {
    if (json == null || json.isEmpty) return defaults;
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return defaults;
      final stops = <AutoZoomStop>[];
      for (final entry in decoded) {
        final stop = AutoZoomStop.fromJson(entry);
        if (stop != null) stops.add(stop);
      }
      return AutoZoomCurve(stops).normalized();
    } catch (e) {
      appLog('AutoZoomCurve: could not decode stored curve: $e');
      return defaults;
    }
  }

  @override
  bool operator ==(Object other) {
    if (other is! AutoZoomCurve || other.stops.length != stops.length) {
      return false;
    }
    for (var i = 0; i < stops.length; i++) {
      if (other.stops[i] != stops[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(stops);

  @override
  String toString() => 'AutoZoomCurve($stops)';
}

/// Turns speed samples into a zoom level calm enough for a camera re-aimed every
/// second: the speed is smoothed exponentially against GPS noise, and a new zoom is
/// committed only once it differs by [commitThreshold]. An edited curve commits at
/// once, so the settings screen shows its effect.
class AutoZoomTracker {
  /// Weight of the newest sample in the smoothed speed.
  static const double smoothing = 0.3;

  /// Zoom levels the target must move before the camera follows. Just enough to
  /// swallow GPS noise: a larger value (0.2, say) commits visible jumps, while small
  /// changes ride along in the one-second camera animation.
  static const double commitThreshold = 0.03;

  double? _smoothedSpeedKmh;
  double? _zoom;
  AutoZoomCurve? _curve;

  /// The committed zoom, or null before the first usable speed sample.
  double? get zoom => _zoom;

  /// Smoothed speed in km/h, or null before the first usable sample.
  double? get smoothedSpeedKmh => _smoothedSpeedKmh;

  /// Forgets the smoothing state. Call whenever a follow starts: easing away from
  /// the previous follow's stale speed would zoom the map for seconds.
  void reset() {
    _smoothedSpeedKmh = null;
    _zoom = null;
    _curve = null;
  }

  /// Feeds one speed sample against [curve] and returns the zoom the camera
  /// should use, or null while no usable speed has arrived yet.
  double? update(double? speedKmh, AutoZoomCurve curve) {
    final curveChanged = _curve != curve;
    _curve = curve;

    if (speedKmh == null || !speedKmh.isFinite || speedKmh < 0) {
      // No new sample, but the curve was edited: re-evaluate the last speed on it.
      final smoothed = _smoothedSpeedKmh;
      if (curveChanged && smoothed != null) {
        _zoom = curve.zoomForSpeedKmh(smoothed);
      }
      return _zoom;
    }

    final previous = _smoothedSpeedKmh;
    final smoothed = previous == null
        ? speedKmh
        : previous + smoothing * (speedKmh - previous);
    _smoothedSpeedKmh = smoothed;

    final target = curve.zoomForSpeedKmh(smoothed);
    final current = _zoom;
    if (current == null ||
        curveChanged ||
        (target - current).abs() >= commitThreshold) {
      _zoom = target;
    }
    return _zoom;
  }
}
