import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:maplibre/maplibre.dart';

/// Camera geometry for framing coordinates on a MapLibre map.
///
/// The plugin's `fitBounds` uses the native view's current size, which may not be
/// the map box's final one. These helpers let a caller frame the bounds itself and
/// check whether the native fit got there.
///
/// Web Mercator in **logical** pixels, MapLibre's tile scheme: at zoom 0 the world
/// is [worldPx] wide.
class MapCameraFit {
  const MapCameraFit._();

  /// World width at zoom 0, in logical pixels.
  static const double worldPx = 512.0;

  /// Latitude where the Web Mercator projection is cut off.
  static const double maxMercatorLat = 85.05112878;

  /// Mercator ordinate of [lat] in radians; spans in it, unlike degrees, are
  /// proportional to vertical screen distance.
  static double mercatorY(double lat) {
    final rad = lat.clamp(-maxMercatorLat, maxMercatorLat) * math.pi / 180.0;
    return math.log(math.tan(math.pi / 4 + rad / 2));
  }

  /// Inverse of [mercatorY].
  static double latFromMercatorY(double y) =>
      (2 * math.atan(math.exp(y)) - math.pi / 2) * 180.0 / math.pi;

  /// Center of [bounds] on screen. The vertical middle is taken in the Mercator
  /// ordinate; in degrees a tall bounds would sit off center.
  static Geographic center(LngLatBounds bounds) => Geographic(
        lon: (bounds.longitudeWest + bounds.longitudeEast) / 2,
        lat: latFromMercatorY((mercatorY(bounds.latitudeNorth) +
                mercatorY(bounds.latitudeSouth)) /
            2),
      );

  /// Whether [bounds] is too small to fit to (about 0.1 m): a single point or a car
  /// that never left its parking spot.
  static bool isPointLike(LngLatBounds bounds) =>
      (bounds.longitudeEast - bounds.longitudeWest).abs() < 1e-6 &&
      (bounds.latitudeNorth - bounds.latitudeSouth).abs() < 1e-6;

  /// The zoom at which [bounds] fits a box of [size] with [padding] around it. Null
  /// when the box has no room for the padding.
  static double? zoomFor(
    LngLatBounds bounds,
    Size size,
    EdgeInsets padding, {
    double minZoom = 0,
    double maxZoom = 24,
  }) {
    if (size.isEmpty || !size.isFinite) return null;
    final width = size.width - padding.horizontal;
    final height = size.height - padding.vertical;
    if (width <= 0 || height <= 0) return null;

    double zoom = maxZoom;
    final lonFraction =
        (bounds.longitudeEast - bounds.longitudeWest).abs() / 360.0;
    if (lonFraction > 0) {
      zoom = math.min(zoom, _log2(width / (worldPx * lonFraction)));
    }
    final latFraction =
        (mercatorY(bounds.latitudeNorth) - mercatorY(bounds.latitudeSouth))
                .abs() /
            (2 * math.pi);
    if (latFraction > 0) {
      zoom = math.min(zoom, _log2(height / (worldPx * latFraction)));
    }
    return zoom.clamp(minZoom, maxZoom);
  }

  /// The factor by which the viewport would have to grow for [target] plus
  /// [padding] to fit inside [visible], on a map box of [size]. `<= 1` means it
  /// fits; the zoom correction is `-log2(factor)`. Compares only spans the map
  /// reports, so it holds whatever a platform's bounds-to-zoom math does.
  static double overflow(
    LngLatBounds target,
    LngLatBounds visible,
    Size size,
    EdgeInsets padding,
  ) {
    double factor = 0;
    void consider(
        double span, double visibleSpan, double extent, double paddingExtent) {
      if (visibleSpan <= 0 || extent <= paddingExtent) return;
      factor = math.max(
          factor, span / visibleSpan * extent / (extent - paddingExtent));
    }

    consider(
      (target.longitudeEast - target.longitudeWest).abs(),
      (visible.longitudeEast - visible.longitudeWest).abs(),
      size.width,
      padding.horizontal,
    );
    consider(
      (mercatorY(target.latitudeNorth) - mercatorY(target.latitudeSouth)).abs(),
      (mercatorY(visible.latitudeNorth) - mercatorY(visible.latitudeSouth))
          .abs(),
      size.height,
      padding.vertical,
    );
    return factor;
  }

  static double _log2(double value) => math.log(value) / math.ln2;
}
