import 'package:material_ui/material_ui.dart' show Brightness;
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/models/custom_theme_colors.dart';

class MapThemes {
  static final Map<MapStyleType, Map<String, dynamic>> styles = {
    MapStyleType.karto: kartoTheme,
    MapStyleType.positron: positronTheme,
    MapStyleType.blueprint: blueprintTheme,
    MapStyleType.eightBitNight: eightBitNightTheme,
    MapStyleType.darkMatter: darkMatterTheme,
    MapStyleType.voyager: voyagerTheme,
    MapStyleType.sepia: sepiaTheme,
  };

  /// The styles offered per app brightness: a white map at night blinds the
  /// driver, a black one washes out in daylight.
  static const List<MapStyleType> darkStyles = [
    MapStyleType.karto,
    MapStyleType.blueprint,
    MapStyleType.eightBitNight,
    MapStyleType.darkMatter,
    MapStyleType.custom,
  ];

  static const List<MapStyleType> lightStyles = [
    MapStyleType.positron,
    MapStyleType.voyager,
    MapStyleType.sepia,
    MapStyleType.custom,
  ];

  static List<MapStyleType> stylesFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkStyles : lightStyles;

  static const MapStyleType defaultDarkStyle = MapStyleType.karto;
  static const MapStyleType defaultLightStyle = MapStyleType.positron;

  static MapStyleType defaultStyleFor(Brightness brightness) =>
      brightness == Brightness.dark ? defaultDarkStyle : defaultLightStyle;

  /// Whether [style] reads as a dark map. Not valid for `custom`, which follows
  /// the slot it was picked in.
  static bool isDarkStyle(MapStyleType style) => darkStyles.contains(style);

  static Map<String, dynamic> getThemeJson(MapStyleType style, double fontSizeMultiplier, [CustomMapThemeColors? customColors]) {
    final Map<String, dynamic> baseTheme;
    if (style == MapStyleType.custom && customColors != null) {
      baseTheme = generateCustomTheme(customColors);
    } else {
      baseTheme = styles[style] ?? kartoTheme;
    }
    final themeJson = Map<String, dynamic>.from(baseTheme);
    // The id keys the renderer's style cache. Both custom slots are called
    // `custom`, so without the color fingerprint the previous colors would be
    // redrawn.
    final variant = style == MapStyleType.custom && customColors != null
        ? '-${customColors.background.toARGB32().toRadixString(16)}'
            '${customColors.majorRoads.toARGB32().toRadixString(16)}'
        : '';
    themeJson['id'] =
        "${style.name}$variant-${fontSizeMultiplier.toStringAsFixed(2)}";

    final layers = (themeJson['layers'] as List<dynamic>).map((layer) {
      final layerMap = Map<String, dynamic>.from(layer as Map);
      if (layerMap.containsKey('layout') && (layerMap['layout'] as Map).containsKey('text-size')) {
        final layout = Map<String, dynamic>.from(layerMap['layout'] as Map);
        dynamic originalSize = layout['text-size'];

        if (originalSize is num) {
          layout['text-size'] = originalSize * fontSizeMultiplier;
        } else if (originalSize is List) {
           final newSizeExpression = List.from(originalSize);
           for (int i = 0; i < newSizeExpression.length; i++) {
             if (newSizeExpression[i] is num) {
               newSizeExpression[i] = newSizeExpression[i] * fontSizeMultiplier;
             }
           }
           layout['text-size'] = newSizeExpression;
        }
        layerMap['layout'] = layout;
      }
      return layerMap;
    }).toList();
    
    themeJson['layers'] = layers;
    return themeJson;
  }

  static final Map<String, dynamic> kartoTheme = {
    "version": 8,
    "sources": {"protomaps": {"type": "vector"}},
    "layers": [
      {"id": "background", "type": "background", "paint": {"background-color": "#0d1117"}},
      {"id": "water", "type": "fill", "source": "protomaps", "source-layer": "water", "paint": {"fill-color": "#1e3a8a"}},
      {"id": "landuse", "type": "fill", "source": "protomaps", "source-layer": "landuse", "paint": {"fill-color": "#161b22"}},
      {"id": "natural", "type": "fill", "source": "protomaps", "source-layer": "natural", "paint": {"fill-color": "#161b22"}},
      {"id": "transit", "type": "line", "source": "protomaps", "source-layer": "transit", "paint": {"line-color": "#374151", "line-width": 1}},
      {"id": "minor_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["!in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#4b5563", "line-width": ["step", ["zoom"], 1, 14, 2]}},
      {"id": "major_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#6b7280", "line-width": ["step", ["zoom"], 2, 14, 3]}},
      {"id": "buildings", "type": "fill", "source": "protomaps", "source-layer": "buildings", "paint": {"fill-color": "#22282f"}},
      {"id": "boundaries", "type": "line", "source": "protomaps", "source-layer": "boundaries", "paint": {"line-color": "#39FF14", "line-width": 0.5, "line-opacity": 0.4}},
      {"id": "road_labels", "type": "symbol", "source": "protomaps", "source-layer": "roads", "minzoom": 13, "layout": {"symbol-placement": "line", "text-field": ["coalesce", ["get", "name:en"], ["get", "name"]], "text-size": 10, "visibility": "visible"}, "paint": {"text-color": "#8b949e", "text-halo-color": "#0d1117", "text-halo-width": 2, "text-opacity": 1.0}},
      {"id": "place_labels", "type": "symbol", "source": "protomaps", "source-layer": "places", "minzoom": 4, "layout": {"text-field": ["get", "name"], "text-size": ["interpolate", ["linear"], ["zoom"], 4, 10, 8, 12, 12, 14], "text-padding": 10, "text-allow-overlap": false, "symbol-sort-key": ["get", "pmap:min_zoom"], "visibility": "visible"}, "paint": {"text-color": ["step", ["zoom"], "#FFF01F", 8, "#c9d1d9"], "text-halo-color": "#0d1117", "text-halo-width": 2, "text-opacity": 1.0}}
    ]
  };
  
  static final Map<String, dynamic> positronTheme = {
    "version": 8,
    "sources": {"protomaps": {"type": "vector"}},
    "layers": [
      {"id": "background", "type": "background", "paint": {"background-color": "#ffffff"}},
      {"id": "water", "type": "fill", "source": "protomaps", "source-layer": "water", "paint": {"fill-color": "#c0e0ec"}},
      {"id": "landuse", "type": "fill", "source": "protomaps", "source-layer": "landuse", "paint": {"fill-color": "#f2f2f2"}},
      {"id": "natural", "type": "fill", "source": "protomaps", "source-layer": "natural", "paint": {"fill-color": "#e0f0e0"}},
      {"id": "transit", "type": "line", "source": "protomaps", "source-layer": "transit", "paint": {"line-color": "#cccccc", "line-width": 1}},
      {"id": "minor_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["!in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#c0c0c0", "line-width": ["step", ["zoom"], 1, 14, 2]}},
      {"id": "major_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#a0a0a0", "line-width": ["step", ["zoom"], 2, 14, 3]}},
      {"id": "buildings", "type": "fill", "source": "protomaps", "source-layer": "buildings", "paint": {"fill-color": "#d9d9d9"}},
      {"id": "boundaries", "type": "line", "source": "protomaps", "source-layer": "boundaries", "paint": {"line-color": "#888888", "line-width": 0.5, "line-opacity": 0.6}},
      {"id": "road_labels", "type": "symbol", "source": "protomaps", "source-layer": "roads", "minzoom": 13, "layout": {"symbol-placement": "line", "text-field": ["coalesce", ["get", "name:en"], ["get", "name"]], "text-size": 10, "visibility": "visible"}, "paint": {"text-color": "#555555", "text-halo-color": "#ffffff", "text-halo-width": 2, "text-opacity": 1.0}},
      {"id": "place_labels", "type": "symbol", "source": "protomaps", "source-layer": "places", "minzoom": 4, "layout": {"text-field": ["get", "name"], "text-size": ["interpolate", ["linear"], ["zoom"], 4, 10, 8, 12, 12, 14], "text-padding": 10, "text-allow-overlap": false, "symbol-sort-key": ["get", "pmap:min_zoom"], "visibility": "visible"}, "paint": {"text-color": ["step", ["zoom"], "#222222", 8, "#444444"], "text-halo-color": "#ffffff", "text-halo-width": 2, "text-opacity": 1.0}}
    ]
  };

  static final Map<String, dynamic> blueprintTheme = {
    "version": 8,
    "sources": {"protomaps": {"type": "vector"}},
    "layers": [
      {"id": "background", "type": "background", "paint": {"background-color": "#0A2239"}},
      {"id": "water", "type": "fill", "source": "protomaps", "source-layer": "water", "paint": {"fill-color": "#143D61"}},
      {"id": "landuse", "type": "fill", "source": "protomaps", "source-layer": "landuse", "paint": {"fill-color": "#0D2B45"}},
      {"id": "natural", "type": "fill", "source": "protomaps", "source-layer": "natural", "paint": {"fill-color": "#0D2B45"}},
      {"id": "roads", "type": "line", "source": "protomaps", "source-layer": "roads", "paint": {"line-color": "#255885", "line-width": ["step", ["zoom"], 1, 14, 2]}},
      {"id": "buildings", "type": "fill", "source": "protomaps", "source-layer": "buildings", "paint": {"fill-color": "#143D61", "fill-outline-color": "#0A2239"}},
      {"id": "road_labels", "type": "symbol", "source": "protomaps", "source-layer": "roads", "minzoom": 13, "layout": {"symbol-placement": "line", "text-field": ["coalesce", ["get", "name:en"], ["get", "name"]], "text-size": 10, "visibility": "visible"}, "paint": {"text-color": "#61daff", "text-halo-width": 0, "text-opacity": 1.0}},
      {"id": "place_labels", "type": "symbol", "source": "protomaps", "source-layer": "places", "minzoom": 4, "layout": {"text-field": ["get", "name"], "text-size": ["interpolate", ["linear"], ["zoom"], 4, 10, 8, 12, 12, 14], "text-padding": 10, "text-allow-overlap": false, "symbol-sort-key": ["get", "pmap:min_zoom"], "visibility": "visible"}, "paint": {"text-color": "#d1f3ff", "text-halo-width": 0, "text-opacity": 1.0}}
    ]
  };
  
  static final Map<String, dynamic> eightBitNightTheme = {
    "version": 8,
    "sources": {"protomaps": {"type": "vector"}},
    "layers": [
      {"id": "background", "type": "background", "paint": {"background-color": "#1a101f"}},
      {"id": "water", "type": "fill", "source": "protomaps", "source-layer": "water", "paint": {"fill-color": "#204080"}},
      {"id": "landuse", "type": "fill", "source": "protomaps", "source-layer": "landuse", "paint": {"fill-color": "#206040"}},
      {"id": "natural", "type": "fill", "source": "protomaps", "source-layer": "natural", "paint": {"fill-color": "#206040"}},
      {"id": "transit", "type": "line", "source": "protomaps", "source-layer": "transit", "paint": {"line-color": "#555555", "line-width": 1.5}},
      {"id": "minor_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["!in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#ff00ff", "line-width": ["step", ["zoom"], 1.5, 14, 2.5]}},
      {"id": "major_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#ffff00", "line-width": ["step", ["zoom"], 2, 14, 3.5]}},
      {"id": "buildings", "type": "fill", "source": "protomaps", "source-layer": "buildings", "paint": {"fill-color": "#333333", "fill-outline-color": "#666666"}},
      {"id": "boundaries", "type": "line", "source": "protomaps", "source-layer": "boundaries", "paint": {"line-color": "#00ffff", "line-dasharray":[2, 2], "line-width": 1}},
      {"id": "road_labels", "type": "symbol", "source": "protomaps", "source-layer": "roads", "minzoom": 13, "layout": {"symbol-placement": "line", "text-field": ["coalesce", ["get", "name:en"], ["get", "name"]], "text-size": 10, "visibility": "visible"}, "paint": {"text-color": "#39FF14", "text-halo-width": 0, "text-opacity": 1.0}},
      {"id": "place_labels", "type": "symbol", "source": "protomaps", "source-layer": "places", "minzoom": 4, "layout": {"text-field": ["get", "name"], "text-size": ["interpolate", ["linear"], ["zoom"], 4, 10, 8, 12, 12, 14], "text-padding": 10, "text-allow-overlap": false, "symbol-sort-key": ["get", "pmap:min_zoom"], "visibility": "visible"}, "paint": {"text-color": ["step", ["zoom"], "#ffff00", 8, "#39FF14"], "text-halo-width": 0, "text-opacity": 1.0}}
    ]
  };

  /// Neutral dark basemap, on which only the vehicle track and charge markers
  /// are colored.
  static final Map<String, dynamic> darkMatterTheme = {
    "version": 8,
    "sources": {"protomaps": {"type": "vector"}},
    "layers": [
      {"id": "background", "type": "background", "paint": {"background-color": "#0e0e0e"}},
      {"id": "water", "type": "fill", "source": "protomaps", "source-layer": "water", "paint": {"fill-color": "#191b1d"}},
      {"id": "landuse", "type": "fill", "source": "protomaps", "source-layer": "landuse", "paint": {"fill-color": "#131313"}},
      {"id": "natural", "type": "fill", "source": "protomaps", "source-layer": "natural", "paint": {"fill-color": "#141614"}},
      {"id": "transit", "type": "line", "source": "protomaps", "source-layer": "transit", "paint": {"line-color": "#2a2a2a", "line-width": 1}},
      {"id": "minor_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["!in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#292929", "line-width": ["step", ["zoom"], 1, 14, 2]}},
      {"id": "major_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#3d3d3d", "line-width": ["step", ["zoom"], 2, 14, 3]}},
      {"id": "buildings", "type": "fill", "source": "protomaps", "source-layer": "buildings", "paint": {"fill-color": "#1a1a1a"}},
      {"id": "boundaries", "type": "line", "source": "protomaps", "source-layer": "boundaries", "paint": {"line-color": "#4d4d4d", "line-width": 0.5, "line-opacity": 0.6}},
      {"id": "road_labels", "type": "symbol", "source": "protomaps", "source-layer": "roads", "minzoom": 13, "layout": {"symbol-placement": "line", "text-field": ["coalesce", ["get", "name:en"], ["get", "name"]], "text-size": 10, "visibility": "visible"}, "paint": {"text-color": "#8a8a8a", "text-halo-color": "#0e0e0e", "text-halo-width": 2, "text-opacity": 1.0}},
      {"id": "place_labels", "type": "symbol", "source": "protomaps", "source-layer": "places", "minzoom": 4, "layout": {"text-field": ["get", "name"], "text-size": ["interpolate", ["linear"], ["zoom"], 4, 10, 8, 12, 12, 14], "text-padding": 10, "text-allow-overlap": false, "symbol-sort-key": ["get", "pmap:min_zoom"], "visibility": "visible"}, "paint": {"text-color": ["step", ["zoom"], "#d0d0d0", 8, "#b0b0b0"], "text-halo-color": "#0e0e0e", "text-halo-width": 2, "text-opacity": 1.0}}
    ]
  };

  /// Light basemap with colored land cover; roads stay the brightest element.
  static final Map<String, dynamic> voyagerTheme = {
    "version": 8,
    "sources": {"protomaps": {"type": "vector"}},
    "layers": [
      {"id": "background", "type": "background", "paint": {"background-color": "#f8f4f0"}},
      {"id": "water", "type": "fill", "source": "protomaps", "source-layer": "water", "paint": {"fill-color": "#a9cfe3"}},
      {"id": "landuse", "type": "fill", "source": "protomaps", "source-layer": "landuse", "paint": {"fill-color": "#eae6df"}},
      {"id": "natural", "type": "fill", "source": "protomaps", "source-layer": "natural", "paint": {"fill-color": "#d7e8c8"}},
      {"id": "transit", "type": "line", "source": "protomaps", "source-layer": "transit", "paint": {"line-color": "#cfc6bd", "line-width": 1}},
      {"id": "minor_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["!in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#ffffff", "line-width": ["step", ["zoom"], 1, 14, 2.5]}},
      {"id": "major_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#f6c66b", "line-width": ["step", ["zoom"], 2, 14, 3.5]}},
      {"id": "buildings", "type": "fill", "source": "protomaps", "source-layer": "buildings", "paint": {"fill-color": "#e6e0d8"}},
      {"id": "boundaries", "type": "line", "source": "protomaps", "source-layer": "boundaries", "paint": {"line-color": "#9c8aa5", "line-width": 0.6, "line-opacity": 0.7}},
      {"id": "road_labels", "type": "symbol", "source": "protomaps", "source-layer": "roads", "minzoom": 13, "layout": {"symbol-placement": "line", "text-field": ["coalesce", ["get", "name:en"], ["get", "name"]], "text-size": 10, "visibility": "visible"}, "paint": {"text-color": "#5b5750", "text-halo-color": "#ffffff", "text-halo-width": 2, "text-opacity": 1.0}},
      {"id": "place_labels", "type": "symbol", "source": "protomaps", "source-layer": "places", "minzoom": 4, "layout": {"text-field": ["get", "name"], "text-size": ["interpolate", ["linear"], ["zoom"], 4, 10, 8, 12, 12, 14], "text-padding": 10, "text-allow-overlap": false, "symbol-sort-key": ["get", "pmap:min_zoom"], "visibility": "visible"}, "paint": {"text-color": ["step", ["zoom"], "#7a5c00", 8, "#3d3a35"], "text-halo-color": "#ffffff", "text-halo-width": 2, "text-opacity": 1.0}}
    ]
  };

  /// Warm paper tones, the low-glare light option for bright sunlight.
  static final Map<String, dynamic> sepiaTheme = {
    "version": 8,
    "sources": {"protomaps": {"type": "vector"}},
    "layers": [
      {"id": "background", "type": "background", "paint": {"background-color": "#f5eedc"}},
      {"id": "water", "type": "fill", "source": "protomaps", "source-layer": "water", "paint": {"fill-color": "#a8c7d8"}},
      {"id": "landuse", "type": "fill", "source": "protomaps", "source-layer": "landuse", "paint": {"fill-color": "#ede3cc"}},
      {"id": "natural", "type": "fill", "source": "protomaps", "source-layer": "natural", "paint": {"fill-color": "#dfe5c4"}},
      {"id": "transit", "type": "line", "source": "protomaps", "source-layer": "transit", "paint": {"line-color": "#c9bfa6", "line-width": 1}},
      {"id": "minor_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["!in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#cdb894", "line-width": ["step", ["zoom"], 1, 14, 2]}},
      {"id": "major_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["in", "highway_kind", "highway", "motorway"], "paint": {"line-color": "#b79b6b", "line-width": ["step", ["zoom"], 2, 14, 3]}},
      {"id": "buildings", "type": "fill", "source": "protomaps", "source-layer": "buildings", "paint": {"fill-color": "#e6dac0"}},
      {"id": "boundaries", "type": "line", "source": "protomaps", "source-layer": "boundaries", "paint": {"line-color": "#9c8666", "line-width": 0.6, "line-opacity": 0.7}},
      {"id": "road_labels", "type": "symbol", "source": "protomaps", "source-layer": "roads", "minzoom": 13, "layout": {"symbol-placement": "line", "text-field": ["coalesce", ["get", "name:en"], ["get", "name"]], "text-size": 10, "visibility": "visible"}, "paint": {"text-color": "#6b5a3e", "text-halo-color": "#f5eedc", "text-halo-width": 2, "text-opacity": 1.0}},
      {"id": "place_labels", "type": "symbol", "source": "protomaps", "source-layer": "places", "minzoom": 4, "layout": {"text-field": ["get", "name"], "text-size": ["interpolate", ["linear"], ["zoom"], 4, 10, 8, 12, 12, 14], "text-padding": 10, "text-allow-overlap": false, "symbol-sort-key": ["get", "pmap:min_zoom"], "visibility": "visible"}, "paint": {"text-color": ["step", ["zoom"], "#8a6a18", 8, "#4a3e2a"], "text-halo-color": "#f5eedc", "text-halo-width": 2, "text-opacity": 1.0}}
    ]
  };

  /// Generates a custom map theme from user-defined colors
  static Map<String, dynamic> generateCustomTheme(CustomMapThemeColors colors) {
    return {
      "version": 8,
      "sources": {"protomaps": {"type": "vector"}},
      "layers": [
        {"id": "background", "type": "background", "paint": {"background-color": CustomMapThemeColors.colorToHex(colors.background)}},
        {"id": "water", "type": "fill", "source": "protomaps", "source-layer": "water", "paint": {"fill-color": CustomMapThemeColors.colorToHex(colors.water)}},
        {"id": "landuse", "type": "fill", "source": "protomaps", "source-layer": "landuse", "paint": {"fill-color": CustomMapThemeColors.colorToHex(colors.landuse)}},
        {"id": "natural", "type": "fill", "source": "protomaps", "source-layer": "natural", "paint": {"fill-color": CustomMapThemeColors.colorToHex(colors.natural)}},
        {"id": "transit", "type": "line", "source": "protomaps", "source-layer": "transit", "paint": {"line-color": CustomMapThemeColors.colorToHex(colors.minorRoads), "line-width": 1}},
        {"id": "minor_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["!in", "highway_kind", "highway", "motorway"], "paint": {"line-color": CustomMapThemeColors.colorToHex(colors.minorRoads), "line-width": ["step", ["zoom"], 1, 14, 2]}},
        {"id": "major_roads", "type": "line", "source": "protomaps", "source-layer": "roads", "filter": ["in", "highway_kind", "highway", "motorway"], "paint": {"line-color": CustomMapThemeColors.colorToHex(colors.majorRoads), "line-width": ["step", ["zoom"], 2, 14, 3]}},
        {"id": "buildings", "type": "fill", "source": "protomaps", "source-layer": "buildings", "paint": {"fill-color": CustomMapThemeColors.colorToHex(colors.buildings)}},
        {"id": "boundaries", "type": "line", "source": "protomaps", "source-layer": "boundaries", "paint": {"line-color": CustomMapThemeColors.colorToHex(colors.boundaries), "line-width": 0.5, "line-opacity": 0.4}},
        {"id": "road_labels", "type": "symbol", "source": "protomaps", "source-layer": "roads", "minzoom": 13, "layout": {"symbol-placement": "line", "text-field": ["coalesce", ["get", "name:en"], ["get", "name"]], "text-size": 10, "visibility": "visible"}, "paint": {"text-color": CustomMapThemeColors.colorToHex(colors.roadLabels), "text-halo-color": CustomMapThemeColors.colorToHex(colors.background), "text-halo-width": 2, "text-opacity": 1.0}},
        {"id": "place_labels", "type": "symbol", "source": "protomaps", "source-layer": "places", "minzoom": 4, "layout": {"text-field": ["get", "name"], "text-size": ["interpolate", ["linear"], ["zoom"], 4, 10, 8, 12, 12, 14], "text-padding": 10, "text-allow-overlap": false, "symbol-sort-key": ["get", "pmap:min_zoom"], "visibility": "visible"}, "paint": {"text-color": CustomMapThemeColors.colorToHex(colors.placeLabels), "text-halo-color": CustomMapThemeColors.colorToHex(colors.background), "text-halo-width": 2, "text-opacity": 1.0}}
      ]
    };
  }
}