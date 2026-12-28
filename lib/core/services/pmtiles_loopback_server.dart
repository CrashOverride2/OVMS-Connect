import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:latlong2/latlong.dart' as latlong;
import 'package:pmtiles/pmtiles.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Thrown to a caller of [PmTilesLoopbackServer.shared] whose request was
/// overtaken by one for another archive. Not an error to show: a newer request
/// is already under way.
class PmTilesServerSuperseded implements Exception {
  const PmTilesServerSuperseded();

  @override
  String toString() => 'PmTilesServerSuperseded';
}

/// One shared instance per key, opened on demand.
///
/// Concurrent requests for one key share one opening. Any later request for
/// another key, or for the installed one, supersedes the openings under way:
/// they are closed again and answer [PmTilesServerSuperseded], so a slow
/// opening never replaces a newer instance. The last request wins.
@visibleForTesting
class LatestSharedInstance<T extends Object> {
  LatestSharedInstance({required this.open, required this.close});

  final Future<T> Function(String key) open;
  final Future<void> Function(T instance) close;

  T? _current;
  String? _currentKey;
  ({String key, Future<T> future})? _pending;
  int _serial = 0;

  /// The installed instance, or null while none is.
  T? get current => _current;

  Future<T> obtain(String key) {
    final current = _current;
    if (current != null && _currentKey == key) {
      // Whatever is still opening was requested earlier, for another key.
      if (_pending != null) {
        _serial++;
        _pending = null;
      }
      return Future.value(current);
    }
    final pending = _pending;
    if (pending != null && pending.key == key) return pending.future;
    final serial = ++_serial;
    final future = _openLatest(key, serial);
    _pending = (key: key, future: future);
    return future;
  }

  Future<T> _openLatest(String key, int serial) async {
    final T fresh;
    try {
      fresh = await open(key);
    } catch (_) {
      if (serial != _serial) throw const PmTilesServerSuperseded();
      _pending = null;
      rethrow;
    }
    if (serial != _serial) {
      await close(fresh);
      throw const PmTilesServerSuperseded();
    }
    _pending = null;
    final previous = _current;
    _current = fresh;
    _currentKey = key;
    if (previous != null) {
      try {
        await close(previous);
      } catch (e) {
        appLog('LatestSharedInstance: closing the replaced instance failed: $e');
      }
    }
    return fresh;
  }

  /// Drops [instance] if it is the installed one, because it died on its own.
  /// Returns whether it was.
  bool forget(T instance) {
    if (!identical(_current, instance)) return false;
    _current = null;
    _currentKey = null;
    return true;
  }
}

/// Serves tiles from a PMTiles archive as plain z/x/y HTTP responses on a
/// loopback socket, for a regular `tiles` URL template in MapLibre Native.
///
/// Avoids the built-in `pmtiles://` source: its directory LRU cache evicts
/// entries still in use on larger archives (maplibre-native#4421), after which
/// areas of the map stay blank. Tiles are served decompressed, which also
/// avoids native gzip content-encoding problems.
class PmTilesLoopbackServer {
  PmTilesLoopbackServer._(this._server, this._archive, this.sourceUrl)
      : port = _server.port;

  final HttpServer _server;
  final PmTilesArchive _archive;

  /// The archive URL/path this server was started for.
  final String sourceUrl;

  /// The loopback port, read once at start: asking a socket the system has
  /// reclaimed for its port throws.
  final int port;

  bool _closed = false;

  /// Whether this server no longer serves: closed on purpose, or its listening
  /// socket died.
  bool get isClosed => _closed;

  static final RegExp _tilePath = RegExp(r'^/(\d+)/(\d+)/(\d+)\.mvt$');

  static final LatestSharedInstance<PmTilesLoopbackServer> _registry =
      LatestSharedInstance(open: start, close: (server) => server.close());

  /// Advances when the shared server's listening socket died (not when it was
  /// replaced on request). Styles built against it point at a dead port; map
  /// surfaces listen and rebuild theirs, which starts a new server.
  static final ValueNotifier<int> sharedLost = ValueNotifier(0);

  /// The live shared server, or null while none is.
  static PmTilesLoopbackServer? get current => _registry.current;

  /// The app-wide shared server for [pathOrUrl], started on first use and kept
  /// across screens: opening a remote archive costs several range requests. A
  /// changed URL closes and replaces the instance; callers must not close() it.
  ///
  /// A call overtaken by one for another URL throws [PmTilesServerSuperseded]
  /// (see [LatestSharedInstance]).
  static Future<PmTilesLoopbackServer> shared(String pathOrUrl) {
    _watchResume();
    return _registry.obtain(pathOrUrl);
  }

  static AppLifecycleListener? _lifecycle;

  /// iOS may reclaim a suspended app's listening socket (Apple TN2277).
  /// [_onSocketDone] only notices if the socket reports an error; the probe on
  /// resume does not depend on that.
  static void _watchResume() {
    if (_lifecycle != null) return;
    try {
      _lifecycle = AppLifecycleListener(
          onResume: () => unawaited(revalidateShared()));
    } catch (e) {
      // No binding (a plain Dart test).
      appLog('PmTilesLoopbackServer: no lifecycle to watch: $e');
    }
  }

  /// Checks that the shared server still accepts connections, and drops it
  /// (announcing [sharedLost]) when it does not.
  @visibleForTesting
  static Future<void> revalidateShared() async {
    final server = _registry.current;
    if (server == null || server._closed) return;
    try {
      final socket = await Socket.connect(
          InternetAddress.loopbackIPv4, server.port,
          timeout: const Duration(seconds: 2));
      socket.destroy();
    } catch (e) {
      appLog('PmTilesLoopbackServer: port ${server.port} no longer answers '
          '($e); dropping the server');
      server._lost();
    }
  }

  /// [pathOrUrl] as it may be logged: a tile host's address can carry its key
  /// in the query or before the host.
  static String _logName(String pathOrUrl) {
    final uri = Uri.tryParse(pathOrUrl);
    if (uri == null) return '<address>';
    return uri.hasAuthority ? '${uri.scheme}://${uri.host}${uri.path}' : uri.path;
  }

  /// Starts a loopback server for [pathOrUrl] (http(s) URL or local file path).
  static Future<PmTilesLoopbackServer> start(String pathOrUrl) async {
    final archive = await PmTilesArchive.from(pathOrUrl);
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    } catch (_) {
      await archive.close();
      rethrow;
    }
    final instance = PmTilesLoopbackServer._(server, archive, pathOrUrl);
    server.listen(
      instance._handleRequest,
      onError: (Object e) =>
          appLog('PmTilesLoopbackServer: server error: $e'),
      onDone: instance._onSocketDone,
      cancelOnError: false,
    );
    appLog(
        'PmTilesLoopbackServer: serving ${_logName(pathOrUrl)} on 127.0.0.1:${instance.port} '
        '(zoom ${archive.header.minZoom}-${archive.header.maxZoom})');
    return instance;
  }

  /// The server's stream ended: after [close], or because the listening socket
  /// failed (Dart closes the stream on the first error), in which case nothing
  /// is served from here again.
  void _onSocketDone() {
    if (_closed) return;
    appLog('PmTilesLoopbackServer: listening socket for ${_logName(sourceUrl)} '
        'closed '
        'unexpectedly');
    _lost();
  }

  void _lost() {
    if (_closed) return;
    _closed = true;
    unawaited(_release());
    if (_registry.forget(this)) sharedLost.value++;
  }

  /// Tile URL template for a MapLibre style `tiles` source entry.
  String get tileUrlTemplate => 'http://127.0.0.1:$port/{z}/{x}/{y}.mvt';

  int get minZoom => _archive.header.minZoom;
  int get maxZoom => _archive.header.maxZoom;

  /// Source bounds as `[west, south, east, north]` for the style JSON.
  List<double> get bounds {
    final latlong.LatLng min = _archive.header.minPosition;
    final latlong.LatLng max = _archive.header.maxPosition;
    return [min.longitude, min.latitude, max.longitude, max.latitude];
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    try {
      final match = _tilePath.firstMatch(request.uri.path);
      if (match == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final z = int.parse(match.group(1)!);
      final x = int.parse(match.group(2)!);
      final y = int.parse(match.group(3)!);
      final int side = z < 27 ? 1 << z : 0;
      if (z < minZoom || z > maxZoom || x >= side || y >= side) {
        response.statusCode = HttpStatus.noContent;
        return;
      }

      final tile = await _archive.tile(ZXY(z, x, y).toTileId());
      final bytes = tile.bytes();
      response.statusCode = HttpStatus.ok;
      response.headers.contentType =
          ContentType.parse(_archive.header.tileType.mimeType());
      // Spares refetching over the loopback, and the range reads behind it, on
      // every camera move.
      response.headers.set(HttpHeaders.cacheControlHeader, 'max-age=86400');
      response.contentLength = bytes.length;
      response.add(bytes);
    } on TileNotFoundException {
      // The standard "empty tile" response, not an error to MapLibre.
      response.statusCode = HttpStatus.noContent;
    } catch (e) {
      appLog(
          'PmTilesLoopbackServer: failed to serve ${request.uri.path}: '
          '${transportErrorText(e)}');
      response.statusCode = HttpStatus.internalServerError;
    } finally {
      try {
        await response.close();
      } catch (_) {
        // Client already disconnected (e.g. tile request cancelled).
      }
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _release();
  }

  Future<void> _release() async {
    try {
      await _server.close(force: true);
    } catch (e) {
      appLog('PmTilesLoopbackServer: closing the socket failed: $e');
    }
    try {
      await _archive.close();
    } catch (e) {
      appLog('PmTilesLoopbackServer: closing the archive failed: $e');
    }
  }
}
