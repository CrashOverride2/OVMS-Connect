import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

class CacheService {
  static final Map<String, CacheManager> _previewCaches = {};

  /// Cache key prefix, followed by the exempt host or
  /// [_validatingPreviewCache].
  static const String _previewCachePrefix = 'tripMapPreviews.';

  /// Key suffix of the cache that validates every certificate; never a valid
  /// host name.
  static const String _validatingPreviewCache = '_';

  /// Cache for trip map previews, one per host. They are fetched with the API
  /// key, which the default cache's client would carry along a redirect to any
  /// host (see [ApiKeyClient]).
  ///
  /// [exemptHost] is the host whose unvalidated certificate the user accepted;
  /// the client accepts that host's certificate only ([exemptHttpClient]).
  static CacheManager previewCache(String? exemptHost) {
    final name = exemptHost ?? _validatingPreviewCache;
    return _previewCaches.putIfAbsent(
      name,
      () => CacheManager(Config(
        '$_previewCachePrefix$name',
        fileService: HttpFileService(httpClient: serverHttpClient(exemptHost)),
      )),
    );
  }

  /// Hosts of the exempt preview caches in [tempDir], including those of
  /// earlier runs. flutter_cache_manager names a cache's file directory after
  /// its key.
  @visibleForTesting
  static Future<List<String>> exemptPreviewHostsIn(Directory tempDir) async {
    final hosts = <String>[];
    if (!await tempDir.exists()) return hosts;
    await for (final entity in tempDir.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = p.basename(entity.path);
      if (!name.startsWith(_previewCachePrefix)) continue;
      final host = name.substring(_previewCachePrefix.length);
      if (host.isNotEmpty) hosts.add(host);
    }
    return hosts;
  }

  /// Index file suffixes of flutter_cache_manager in the application support
  /// directory: SQLite (plus journal files) on Android, iOS and macOS, JSON
  /// elsewhere.
  static const List<String> _indexSuffixes = [
    '.db',
    '.db-journal',
    '.db-wal',
    '.db-shm',
    '.json',
  ];

  /// Hosts of the exempt preview caches with an index in [supportDir]. Searched
  /// separately because the system may empty the temporary directory alone.
  @visibleForTesting
  static Future<List<String>> exemptPreviewIndexHostsIn(
      Directory supportDir) async {
    final hosts = <String>{};
    if (!await supportDir.exists()) return const [];
    await for (final entity in supportDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!name.startsWith(_previewCachePrefix)) continue;
      for (final suffix in _indexSuffixes) {
        if (!name.endsWith(suffix)) continue;
        final host = name.substring(
            _previewCachePrefix.length, name.length - suffix.length);
        if (host.isNotEmpty) hosts.add(host);
        break;
      }
    }
    return hosts.toList();
  }

  /// Empties every exempt preview cache: files in [tempDir], index in
  /// [supportDir]; with both null only the caches of this run.
  ///
  /// A cache opened in this run is emptied through its manager. One of an
  /// earlier run is deleted on disk, without opening a client that accepts a
  /// host which may no longer be exempt. Failures are logged, never thrown.
  @visibleForTesting
  static Future<void> emptyExemptPreviewCachesIn(Directory? tempDir,
      {Directory? supportDir}) async {
    final earlierRuns = <String>{};
    try {
      if (tempDir != null) {
        earlierRuns.addAll(await exemptPreviewHostsIn(tempDir));
      }
      if (supportDir != null) {
        earlierRuns.addAll(await exemptPreviewIndexHostsIn(supportDir));
      }
    } catch (e) {
      // Carry on: the caches of this run and those already found are still
      // emptied below.
      appLog('CacheService: the preview caches could not be listed: $e');
    }
    // A cache opened in this run has its index open: its manager empties it.
    earlierRuns.removeAll(_previewCaches.keys);
    for (final MapEntry(key: host, value: cache)
        in _previewCaches.entries.toList()) {
      try {
        await cache.emptyCache();
      } catch (e) {
        appLog('CacheService: the preview cache of $host could not be '
            'emptied: $e');
        await _deletePreviewCacheDirectory(tempDir, host);
      }
    }
    for (final host in earlierRuns) {
      await _deletePreviewCacheDirectory(tempDir, host);
      await _deletePreviewCacheIndex(supportDir, host);
    }
  }

  static Future<void> _deletePreviewCacheIndex(
      Directory? supportDir, String host) async {
    if (supportDir == null) return;
    for (final suffix in _indexSuffixes) {
      try {
        final file = File(
            p.join(supportDir.path, '$_previewCachePrefix$host$suffix'));
        if (await file.exists()) await file.delete();
      } catch (e) {
        appLog('CacheService: the preview index of $host could not be '
            'deleted: $e');
      }
    }
  }

  static Future<void> _deletePreviewCacheDirectory(
      Directory? tempDir, String host) async {
    if (tempDir == null) return;
    try {
      final dir =
          Directory(p.join(tempDir.path, '$_previewCachePrefix$host'));
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      appLog('CacheService: the preview cache of $host could not be '
          'deleted: $e');
    }
  }

  /// Clears all map-related caches (disk + memory) used by the app.
  ///
  /// Every step runs even if another fails; the first failure is rethrown at
  /// the end.
  static Future<void> clearAllMapCaches() async {
    Directory? tempDir;
    Directory? supportDir;
    try {
      tempDir = await getTemporaryDirectory();
    } catch (e) {
      appLog('CacheService: no temporary directory: $e');
    }
    try {
      supportDir = await getApplicationSupportDirectory();
    } catch (e) {
      appLog('CacheService: no application support directory: $e');
    }
    await clearMapCachesIn(
      tileCache: DefaultCacheManager(),
      tempDir: tempDir,
      supportDir: supportDir,
    );
  }

  /// [clearAllMapCaches] with [tileCache] for the raster tiles, against
  /// [tempDir] and [supportDir]; a null directory is skipped.
  @visibleForTesting
  static Future<void> clearMapCachesIn({
    required BaseCacheManager tileCache,
    Directory? tempDir,
    Directory? supportDir,
  }) async {
    Object? firstError;
    StackTrace? firstStack;
    Future<void> step(String what, Future<void> Function() body) async {
      try {
        await body();
      } catch (e, s) {
        appLog('CacheService: $what could not be cleared: $e');
        firstError ??= e;
        firstStack ??= s;
      }
    }

    // Raster OSM tiles (cached_network_image / flutter_cache_manager).
    await step('the tile cache', tileCache.emptyCache);
    await step('the preview caches',
        () => emptyExemptPreviewCachesIn(tempDir, supportDir: supportDir));

    // Vector tile caches of the retired flutter_map stack: only deleted here,
    // to reclaim space on upgraded installs.
    if (tempDir != null) {
      await step('the legacy vector cache',
          () => _deleteDirectory(p.join(tempDir.path, '.vector_map')));
    }
    if (supportDir != null) {
      await step(
          'the legacy persistent vector cache',
          () => _deleteDirectory(
              p.join(supportDir.path, 'map_tiles', 'vector')));
    }

    await step('the image cache', () async {
      final imageCache = PaintingBinding.instance.imageCache;
      imageCache.clear();
      imageCache.clearLiveImages();
    });

    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
  }

  static Future<void> _deleteDirectory(String path) async {
    final dir = Directory(path);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// Backward-compatible alias.
  static Future<void> clearImageCache() async {
    await clearAllMapCaches();
  }

  static Future<void> clearSpecificImageCache(String url) async {
    await DefaultCacheManager().removeFile(url);
  }
}
