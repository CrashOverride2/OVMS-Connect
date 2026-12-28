import 'package:flutter/painting.dart' show Color;
import 'package:latlong2/latlong.dart' as latlong;
import 'package:maplibre/maplibre.dart';

Geographic _geo(latlong.LatLng p) =>
    Geographic(lon: p.longitude, lat: p.latitude);

/// A polyline layer's feature list, rebuilt only when its line changed.
///
/// The plugin re-sends a layer unless `Layer ==`, which compares the feature
/// list by identity: a fresh list per build would serialise the whole line and
/// recreate the native layer each time. The color is part of the key because
/// `Layer ==` ignores it, so a theme flip without a style reload needs a new
/// list.
class PolylineMemo {
  int _revision = -1;
  bool _visible = true;
  Color? _color;
  List<Feature<LineString>> _features = const [];

  List<Feature<LineString>> of(
    int revision,
    Color color,
    List<latlong.LatLng> Function() points, {
    bool visible = true,
  }) {
    if (revision != _revision || visible != _visible || color != _color) {
      _revision = revision;
      _visible = visible;
      _color = color;
      final line = visible ? points() : const <latlong.LatLng>[];
      _features = line.length > 1
          ? [
              Feature<LineString>(
                geometry: LineString.from(line.map(_geo).toList()),
              )
            ]
          : const [];
    }
    return _features;
  }
}

/// A one-marker layer's feature list, rebuilt only when the point moved, for
/// the same reason as [PolylineMemo].
///
/// A symbol layer laid out before its icon image was registered stays blank;
/// MapLibre does not re-resolve it. A new [imageGeneration] (images landed)
/// therefore hands out a new list, which makes the manager re-add the layer.
class PointMemo {
  latlong.LatLng? _point;
  int _imageGeneration = -1;
  List<Feature<Point>> _features = const [];

  /// The features for a marker at [point], or none for null.
  List<Feature<Point>> of(latlong.LatLng? point, {int imageGeneration = 0}) {
    if (point != _point || imageGeneration != _imageGeneration) {
      _point = point;
      _imageGeneration = imageGeneration;
      _features = point == null
          ? const []
          : [Feature<Point>(geometry: Point(_geo(point)))];
    }
    return _features;
  }
}

/// A feature list derived from [source], rebuilt only when a different source
/// object is handed in, so [source] itself must be kept until it changes.
/// [imageGeneration] as in [PointMemo].
class FeatureListMemo<S extends Object, G extends Geometry> {
  S? _source;
  int _imageGeneration = -1;
  List<Feature<G>> _features = const [];

  List<Feature<G>> of(S source, List<Feature<G>> Function(S source) build,
      {int imageGeneration = 0}) {
    if (!identical(source, _source) || imageGeneration != _imageGeneration) {
      _source = source;
      _imageGeneration = imageGeneration;
      _features = build(source);
    }
    return _features;
  }
}
