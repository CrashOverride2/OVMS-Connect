import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:material_ui/material_ui.dart' show Brightness;
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/pmtiles_loopback_server.dart';
import 'package:ovms_connect/core/theme/map_themes.dart';

/// Style construction shared by every MapLibre GL surface in the app (map
/// screen, trip route previews): same [MapThemes] theme, same PMTiles archive,
/// same loopback tile server.

/// A minimal inline style with one OSM raster source and layer. Also the
/// fallback when no PMTiles archive is configured or reachable.
const String osmRasterStyleJson = '''
{
  "version": 8,
  "sources": {
    "osm": {
      "type": "raster",
      "tiles": ["https://tile.openstreetmap.org/{z}/{x}/{y}.png"],
      "tileSize": 256,
      "attribution": "© OpenStreetMap contributors"
    }
  },
  "layers": [
    {"id": "osm", "type": "raster", "source": "osm"}
  ]
}
''';

/// PBF glyph server for label rendering. `MapThemes` layers omit `glyphs` and
/// `text-font`, but MapLibre needs both, or labels render unevenly or not at
/// all. Noto Sans Regular is guaranteed to be on this server.
const String maplibreGlyphsUrl =
    'https://protomaps.github.io/basemaps-assets/fonts/{fontstack}/{range}.pbf';
const List<String> maplibreTextFont = ['Noto Sans Regular'];

/// Whether the map is drawn from a PMTiles archive: Protomaps is chosen *and*
/// names one. Otherwise the OSM raster map is used and no archive is opened.
bool protomapsConfigured(AppSettingsProvider settings) =>
    settings.mapProviderType == MapProviderType.protomaps &&
    settings.protomapsUrl.trim().isNotEmpty;

/// Cache key of everything that goes into a built style, or null when the map
/// is drawn on OSM. Equal keys against the same server mean the same style, so
/// a map can ignore other settings changes.
String? protomapsStyleKey(AppSettingsProvider settings, Brightness brightness) {
  if (!protomapsConfigured(settings)) return null;
  return [
    settings.protomapsUrl.trim(),
    settings.mapStyleFor(brightness).name,
    settings.mapLabelFontSize,
    brightness.name,
    settings.activeCustomMapColorsFor(brightness)?.toJsonString() ?? '',
  ].join('\u0000');
}

String? _cachedKey;
String? _cachedStyle;
PmTilesLoopbackServer? _cachedServer;

/// The style for [settings]/[brightness] if already built this run,
/// synchronously, for `MapOptions.initStyle`: the async
/// [buildProtomapsStyleJson] is too late for the first build, and the OSM
/// raster map would flash on every open.
///
/// Null before the first build, after a settings or brightness change, and once
/// the style's loopback server is gone. Callers must still run
/// [buildProtomapsStyleJson] and apply its result.
String? cachedProtomapsStyleJson(
  AppSettingsProvider settings,
  Brightness brightness,
) {
  final server = _cachedServer;
  if (server == null ||
      server.isClosed ||
      !identical(server, PmTilesLoopbackServer.current)) {
    return null;
  }
  return _cachedKey == protomapsStyleKey(settings, brightness)
      ? _cachedStyle
      : null;
}

/// Builds the Protomaps style JSON for [settings] against the shared PMTiles
/// loopback server. [brightness] comes from the caller's `Theme.of(context)`.
///
/// Returns null when no archive is used ([protomapsConfigured]); callers fall
/// back to [osmRasterStyleJson]. Throws when the archive cannot be opened, and
/// [PmTilesServerSuperseded] when a request for another archive overtook this
/// one.
Future<String?> buildProtomapsStyleJson(
  AppSettingsProvider settings,
  Brightness brightness,
) async {
  // Read every input before the first await: settings may change while the
  // archive opens, and a mixed style would be cached under a wrong key.
  final cacheKey = protomapsStyleKey(settings, brightness);
  if (cacheKey == null) return null;
  final userUrl = settings.protomapsUrl.trim();
  final theme = MapThemes.getThemeJson(
    settings.mapStyleFor(brightness),
    settings.mapLabelFontSize,
    settings.activeCustomMapColorsFor(brightness),
  );

  // App-wide shared instance: opening a remote archive takes several roundtrips
  // and would delay style and markers by seconds on every screen open.
  final server = await PmTilesLoopbackServer.shared(userUrl);
  if (identical(server, _cachedServer) && cacheKey == _cachedKey) {
    return _cachedStyle;
  }

  // The app's own theme builder, so the map gets the user's colors, custom
  // theme and label font size.
  final style = Map<String, dynamic>.from(theme);

  // Point the abstract `{"type":"vector"}` source at the loopback server. Zoom
  // range and bounds come from the archive header, so overzoom works and
  // out-of-coverage tiles are culled.
  style['sources'] = {
    'protomaps': {
      'type': 'vector',
      'tiles': [server.tileUrlTemplate],
      'minzoom': server.minZoom,
      'maxzoom': server.maxZoom,
      'bounds': server.bounds,
    },
  };

  // MapLibre needs glyphs and a concrete text-font.
  style['glyphs'] = maplibreGlyphsUrl;
  style['layers'] = (style['layers'] as List<dynamic>).map((raw) {
    final layer = Map<String, dynamic>.from(raw as Map);
    if (layer['type'] == 'symbol') {
      final layout =
          Map<String, dynamic>.from((layer['layout'] as Map?) ?? const {});
      layout['text-font'] = maplibreTextFont;
      layer['layout'] = layout;
    }
    return layer;
  }).toList();

  final json = jsonEncode(style);
  // Cached with its server: [cachedProtomapsStyleJson] only answers while that
  // is the live shared one.
  _cachedKey = cacheKey;
  _cachedStyle = json;
  _cachedServer = server;
  return json;
}

/// Keeps one map surface's style in step with the settings. Call [update] on
/// every settings or theme change; the answer arrives in [onStyle] or
/// [onError].
///
/// - Only a change of [protomapsStyleKey] loads, as settings notify for
///   everything.
/// - A failed key is remembered, so an unreachable archive is not retried (with
///   another error message) on every unrelated notification.
/// - Only the newest load reports.
/// - A shared server that died ([PmTilesLoopbackServer.sharedLost]) is rebuilt
///   for the same key.
class ProtomapsStyleSync {
  ProtomapsStyleSync({
    required this.onStyle,
    required this.onError,
    @visibleForTesting
    Future<String?> Function(AppSettingsProvider settings, Brightness brightness)?
        build,
  }) : _build = build ?? buildProtomapsStyleJson {
    PmTilesLoopbackServer.sharedLost.addListener(_onServerLost);
  }

  /// The settled answer of the newest load: a style, or null for OSM.
  final void Function(String? style) onStyle;

  /// The newest load failed: the archive cannot be opened.
  final void Function(Object error) onError;

  final Future<String?> Function(
      AppSettingsProvider settings, Brightness brightness) _build;

  bool _started = false;
  bool _disposed = false;
  String? _key;
  int _serial = 0;
  AppSettingsProvider? _settings;
  Brightness? _brightness;

  /// Loads the style for [settings]/[brightness] unless the last load was for
  /// the same inputs; [force] loads regardless. The OSM answer is reported
  /// synchronously.
  void update(
    AppSettingsProvider settings,
    Brightness brightness, {
    bool force = false,
  }) {
    if (_disposed) return;
    _settings = settings;
    _brightness = brightness;
    final key = protomapsStyleKey(settings, brightness);
    if (_started && !force && key == _key) return;
    _started = true;
    _key = key;
    final serial = ++_serial;
    if (key == null) {
      onStyle(null);
      return;
    }
    _load(settings, brightness, serial);
  }

  Future<void> _load(
      AppSettingsProvider settings, Brightness brightness, int serial) async {
    final String? style;
    try {
      style = await _build(settings, brightness);
    } on PmTilesServerSuperseded {
      // Another archive was asked for since; its load reports.
      return;
    } catch (e) {
      if (_disposed || serial != _serial) return;
      onError(e);
      return;
    }
    if (_disposed || serial != _serial) return;
    onStyle(style);
  }

  void _onServerLost() {
    final settings = _settings;
    final brightness = _brightness;
    if (_disposed || settings == null || brightness == null || _key == null) {
      return;
    }
    update(settings, brightness, force: true);
  }

  void dispose() {
    _disposed = true;
    PmTilesLoopbackServer.sharedLost.removeListener(_onServerLost);
  }
}
