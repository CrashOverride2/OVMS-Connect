import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Decodes a cached metrics snapshot: a flat map keyed on the full MQTT topic.
/// Top-level so it can run under [compute].
Map<String, dynamic> _decodeMetrics(String metricsJson) =>
    jsonDecode(metricsJson) as Map<String, dynamic>;

/// Persists vehicle metrics in SQLite, so the app can show cached data at start
/// until fresh data arrives.
class MetricsCacheService {
  static const String _databaseName = 'ovms_metrics_cache.db';
  static const int _databaseVersion = 1;
  static const String _metricsTable = 'vehicle_metrics';

  static const Duration defaultCacheExpiration = Duration(hours: 24);

  Database? _database;
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      final databasesPath = await getDatabasesPath();
      final path = join(databasesPath, _databaseName);

      _database = await openDatabase(
        path,
        version: _databaseVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );

      _isInitialized = true;
      appLog('MetricsCacheService: Database initialized at $path');
    } catch (e) {
      appLog('MetricsCacheService: Failed to initialize database: $e');
      rethrow;
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $_metricsTable (
        vehicle_id TEXT PRIMARY KEY,
        metrics_json TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        server TEXT,
        username TEXT
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_server_username ON $_metricsTable (server, username)
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Placeholder for future migrations.
    }
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized) {
      await initialize();
    }
  }

  /// Payload size from which encoding and decoding move to a background
  /// isolate; below it the handover costs more than the work. Number of metrics
  /// for the encode, JSON length for the decode (~60 bytes per metric).
  static const int _isolateEncodeThreshold = 150;
  static const int _isolateDecodeThreshold = 150 * 60;

  /// Saves [metrics] for [vehicleId], with [server] and [username] as context.
  ///
  /// Returns whether the row was written. Failures are logged, not thrown, but
  /// the caller must retry them: a parked car's readings never change again, so
  /// nothing else would trigger another save.
  Future<bool> saveMetrics(
    String vehicleId,
    Map<String, dynamic> metrics, {
    String? server,
    String? username,
  }) async {
    await _ensureInitialized();

    if (_database == null) {
      appLog('MetricsCacheService: Database not available');
      return false;
    }

    try {
      // Encoding a few hundred metrics on the UI isolate is a visible hitch.
      final metricsJson = metrics.length >= _isolateEncodeThreshold
          ? await compute(jsonEncode, metrics)
          : jsonEncode(metrics);
      final now = DateTime.now().millisecondsSinceEpoch;

      await _database!.insert(
        _metricsTable,
        {
          'vehicle_id': vehicleId,
          'metrics_json': metricsJson,
          'updated_at': now,
          'server': server,
          'username': username,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      appLog('MetricsCacheService: Saved metrics for vehicle $vehicleId');
      return true;
    } catch (e) {
      appLog('MetricsCacheService: Failed to save metrics: $e');
      return false;
    }
  }

  /// Loads the cached metrics of a vehicle; null if none exist or they are
  /// older than [maxAge] (default [defaultCacheExpiration]).
  Future<CachedMetrics?> loadMetrics(
    String vehicleId, {
    Duration? maxAge,
  }) async {
    await _ensureInitialized();

    if (_database == null) {
      appLog('MetricsCacheService: Database not available');
      return null;
    }

    try {
      final results = await _database!.query(
        _metricsTable,
        where: 'vehicle_id = ?',
        whereArgs: [vehicleId],
        limit: 1,
      );

      if (results.isEmpty) {
        return null;
      }

      final row = results.first;
      final updatedAt = DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int,
      );

      final effectiveMaxAge = maxAge ?? defaultCacheExpiration;
      if (DateTime.now().difference(updatedAt) > effectiveMaxAge) {
        appLog('MetricsCacheService: Cache expired for vehicle $vehicleId');
        return null;
      }

      final metricsJson = row['metrics_json'] as String;
      // As in [saveMetrics]; this runs during launch, where a hitch would hit
      // the first frames.
      final metrics = metricsJson.length >= _isolateDecodeThreshold
          ? await compute(_decodeMetrics, metricsJson)
          : _decodeMetrics(metricsJson);

      return CachedMetrics(
        vehicleId: vehicleId,
        metrics: metrics,
        updatedAt: updatedAt,
        server: row['server'] as String?,
        username: row['username'] as String?,
      );
    } catch (e) {
      appLog('MetricsCacheService: Failed to load metrics: $e');
      return null;
    }
  }

  Future<DateTime?> getLastUpdate(String vehicleId) async {
    await _ensureInitialized();

    if (_database == null) return null;

    try {
      final results = await _database!.query(
        _metricsTable,
        columns: ['updated_at'],
        where: 'vehicle_id = ?',
        whereArgs: [vehicleId],
        limit: 1,
      );

      if (results.isEmpty) return null;

      return DateTime.fromMillisecondsSinceEpoch(
        results.first['updated_at'] as int,
      );
    } catch (e) {
      appLog('MetricsCacheService: Failed to get last update: $e');
      return null;
    }
  }

  /// Whether cached metrics exist for a vehicle, regardless of age.
  Future<bool> hasCache(String vehicleId) async {
    await _ensureInitialized();

    if (_database == null) return false;

    try {
      final results = await _database!.query(
        _metricsTable,
        columns: ['vehicle_id'],
        where: 'vehicle_id = ?',
        whereArgs: [vehicleId],
        limit: 1,
      );

      return results.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  Future<void> clearCache(String vehicleId) async {
    await _ensureInitialized();

    if (_database == null) return;

    try {
      await _database!.delete(
        _metricsTable,
        where: 'vehicle_id = ?',
        whereArgs: [vehicleId],
      );
      appLog('MetricsCacheService: Cleared cache for vehicle $vehicleId');
    } catch (e) {
      appLog('MetricsCacheService: Failed to clear cache: $e');
    }
  }

  Future<void> clearAllCaches() async {
    await _ensureInitialized();

    if (_database == null) return;

    try {
      await _database!.delete(_metricsTable);
      appLog('MetricsCacheService: Cleared all caches');
    } catch (e) {
      appLog('MetricsCacheService: Failed to clear all caches: $e');
    }
  }

  Future<int> clearExpiredCaches({Duration? maxAge}) async {
    await _ensureInitialized();

    if (_database == null) return 0;

    try {
      final effectiveMaxAge = maxAge ?? defaultCacheExpiration;
      final cutoff =
          DateTime.now().subtract(effectiveMaxAge).millisecondsSinceEpoch;

      final count = await _database!.delete(
        _metricsTable,
        where: 'updated_at < ?',
        whereArgs: [cutoff],
      );

      if (count > 0) {
        appLog('MetricsCacheService: Cleared $count expired caches');
      }

      return count;
    } catch (e) {
      appLog('MetricsCacheService: Failed to clear expired caches: $e');
      return 0;
    }
  }

  Future<List<String>> getCachedVehicleIds() async {
    await _ensureInitialized();

    if (_database == null) return [];

    try {
      final results = await _database!.query(
        _metricsTable,
        columns: ['vehicle_id'],
      );

      return results.map((row) => row['vehicle_id'] as String).toList();
    } catch (e) {
      appLog('MetricsCacheService: Failed to get cached vehicle IDs: $e');
      return [];
    }
  }

  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
      _isInitialized = false;
    }
  }
}

class CachedMetrics {
  final String vehicleId;
  final Map<String, dynamic> metrics;
  final DateTime updatedAt;
  final String? server;
  final String? username;

  CachedMetrics({
    required this.vehicleId,
    required this.metrics,
    required this.updatedAt,
    this.server,
    this.username,
  });

  Duration get age => DateTime.now().difference(updatedAt);

  bool isStale({Duration threshold = const Duration(minutes: 5)}) {
    return age > threshold;
  }

  @override
  String toString() {
    return 'CachedMetrics(vehicleId: $vehicleId, age: ${age.inMinutes}m, metricsCount: ${_countMetrics(metrics)})';
  }

  int _countMetrics(Map<String, dynamic> map) {
    int count = 0;
    for (final value in map.values) {
      if (value is Map<String, dynamic>) {
        count += _countMetrics(value);
      } else {
        count++;
      }
    }
    return count;
  }
}
