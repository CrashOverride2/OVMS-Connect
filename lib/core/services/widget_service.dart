import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:home_widget/home_widget.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/api/widget_metrics_api_service.dart';
import 'package:ovms_connect/core/services/widget_credential_store.dart';
import 'package:ovms_connect/core/services/widget_defaults.dart';
import 'package:ovms_connect/core/services/widget_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/module_data_freshness.dart';

/// Writes the app's data for the home screen widgets into the shared storage
/// that the native widgets read without the app running.
class WidgetService {
  static const String _appGroupId = 'group.CrashOverride.OVMS';
  static const String _iosWidgetKind = 'OVMSWidget';

  // Widget data keys; must match the native code.
  static const String keySoc = 'widget_soc';
  static const String keyRangeEst = 'widget_range_est';
  static const String keyIsCharging = 'widget_is_charging';
  static const String keyChargeDurationFull = 'widget_charge_duration_full';
  static const String keyBatteryTemp = 'widget_battery_temp';
  static const String keyBatteryPower = 'widget_battery_power';
  static const String keyChargePower = 'widget_charge_power';
  static const String keyVehicleOn = 'widget_vehicle_on';
  static const String keyTimestamp = 'widget_timestamp';

  /// When the module reported the data (Unix seconds, `m/time/utc`), for the
  /// age a widget shows. [keyTimestamp] is when it was stored, which for a
  /// silent car is the last fetch. Absent without a module clock (V2); widgets
  /// then use the timestamp.
  static const String keyDataTime = 'widget_data_time';
  static const String keyChargeDurationSoc = 'widget_charge_duration_soc';
  static const String keyChargeLimitSoc = 'widget_charge_limit_soc';
  static const String keySpeed = 'widget_speed';
  static const String keyOdometer = 'widget_odometer';
  static const String keyChargeVoltage = 'widget_charge_voltage';
  static const String keyChargeCurrent = 'widget_charge_current';
  static const String keyRangeIdeal = 'widget_range_ideal';
  static const String keyVoltage12v = 'widget_voltage_12v';
  static const String keyCabinTemp = 'widget_cabin_temp';
  static const String keyAmbientTemp = 'widget_ambient_temp';
  static const String keyLocked = 'widget_locked';
  static const String keyVehicleId = 'widget_vehicle_id';

  // The app's theme for widgets set to "App"; see [saveAppTheme].
  static const String keyAppThemeMode = 'widget_app_theme_mode';
  static const String keyAppPaletteDark = 'widget_app_palette_dark';
  static const String keyAppPaletteLight = 'widget_app_palette_light';

  /// Every key of a vehicle's data except the timestamp. A write removes those
  /// it has no value for, or a widget following the active vehicle would draw
  /// the previous car's values under the new car's name.
  static const List<String> vehicleDataKeys = [
    keySoc,
    keyRangeEst,
    keyIsCharging,
    keyChargeDurationFull,
    keyBatteryTemp,
    keyBatteryPower,
    keyChargePower,
    keyVehicleOn,
    keyChargeDurationSoc,
    keyChargeLimitSoc,
    keySpeed,
    keyOdometer,
    keyChargeVoltage,
    keyChargeCurrent,
    keyRangeIdeal,
    keyVoltage12v,
    keyCabinTemp,
    keyAmbientTemp,
    keyLocked,
    keyDataTime,
  ];

  /// The metrics the widgets can draw, as MQTT sub-topics: which arriving
  /// metrics are worth a widget write, and part of the subscription for
  /// inactive vehicles ([otherVehicleTopics]).
  ///
  /// Must contain everything the widgets' field picker offers, since the choice
  /// is made on the device. Dotted form: [WidgetMetricsApiService.metricNames],
  /// whose extras (speed, charge voltage/current) are stored but never drawn.
  static const List<String> metricTopics = [
    'v/b/soc',
    'v/b/range/est',
    'v/b/range/ideal',
    'v/c/charging',
    'v/c/duration/full',
    'v/b/temp',
    'v/b/power',
    'v/c/power',
    'v/e/on',
    'v/c/duration/soc',
    'v/c/limit/soc',
    'v/p/odometer',
    'v/b/12v/voltage',
    'v/e/cabintemp',
    'v/e/temp',
    'v/e/locked',
  ];

  /// What is subscribed for the vehicles the app is not connected to: the drawn
  /// metrics and the module's clock for [keyDataTime], which on its own is no
  /// reason to write.
  static const List<String> otherVehicleTopics = [
    ...metricTopics,
    'm/time/utc',
  ];

  /// A module that reports an earlier time has no clock yet.
  static final DateTime _oldestModuleTime = DateTime.utc(2020);

  /// [raw], an `m/time/utc`, as [keyDataTime] stores it. Null for no usable
  /// time; never in the future, whatever the module's clock says.
  int? _dataTime(Object? raw) {
    final time = parseModuleUtc(raw);
    if (time == null || time.isBefore(_oldestModuleTime)) return null;
    final now = _now();
    return (time.isAfter(now) ? now : time).millisecondsSinceEpoch ~/ 1000;
  }

  /// Minimum spacing between two writes while the app is on screen.
  static const Duration foregroundInterval = Duration(seconds: 10);

  /// Minimum spacing in the background, where the connection survives for a
  /// while.
  static const Duration backgroundInterval = Duration(minutes: 1);

  /// How long an unchanged reading may sit before it is written again anyway,
  /// so a parked car does not reach the native widgets' 24 h staleness cutoff.
  static const Duration _heartbeat = Duration(minutes: 10);

  bool _initialized = false;
  DateTime? _lastUpdateTime;

  /// The drawn values as of the last write; see [updateWidgetData].
  String? _lastDigest;

  /// The digest of the newest write started, which the change detection
  /// compares with. [_lastDigest] is not enough: while a write released by
  /// [writeTimeout] still runs, a return to the previous reading would be
  /// skipped as unchanged and the late write would land over it.
  String? _startedDigest;

  /// A write the rate limit deferred. Never dropped: the last message before a
  /// car goes quiet is the one worth showing.
  Timer? _pendingUpdate;

  /// When [_pendingUpdate] fires.
  DateTime? _pendingDueAt;

  /// The arguments of the newest deferred call (deferred by the rate limit or a
  /// write in flight). The deferred write takes them from here, not from the
  /// call that armed the timer, whose prefix may belong to a vehicle switched
  /// away from.
  _DeferredWrite? _deferred;

  /// A write of the active vehicle is under way. Rate limit and change detection
  /// read state that is only set once the awaited platform write is done, so
  /// without this a burst of retained values passes both checks repeatedly.
  bool _writeInFlight = false;

  /// How long a write may hold [_writeInFlight]. A platform call that never
  /// answers would otherwise defer every later reading for good. After this the
  /// flag is released, the deferred call runs, and the stuck write goes on.
  @visibleForTesting
  static Duration writeTimeout = const Duration(seconds: 30);

  /// Counts the started writes of the active vehicle's data. A write checks it
  /// before every platform call and before its bookkeeping, and stops once a
  /// newer one has started: a late write released by [writeTimeout] must not
  /// overwrite newer data or digests. Only the call it is stuck in can land.
  int _writeGeneration = 0;

  /// Awaited where a write starts, past the change detection. On the VM there is
  /// no platform await, so tests use this to open the window real platforms
  /// have.
  @visibleForTesting
  Future<void> Function()? debugBeforeWrite;

  /// The clock behind the rate limit, the heartbeat and the timestamps, for
  /// tests under `fakeAsync`.
  @visibleForTesting
  DateTime Function() debugNow = DateTime.now;

  DateTime _now() => debugNow();

  /// Minimum spacing of [refreshInactiveVehicles], which runs on every fresh
  /// connection, and a flaky link reconnects often.
  static const Duration inactiveRefreshInterval = Duration(minutes: 15);

  final WidgetMetricsApiService _metricsApi;

  /// Null where there are no widgets (tests on the VM, desktop).
  final WidgetStorage? _storage;
  DateTime? _lastInactiveRefresh;

  /// Latest known values per non-active vehicle, keyed as in
  /// [WidgetMetricsApiService]. Not cleared on write: a later single metric must
  /// not look like a vehicle without a state of charge.
  final Map<String, Map<String, String>> _otherVehicleMetrics = {};

  /// Vehicles with something unwritten, and the timer that will write them.
  final Set<String> _otherVehiclesDirty = {};
  Timer? _otherVehicleFlush;

  /// Per non-active vehicle: what was last written, and when, for the same
  /// change detection as in [updateWidgetData].
  final Map<String, String> _otherVehicleDigests = {};
  final Map<String, DateTime> _otherVehicleWrites = {};

  /// How long the first values of a vehicle are collected, so the burst of
  /// retained values after a subscription becomes one write.
  static const Duration _sidecarBurstWindow = Duration(seconds: 2);

  /// Which vehicle is active, asked at the moment a non-active vehicle's
  /// snapshot is written. Until the provider sets it, [_lastActiveVehicleId]
  /// stands in.
  String? Function()? activeVehicleIdSource;

  /// The vehicle of the latest [updateWidgetFromMetrics]/[updateWidgetData] or
  /// [refreshInactiveVehicles] call.
  String? _lastActiveVehicleId;

  String? get _activeVehicleId {
    final source = activeVehicleIdSource;
    return source != null ? source() : _lastActiveVehicleId;
  }

  bool _isActive(String vehicleId) => vehicleId == _activeVehicleId;

  /// [vehicleId] is written through the active path from now on. Drops what the
  /// other-vehicle path still holds for it: it is older, and a pending flush
  /// would write it over the active path's keys with a fresh timestamp.
  void _noteActiveVehicle(String? vehicleId) {
    if (vehicleId == null || vehicleId.isEmpty) return;
    _lastActiveVehicleId = vehicleId;
    _otherVehiclesDirty.remove(vehicleId);
    _otherVehicleMetrics.remove(vehicleId);
  }

  /// [metricsApi] and [storage] are injectable for tests; the defaults are the
  /// configured PyOVMS server and the platform's storage.
  WidgetService({
    WidgetMetricsApiService? metricsApi,
    WidgetStorage? storage,
  })  : _metricsApi = metricsApi ?? WidgetMetricsApiService(),
        _storage = storage ?? WidgetStorage.forPlatform();

  /// Sets the iOS App Group, applies a queued [saveAppTheme] and migrates the
  /// legacy API key.
  Future<void> initialize() async {
    if (_initialized) return;

    try {
      if (Platform.isIOS) {
        await HomeWidget.setAppGroupId(_appGroupId);
      }

      _initialized = true;
      // Before the next await: a [saveAppTheme] arriving during it writes at
      // once, and the older queued one must not land after it.
      final pendingTheme = _pendingAppTheme;
      _pendingAppTheme = null;
      if (pendingTheme != null) unawaited(pendingTheme());
      // Only now: on iOS the App Group has to be set before the legacy value
      // can be read from it.
      await WidgetCredentialStore.migrateLegacyKey();
      appLog('WidgetService: Initialized successfully');
    } catch (e) {
      appLog('WidgetService: Error during initialization: $e');
    }
  }

  /// Stores the vehicle's current values and reloads the widgets, unless
  /// nothing they draw has changed.
  Future<void> updateWidgetData({
    required String? vehicleId,
    required double? soc,
    required dynamic rangeEst,
    required bool isCharging,
    required int? chargeDurationFull,
    required double? batteryTemp,
    required double? batteryPower,
    required double? chargePower,
    required bool vehicleOn,
    int? chargeDurationSoc,
    int? chargeLimitSoc,
    double? speed,
    double? odometer,
    double? chargeVoltage,
    double? chargeCurrent,
    double? rangeIdeal,
    double? voltage12v,
    double? cabinTemp,
    double? ambientTemp,
    bool? locked,
    Object? moduleUtc,
  }) async {
    if (!_initialized) {
      appLog('WidgetService: Not initialized, cannot update widget data');
      return;
    }
    _noteActiveVehicle(vehicleId);

    // The native side takes a fresh timestamp as proof that the other keys are
    // there, so writing one without a SOC would draw "0 %" instead of
    // "no data".
    if (soc == null) {
      appLog('WidgetService: No SOC for $vehicleId yet, leaving widget data untouched');
      return;
    }

    int? startedGeneration;
    try {
      // Unparsable is absent, not 0.
      final rangeValue = switch (rangeEst) {
        final num v => v.toDouble(),
        final String v => double.tryParse(v),
        _ => null,
      };

      // Absent values are left out, not written as 0: a widget hides a field
      // the module never reported, and a sub-zero temperature is real.
      final values = <String, Object>{
        keySoc: soc,
        if (rangeValue != null) keyRangeEst: rangeValue,
        keyIsCharging: isCharging,
        if (chargeDurationFull != null)
          keyChargeDurationFull: chargeDurationFull,
        if (batteryTemp != null) keyBatteryTemp: batteryTemp,
        if (batteryPower != null) keyBatteryPower: batteryPower,
        if (chargePower != null) keyChargePower: chargePower,
        keyVehicleOn: vehicleOn,
        if (chargeDurationSoc != null) keyChargeDurationSoc: chargeDurationSoc,
        if (chargeLimitSoc != null) keyChargeLimitSoc: chargeLimitSoc,
        if (speed != null) keySpeed: speed,
        if (odometer != null) keyOdometer: odometer,
        if (chargeVoltage != null) keyChargeVoltage: chargeVoltage,
        if (chargeCurrent != null) keyChargeCurrent: chargeCurrent,
        if (rangeIdeal != null) keyRangeIdeal: rangeIdeal,
        if (voltage12v != null) keyVoltage12v: voltage12v,
        if (cabinTemp != null) keyCabinTemp: cabinTemp,
        if (ambientTemp != null) keyAmbientTemp: ambientTemp,
        if (locked != null) keyLocked: locked,
        if (_dataTime(moduleUtc) case final time?) keyDataTime: time,
      };

      final digest = '$vehicleId|${drawnDigest(values)}';

      final now = _now();
      if (digest == _startedDigest &&
          _lastUpdateTime != null &&
          now.difference(_lastUpdateTime!) < _heartbeat) {
        // Nothing on screen would change. On iOS every `updateWidget` spends
        // from WidgetKit's daily reload budget; once it is gone, the widgets are
        // no longer reloaded at all.
        return;
      }

      // Last: readers take it as proof that the rest is there.
      values[keyTimestamp] = now.millisecondsSinceEpoch ~/ 1000;

      final generation = ++_writeGeneration;
      startedGeneration = generation;
      _startedDigest = digest;
      void ensureCurrent() {
        if (generation != _writeGeneration) throw const _SupersededWrite();
      }

      await debugBeforeWrite?.call();
      ensureCurrent();

      // Every value goes under the bare key (the active vehicle) and under the
      // vehicle's own key (a widget configured for it), removals included, in
      // one platform call.
      final storage = _storage;
      if (storage != null) {
        final absent = [
          for (final key in vehicleDataKeys)
            if (!values.containsKey(key)) ...[
              key,
              if (vehicleId != null) '${key}_$vehicleId',
            ],
          // Bare values without a vehicle must not serve as a fallback.
          if (vehicleId == null) keyVehicleId,
        ];
        final batch = <String, Object>{
          // The extension's fallback for a widget with no vehicle.
          if (vehicleId != null && Platform.isIOS)
            'active_vehicle_id': vehicleId,
          // In [values]' order: the timestamp stays the last key written.
          for (final entry in values.entries) ...{
            // The bare keys' owner, checked by a widget following the active
            // vehicle. Must come after the bare values (iOS writes in order, and
            // an earlier owner would vouch for the previous car's) and before
            // the timestamp.
            if (entry.key == keyTimestamp && vehicleId != null)
              keyVehicleId: vehicleId,
            entry.key: entry.value,
            if (vehicleId != null) '${entry.key}_$vehicleId': entry.value,
          },
        };
        ensureCurrent();
        await storage.apply(remove: absent, values: batch);
      }
      appLog('WidgetService: Saved widget data - Vehicle: $vehicleId, SOC: $soc, Range: $rangeValue, IsCharging: $isCharging');

      ensureCurrent();
      _lastUpdateTime = _now();
      _lastDigest = digest;

      await _updateWidget();

      appLog('WidgetService: Widget data updated successfully');
    } on _SupersededWrite {
      appLog('WidgetService: A late write gave way to a newer one');
    } catch (e) {
      // A failed write shows nothing new: the next call may try again.
      if (startedGeneration == _writeGeneration) _startedDigest = _lastDigest;
      appLog('WidgetService: Error updating widget data: $e');
    }
  }

  /// Every stored value a widget can draw, with the precision it is drawn at
  /// (null: compared as is). Speed, battery power, charge voltage and current
  /// are left out: no widget offers them, and they change every second while
  /// driving.
  static const Map<String, int?> _drawnPrecision = {
    keySoc: 0,
    keyRangeEst: 0,
    keyRangeIdeal: 0,
    keyIsCharging: null,
    keyChargeDurationFull: null,
    keyBatteryTemp: 1,
    keyChargePower: 1,
    keyOdometer: 0,
    keyChargeLimitSoc: null,
    keyVoltage12v: 1,
    keyCabinTemp: 1,
    keyAmbientTemp: 1,
    keyLocked: null,
  };

  /// What the widgets would draw from [values]: the change detection's
  /// fingerprint, for the active and every other vehicle.
  @visibleForTesting
  static String drawnDigest(Map<String, Object> values) => [
        for (final MapEntry(key: key, value: digits) in _drawnPrecision.entries)
          switch (values[key]) {
            null => '',
            final num v when digits != null => v.toStringAsFixed(digits),
            final v => '$v',
          },
      ].join('|');

  /// Updates the widgets from the provider's flat [metrics] map. The vehicle id
  /// is taken from the metric topic prefix. Rate limited; a call that comes too
  /// soon is deferred.
  Future<void> updateWidgetFromMetrics(
    Map<String, dynamic> metrics,
    String metricPrefix,
    String? vehicleId, {
    Duration minimumInterval = foregroundInterval,
  }) async {
    if (!_initialized) {
      appLog('WidgetService: Not initialized, cannot update from metrics');
      return;
    }

    if (metricPrefix.isEmpty) {
      appLog('WidgetService: No metric prefix, cannot update widget');
      return;
    }
    _noteActiveVehicle(vehicleId);

    // Deferred, not dropped, or the widget would keep the previous reading until
    // the next message, hours for a parked car. [metrics] is the provider's live
    // map, so the retry reads whatever has arrived by then.
    //
    // During a write, the call is handed to the write's end, not to a timer:
    // only then is [_lastUpdateTime] set to measure the interval from.
    if (_writeInFlight) {
      _deferred = _DeferredWrite(
          metrics, metricPrefix, vehicleId, minimumInterval);
      return;
    }
    if (!shouldUpdate(minimumInterval: minimumInterval)) {
      _deferred = _DeferredWrite(
          metrics, metricPrefix, vehicleId, minimumInterval);
      var due = minimumInterval - _now().difference(_lastUpdateTime!);
      if (due.isNegative) due = Duration.zero;
      final dueAt = _now().add(due);
      // A shorter interval (back in the foreground) may bring the write
      // forward; a longer one never pushes an armed write back.
      if (_pendingUpdate == null || dueAt.isBefore(_pendingDueAt!)) {
        _pendingUpdate?.cancel();
        _pendingDueAt = dueAt;
        _pendingUpdate = Timer(due, _runDeferred);
      }
      return;
    }
    _pendingUpdate?.cancel();
    _pendingUpdate = null;
    _pendingDueAt = null;
    _deferred = null;

    _writeInFlight = true;
    try {
      final soc = metrics['${metricPrefix}v/b/soc'];
      final rangeEst = metrics['${metricPrefix}v/b/range/est'];
      final isCharging = metrics['${metricPrefix}v/c/charging'] == true;
      final chargeDurationFull = metrics['${metricPrefix}v/c/duration/full'];
      final batteryTemp = metrics['${metricPrefix}v/b/temp'];
      final batteryPower = metrics['${metricPrefix}v/b/power'];
      final chargePower = metrics['${metricPrefix}v/c/power'];
      final vehicleOn = metrics['${metricPrefix}v/e/on'] == true;
      final chargeDurationSoc = metrics['${metricPrefix}v/c/duration/soc'];
      final chargeLimitSoc = metrics['${metricPrefix}v/c/limit/soc'];
      final speed = metrics['${metricPrefix}v/p/speed'];
      final odometer = metrics['${metricPrefix}v/p/odometer'];
      final chargeVoltage = metrics['${metricPrefix}v/c/voltage'];
      final chargeCurrent = metrics['${metricPrefix}v/c/current'];
      final rangeIdeal = metrics['${metricPrefix}v/b/range/ideal'];
      final voltage12v = metrics['${metricPrefix}v/b/12v/voltage'];
      final cabinTemp = metrics['${metricPrefix}v/e/cabintemp'];
      final ambientTemp = metrics['${metricPrefix}v/e/temp'];
      final locked = metrics['${metricPrefix}v/e/locked'];
      final moduleUtc = metrics['${metricPrefix}m/time/utc'];

      appLog('WidgetService: Updating widget - Vehicle: $vehicleId, SOC: $soc, Range: $rangeEst, Charging: $isCharging');

      await updateWidgetData(
        vehicleId: vehicleId,
        soc: _toDouble(soc),
        rangeEst: rangeEst,
        isCharging: isCharging,
        chargeDurationFull: _toInt(chargeDurationFull),
        batteryTemp: _toDouble(batteryTemp),
        batteryPower: _toDouble(batteryPower),
        chargePower: _toDouble(chargePower),
        vehicleOn: vehicleOn,
        chargeDurationSoc: _toInt(chargeDurationSoc),
        chargeLimitSoc: _toInt(chargeLimitSoc),
        speed: _toDouble(speed),
        odometer: _toDouble(odometer),
        chargeVoltage: _toDouble(chargeVoltage),
        chargeCurrent: _toDouble(chargeCurrent),
        rangeIdeal: _toDouble(rangeIdeal),
        voltage12v: _toDouble(voltage12v),
        cabinTemp: _toDouble(cabinTemp),
        ambientTemp: _toDouble(ambientTemp),
        locked: _toBool(locked),
        moduleUtc: moduleUtc,
      ).timeout(writeTimeout, onTimeout: () {
        appLog('WidgetService: Widget write still unanswered after '
            '${writeTimeout.inSeconds} s, releasing it');
      });
    } catch (e) {
      appLog('WidgetService: Error updating widget from metrics: $e');
    } finally {
      _writeInFlight = false;
      // A call that arrived during the write is decided now, against the
      // bookkeeping the write has just set.
      if (_deferred != null && _pendingUpdate == null) _runDeferred();
    }
  }

  void _runDeferred() {
    _pendingUpdate = null;
    _pendingDueAt = null;
    final next = _deferred;
    _deferred = null;
    if (next == null) return;
    unawaited(updateWidgetFromMetrics(
        next.metrics, next.metricPrefix, next.vehicleId,
        minimumInterval: next.minimumInterval));
  }

  /// Fills in the widget data of every saved vehicle except the active one from
  /// the server's metric API; MQTT delivers only the active one.
  ///
  /// Called on connect, rate limited to [inactiveRefreshInterval]. Returns the
  /// number of vehicles written. Never throws, so a widget cannot fail the
  /// connection.
  Future<int> refreshInactiveVehicles({
    required List<String> vehicleIds,
    required String? activeVehicleId,
  }) async {
    if (!_initialized) {
      appLog('WidgetService: Not initialized, cannot refresh other vehicles');
      return 0;
    }

    _noteActiveVehicle(activeVehicleId);
    final targets = vehicleIds
        .where((id) => id.isNotEmpty && id != activeVehicleId && !_isActive(id))
        .toSet();
    if (targets.isEmpty) return 0;

    final now = _now();
    if (_lastInactiveRefresh != null &&
        now.difference(_lastInactiveRefresh!) < inactiveRefreshInterval) {
      return 0;
    }
    _lastInactiveRefresh = now;

    var written = 0;
    for (final vehicleId in targets) {
      // Checked again per vehicle and after the fetch: a switch during the loop
      // hands that vehicle's keys to the active path.
      if (_isActive(vehicleId)) continue;
      try {
        final metrics = await _metricsApi.fetchMetrics(vehicleId);
        if (_isActive(vehicleId)) continue;
        // Merged, not replaced: the subscription path may know values this
        // answer lacks, and vice versa.
        final known = _otherVehicleMetrics.putIfAbsent(vehicleId, () => {})
          ..addAll(metrics);
        if (await _saveVehicleSnapshot(vehicleId, known)) written++;
      } on OvmsApiException catch (e) {
        appLog('WidgetService: Could not refresh widget data for a vehicle: $e');
        // A rejected key or an unconfigured server is the same answer for every
        // remaining vehicle.
        if (e.kind == OvmsApiErrorKind.unauthorized ||
            e.kind == OvmsApiErrorKind.notConfigured) {
          break;
        }
      } catch (e) {
        appLog('WidgetService: Unexpected error refreshing widget data: $e');
        break;
      }
    }

    if (written > 0) {
      appLog('WidgetService: Refreshed widget data for $written other vehicle(s)');
      await _updateWidget();
    }
    return written;
  }

  /// Takes a metric of a vehicle the app is not connected to, from the
  /// provider's subscription to [otherVehicleTopics] (a plain MQTT broker has no
  /// API to ask). Such readings must never reach `metrics`, the active vehicle's
  /// model.
  ///
  /// [relativeTopic] is the part after `…/metric/`, e.g. `v/b/soc`.
  void ingestOtherVehicleMetric({
    required String vehicleId,
    required String relativeTopic,
    required String payload,
  }) {
    if (!_initialized || vehicleId.isEmpty || payload.isEmpty) return;
    // If the source says this vehicle is active, the user has just switched to
    // it and this is a late message of the old subscription. Otherwise the
    // provider's routing proves it is not active, so the stand-in is corrected.
    if (activeVehicleIdSource?.call() == vehicleId) return;
    if (_lastActiveVehicleId == vehicleId) _lastActiveVehicleId = null;

    _otherVehicleMetrics.putIfAbsent(vehicleId, () => {})[
        relativeTopic.replaceAll('/', '.')] = payload;
    _otherVehiclesDirty.add(vehicleId);

    // A vehicle never written gets the short burst window, so its widget fills
    // in quickly; afterwards the background spacing applies, since each write
    // costs an iOS reload.
    final delay = _otherVehicleWrites.containsKey(vehicleId)
        ? backgroundInterval
        : _sidecarBurstWindow;
    _otherVehicleFlush ??= Timer(delay, _flushOtherVehicles);
  }

  Future<void> _flushOtherVehicles() async {
    _otherVehicleFlush = null;
    final pending = _otherVehiclesDirty.toList();
    _otherVehiclesDirty.clear();

    var written = 0;
    for (final vehicleId in pending) {
      // Switched to while the flush waited: the active path writes it now.
      if (_isActive(vehicleId)) continue;
      final values = _otherVehicleMetrics[vehicleId];
      if (values == null) continue;
      try {
        if (await _saveVehicleSnapshot(vehicleId, values)) written++;
      } catch (e) {
        appLog('WidgetService: Could not store widget data for a vehicle: $e');
      }
    }

    if (written > 0) await _updateWidget();
  }

  /// Stores one vehicle's snapshot under its own keys only. Never under the bare
  /// `widget_<metric>` ones, which describe the active vehicle.
  ///
  /// Returns false and writes nothing without a state of charge (the timestamp
  /// must not be written without one), or when nothing the widget draws has
  /// changed since the last write.
  Future<bool> _saveVehicleSnapshot(
      String vehicleId, Map<String, String> metrics) async {
    double? number(String metric) => double.tryParse(metrics[metric] ?? '');
    int? whole(String metric) => number(metric)?.round();
    bool? flag(String metric) => switch (metrics[metric]?.toLowerCase()) {
          'yes' || 'true' || '1' => true,
          'no' || 'false' || '0' => false,
          _ => null,
        };

    final soc = number('v.b.soc');
    if (soc == null) {
      appLog('WidgetService: No SOC known for a non-active vehicle, skipping it');
      return false;
    }

    final values = <String, Object>{
      keySoc: soc,
      if (number('v.b.range.est') case final v?) keyRangeEst: v,
      if (flag('v.c.charging') case final v?) keyIsCharging: v,
      if (whole('v.c.duration.full') case final v?) keyChargeDurationFull: v,
      if (number('v.b.temp') case final v?) keyBatteryTemp: v,
      if (number('v.b.power') case final v?) keyBatteryPower: v,
      if (number('v.c.power') case final v?) keyChargePower: v,
      if (flag('v.e.on') case final v?) keyVehicleOn: v,
      if (whole('v.c.duration.soc') case final v?) keyChargeDurationSoc: v,
      if (whole('v.c.limit.soc') case final v?) keyChargeLimitSoc: v,
      if (number('v.p.speed') case final v?) keySpeed: v,
      if (number('v.p.odometer') case final v?) keyOdometer: v,
      if (number('v.c.voltage') case final v?) keyChargeVoltage: v,
      if (number('v.c.current') case final v?) keyChargeCurrent: v,
      if (number('v.b.range.ideal') case final v?) keyRangeIdeal: v,
      if (number('v.b.12v.voltage') case final v?) keyVoltage12v: v,
      if (number('v.e.cabintemp') case final v?) keyCabinTemp: v,
      if (number('v.e.temp') case final v?) keyAmbientTemp: v,
      if (flag('v.e.locked') case final v?) keyLocked: v,
      if (_dataTime(metrics['m.time.utc']) case final v?) keyDataTime: v,
    };

    // The same rule and fields as in [updateWidgetData], per vehicle.
    final digest = drawnDigest(values);
    final lastWrite = _otherVehicleWrites[vehicleId];
    if (digest == _otherVehicleDigests[vehicleId] &&
        lastWrite != null &&
        _now().difference(lastWrite) < _heartbeat) {
      return false;
    }
    // Last: readers take it as proof that the rest is there.
    values[keyTimestamp] = _now().millisecondsSinceEpoch ~/ 1000;

    // Nothing is removed here: a key this run does not know may be the native
    // worker's fresher reading.
    final storage = _storage;
    if (storage != null) {
      await storage.apply(values: {
        for (final entry in values.entries)
          '${entry.key}_$vehicleId': entry.value,
      });
    }
    _otherVehicleDigests[vehicleId] = digest;
    _otherVehicleWrites[vehicleId] = _now();
    _storedSnapshots++;
    return true;
  }

  int _storedSnapshots = 0;

  /// How many snapshots of non-active vehicles were written this run, so tests
  /// can see the coalescing and the change detection.
  @visibleForTesting
  int get storedVehicleSnapshots => _storedSnapshots;

  /// The Android widget providers by class name. The strip and the mini widget
  /// are providers of their own, so each has to be told.
  static const List<String> _androidWidgetNames = [
    'OVMSWidgetProvider',
    'OVMSStripWidgetProvider',
    'OVMSMiniWidgetProvider',
  ];

  /// Makes the native widgets reload their data.
  Future<void> _updateWidget() async {
    try {
      if (Platform.isIOS) {
        await HomeWidget.updateWidget(
          iOSName: _iosWidgetKind,
        );
      } else if (Platform.isAndroid) {
        for (final name in _androidWidgetNames) {
          await HomeWidget.updateWidget(androidName: name);
        }
      }
    } catch (e) {
      appLog('WidgetService: Error triggering widget update: $e');
    }
  }
  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value);
    if (value is num) return value.toDouble();
    return null;
  }

  /// Null for anything that is not a yes or a no, so a lock state the module
  /// never sent is not drawn as "unlocked".
  bool? _toBool(dynamic value) => switch (value) {
        final bool v => v,
        final num v => v != 0,
        final String v => switch (v.toLowerCase()) {
            'yes' || 'true' || '1' => true,
            'no' || 'false' || '0' => false,
            _ => null,
          },
        _ => null,
      };

  int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value);
    if (value is num) return value.toInt();
    return null;
  }

  /// Whether [minimumInterval] has passed since the last update.
  bool shouldUpdate({Duration minimumInterval = const Duration(seconds: 10)}) {
    if (_lastUpdateTime == null) return true;
    return _now().difference(_lastUpdateTime!) >= minimumInterval;
  }

  /// Stores server and API key where the native widget code reads them for its
  /// own fetches.
  Future<void> saveWidgetAPIConfig({
    required String server,
    required String apiKey,
  }) async {
    if (!_initialized) {
      appLog('WidgetService: Not initialized, cannot save API config');
      return;
    }

    _apiConfigDropped = false;
    try {
      // The server is no secret and stays an ordinary preference; the key goes
      // to the store the native widget code reads it from.
      if (Platform.isAndroid) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('widget_api_server', server);
        appLog('WidgetService: Saved API server to Android SharedPreferences');
      } else if (Platform.isIOS) {
        await HomeWidget.saveWidgetData<String>('widget_api_server', server);
        appLog('WidgetService: Saved API server to iOS App Group');
      }
      await WidgetCredentialStore.saveApiKey(apiKey);
    } catch (e) {
      appLog('WidgetService: Error saving API config: $e');
    }
  }

  /// Whether [dropWidgetAPIConfig] has run since the configuration was last
  /// saved; every connect asks for it.
  static bool _apiConfigDropped = false;

  /// Takes server and key back from the native widget code, for a server without
  /// the PyOVMS API. Otherwise the widgets would keep asking the previous server
  /// and draw its answers over what the app writes.
  Future<void> dropWidgetAPIConfig() async {
    if (_apiConfigDropped) return;
    _apiConfigDropped = true;
    try {
      if (Platform.isAndroid) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('widget_api_server');
      } else if (Platform.isIOS) {
        await WidgetDefaults.remove(const ['widget_api_server']);
      }
      await WidgetCredentialStore.saveApiKey('');
    } catch (e) {
      _apiConfigDropped = false;
      appLog('WidgetService: Error dropping the API config: $e');
    }
  }

  /// Removes a deleted vehicle's own keys and what is still held of it. The bare
  /// keys go with the next write of the active vehicle; they name their owner
  /// ([keyVehicleId]).
  Future<void> forgetVehicle(String vehicleId) async {
    if (vehicleId.isEmpty) return;
    _otherVehiclesDirty.remove(vehicleId);
    _otherVehicleMetrics.remove(vehicleId);
    _otherVehicleDigests.remove(vehicleId);
    _otherVehicleWrites.remove(vehicleId);
    try {
      await _storage?.apply(remove: [
        for (final key in vehicleDataKeys) '${key}_$vehicleId',
        '${keyTimestamp}_$vehicleId',
      ]);
      await _updateWidget();
    } catch (e) {
      appLog('WidgetService: Could not remove the data of a vehicle: $e');
    }
  }

  /// Stores the unit system preference for the widgets.
  Future<void> saveUnitSystemPreference({
    required bool useImperial,
  }) async {
    if (!_initialized) {
      appLog('WidgetService: Not initialized, cannot save unit preference');
      return;
    }

    try {
      if (Platform.isAndroid) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('widget_use_imperial', useImperial);
        appLog('WidgetService: Saved unit preference to Android SharedPreferences: imperial=$useImperial');
      } else if (Platform.isIOS) {
        await HomeWidget.saveWidgetData<bool>('widget_use_imperial', useImperial);
        appLog('WidgetService: Saved unit preference to iOS App Group: imperial=$useImperial');
      }
    } catch (e) {
      appLog('WidgetService: Error saving unit preference: $e');
    }
  }

  /// Stores the temperature unit preference for the widgets.
  Future<void> saveTemperatureUnitPreference({
    required bool useFahrenheit,
  }) async {
    if (!_initialized) {
      appLog('WidgetService: Not initialized, cannot save temperature preference');
      return;
    }

    try {
      if (Platform.isAndroid) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('widget_use_fahrenheit', useFahrenheit);
        appLog('WidgetService: Saved temperature preference to Android SharedPreferences: fahrenheit=$useFahrenheit');
      } else if (Platform.isIOS) {
        await HomeWidget.saveWidgetData<bool>('widget_use_fahrenheit', useFahrenheit);
        appLog('WidgetService: Saved temperature preference to iOS App Group: fahrenheit=$useFahrenheit');
      }
    } catch (e) {
      appLog('WidgetService: Error saving temperature preference: $e');
    }
  }

  /// What the widgets have stored, as `mode|dark|light`, so an unchanged theme
  /// costs neither a write nor an iOS reload. Read back from the store on the
  /// first export of a run.
  String? _lastAppThemeDigest;

  /// The newest [saveAppTheme] that came before [initialize] finished; run once
  /// the App Group is set.
  Future<void> Function()? _pendingAppTheme;

  /// Runs exports one after the other, so an older one never lands over a newer
  /// one and each compares with what the previous one stored.
  Future<void> _appThemeChain = Future.value();

  /// Hands the app's theme to the widgets whose theme is set to "App".
  ///
  /// [mode] is `system`, `light` or `dark`; the palettes are the role colors as
  /// six-digit hex, keyed as the native readers expect (`background`, `text`,
  /// `textSecondary`, `textTertiary`, `accent`, `success`, `warning`, `danger`).
  /// Both are always written: under `system` the widget follows the OS setting.
  Future<void> saveAppTheme({
    required String mode,
    required Map<String, String> darkPalette,
    required Map<String, String> lightPalette,
  }) async {
    if (!_initialized) {
      _pendingAppTheme = () => saveAppTheme(
          mode: mode, darkPalette: darkPalette, lightPalette: lightPalette);
      return;
    }
    final storage = _storage;
    if (storage == null) return;
    final dark = jsonEncode(darkPalette);
    final light = jsonEncode(lightPalette);
    final run = _appThemeChain
        .then((_) => _writeAppTheme(storage, mode, dark, light));
    _appThemeChain = run;
    await run;
  }

  Future<void> _writeAppTheme(
      WidgetStorage storage, String mode, String dark, String light) async {
    final digest = '$mode|$dark|$light';
    try {
      _lastAppThemeDigest ??= [
        await storage.readString(keyAppThemeMode),
        await storage.readString(keyAppPaletteDark),
        await storage.readString(keyAppPaletteLight),
      ].join('|');
      if (digest == _lastAppThemeDigest) return;
      await storage.apply(values: {
        keyAppThemeMode: mode,
        keyAppPaletteDark: dark,
        keyAppPaletteLight: light,
      });
      _lastAppThemeDigest = digest;
      await _updateWidget();
    } catch (e) {
      // Unknown what landed: the next export writes again.
      _lastAppThemeDigest = null;
      appLog('WidgetService: Error saving app theme: $e');
    }
  }

  /// Calls [callback] when the user taps a widget.
  void registerWidgetTapCallback(Function(Uri?) callback) {
    HomeWidget.widgetClicked.listen((uri) {
      appLog('WidgetService: Widget tapped with URI: $uri');
      callback(uri);
    });
  }

  /// Cancels deferred updates. Only matters in tests and on a hot restart: the
  /// provider owns this service for the life of the app.
  void dispose() {
    _pendingUpdate?.cancel();
    _pendingUpdate = null;
    _pendingDueAt = null;
    _deferred = null;
    _otherVehicleFlush?.cancel();
    _otherVehicleFlush = null;
    _metricsApi.dispose();
  }

  DateTime? get lastUpdateTime => _lastUpdateTime;

  bool get isInitialized => _initialized;
}

/// Thrown inside a write that a newer one has overtaken; ends it quietly.
class _SupersededWrite implements Exception {
  const _SupersededWrite();
}

/// The arguments of a deferred [WidgetService.updateWidgetFromMetrics] call.
class _DeferredWrite {
  const _DeferredWrite(
      this.metrics, this.metricPrefix, this.vehicleId, this.minimumInterval);

  final Map<String, dynamic> metrics;
  final String metricPrefix;
  final String? vehicleId;
  final Duration minimumInterval;
}
