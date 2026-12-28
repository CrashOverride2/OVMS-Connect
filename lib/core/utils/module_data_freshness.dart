/// How old the module's data must be before the user is told.
///
/// Judged by `m/time/utc`, the module's own clock at publish time. Arrival time
/// says nothing on MQTT: a broker hands out retained copies without saying when it
/// received them. The firmware writes `m.time.utc` every second
/// (`ovms_housekeeping.cpp`, Ticker1) and publishes it in every cycle as a V3
/// priority metric, so its age is the module's silence.
library;

import 'package:ovms_connect/core/utils/app_log.dart';

/// [raw], an `m/time/utc` as stored ("2025-01-31 12:34:56 UTC"), as a time; null
/// when it is not one.
DateTime? parseModuleUtc(Object? raw) {
  var text = raw?.toString().trim() ?? '';
  if (text.isEmpty || text == 'N/A') return null;
  if (text.endsWith(' UTC')) text = text.substring(0, text.length - 4).trim();
  final plain = RegExp(r'^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(\.\d+)?$');
  final time = DateTime.tryParse(
      plain.hasMatch(text) ? '${text.replaceFirst(' ', 'T')}Z' : text);
  if (time == null) appLog("Not a module UTC time: '$raw'");
  return time;
}

/// The intervals between a module's publishes: the defaults of
/// `OvmsServerV3::OvmsServerV3()` (`ovms_server_v3.cpp`).
///
/// Users can override them under `server.v3/updatetime.*`, which the app does not
/// read here, so [moduleStaleThreshold] leaves headroom for slower modules.
class ModulePublishInterval {
  ModulePublishInterval._();

  /// `updatetime.on`: the vehicle is switched on.
  static const Duration on = Duration(seconds: 5);

  /// `updatetime.charging`: a charge is in progress.
  static const Duration charging = Duration(seconds: 10);

  /// `updatetime.connected`: at least one app is registered as a peer. The
  /// registration expires 120 s after the last `client/<id>/active`.
  static const Duration connected = Duration(seconds: 10);

  /// `updatetime.awake`: the car is awake but off and unattended.
  static const Duration awake = Duration(seconds: 60);

  /// `updatetime.idle`: parked, nobody watching.
  ///
  /// The minimum gap: the timestamp is taken before transmission, and tick
  /// granularity and radio latency add up. A healthy parked car's newest value is
  /// thus often a little over ten minutes old, so this is no staleness threshold by itself.
  static const Duration idle = Duration(seconds: 600);
}

/// The interval between a module's transmissions on the **V2** link. Fixed in the
/// firmware, not configurable: a peer counter picks between two rates
/// (`OvmsServerV2::Ticker1`). An app's `MP-A` login increments it and triggers a
/// full transmission, so [connected] applies while the app holds the socket.
class V2PublishInterval {
  V2PublishInterval._();

  /// At least one app logged in.
  static const Duration connected = Duration(seconds: 60);

  /// Nobody watching. For reference only: the app's own presence rules it out.
  static const Duration idle = Duration(seconds: 600);
}

/// Below this, the age of the data is not shown. V2's login replay can be minutes
/// or months old, so the status line names the age beside "connected"; in a healthy
/// session it is a few seconds of transit and "(0m)" would be noise.
const Duration kDataAgeDisplayFloor = Duration(minutes: 1);

/// Multiple of the expected interval after which silence counts as stale.
const int _staleFactor = 3;

/// Floor under the scaled interval: while driving (5 s) the threshold would be 15 s
/// and one dropped publish would warn.
const Duration _staleFloor = Duration(seconds: 90);

/// A module clock further ahead of the phone than this is wrong. A few seconds of
/// lead are ordinary.
const Duration _clockAheadTolerance = Duration(seconds: 90);

/// What the connection status line says about the module's data.
enum ModuleDataFreshness {
  /// Within the window the module's publish cadence implies.
  fresh,

  /// Silent for longer than the cadence can explain.
  stale,

  /// A timestamp arrived but is unparseable, or so far ahead of the phone that one
  /// of the clocks is wrong. Says nothing about the age of the data.
  clockInvalid,

  /// The module has never reported `m/time/utc`.
  noTimestamp,

  /// V2 only: the data is [stale] **and** the server says the module is not logged
  /// in. The age is judged first, since a module that dropped seconds ago has not
  /// made the screen wrong.
  vehicleOffline,
}

/// The interval the module is currently expected to publish at. Mirrors the ladder
/// in `ovms_server_v3.cpp` (the `int next = m_updatetime_idle` block) including its
/// order: driving, charging, connected app, awake.
Duration expectedPublishInterval({
  required bool carOn,
  required bool charging,
  required bool hasPeers,
  required bool awake,
}) {
  if (carOn) return ModulePublishInterval.on;
  if (charging) return ModulePublishInterval.charging;
  if (hasPeers) return ModulePublishInterval.connected;
  if (awake) return ModulePublishInterval.awake;
  return ModulePublishInterval.idle;
}

/// How long the module may stay silent before [ModuleDataFreshness.stale].
///
/// Without [hasLiveTraffic] (no non-retained publish on this connection yet) the
/// values may be retained copies up to [ModulePublishInterval.idle] old on a
/// healthy car, so the threshold is based on the idle interval until the module
/// publishes live.
Duration moduleStaleThreshold({
  required bool hasLiveTraffic,
  required bool carOn,
  required bool charging,
  required bool hasPeers,
  required bool awake,
}) {
  final base = hasLiveTraffic
      ? expectedPublishInterval(
          carOn: carOn,
          charging: charging,
          hasPeers: hasPeers,
          awake: awake,
        )
      : ModulePublishInterval.idle;
  final scaled = base * _staleFactor;
  return scaled < _staleFloor ? _staleFloor : scaled;
}

/// The verdict and the numbers behind it.
class ModuleDataStatus {
  const ModuleDataStatus({
    required this.freshness,
    required this.threshold,
    this.age,
  });

  final ModuleDataFreshness freshness;

  /// How long the module has been silent, or null when no timestamp parsed.
  final Duration? age;

  /// The window [age] was judged against, for the status line's explanation.
  final Duration threshold;

  bool get isStale => freshness != ModuleDataFreshness.fresh;
}

/// Judges the module's data age from [moduleUtc], the parsed `m/time/utc`.
/// [timestampReported] says whether the module sent one at all: unparseable is a
/// clock problem, absent a module that does not report the metric.
ModuleDataStatus evaluateModuleData({
  required DateTime? moduleUtc,
  required bool timestampReported,
  required DateTime nowUtc,
  required bool hasLiveTraffic,
  required bool carOn,
  required bool charging,
  required bool hasPeers,
  required bool awake,
}) {
  final threshold = moduleStaleThreshold(
    hasLiveTraffic: hasLiveTraffic,
    carOn: carOn,
    charging: charging,
    hasPeers: hasPeers,
    awake: awake,
  );

  if (moduleUtc == null) {
    return ModuleDataStatus(
      freshness: timestampReported
          ? ModuleDataFreshness.clockInvalid
          : ModuleDataFreshness.noTimestamp,
      threshold: threshold,
    );
  }

  final signedAge = nowUtc.difference(moduleUtc);

  // Too far ahead: one of the clocks is wrong. Not the absolute value, which would
  // report a fast module clock as stale data.
  if (signedAge.isNegative && -signedAge > _clockAheadTolerance) {
    return ModuleDataStatus(
      freshness: ModuleDataFreshness.clockInvalid,
      threshold: threshold,
      age: Duration.zero,
    );
  }

  final age = signedAge.isNegative ? Duration.zero : signedAge;
  return ModuleDataStatus(
    freshness:
        age > threshold ? ModuleDataFreshness.stale : ModuleDataFreshness.fresh,
    threshold: threshold,
    age: age,
  );
}

/// Judges the data age on the V2 transport, where `m/time/utc` never arrives and
/// the fixed V2 cadence applies.
///
/// [moduleDataAsOf] is when the readings were *current*, which `OvmsV2Connection`
/// derives from the server's `T` (age of the stored burst in seconds) and `Z` (car
/// logged in). Arrival time must not be used: at login the server replays the last
/// record of each type, however old, so a months-old state of charge would read as
/// current. Null until the first `T` or `Z`, between handshake and login burst.
///
/// [carOnline] is that `Z`. It only refines the answer: within the window the data
/// is [ModuleDataFreshness.fresh] regardless, past it an offline car turns
/// [ModuleDataFreshness.stale] into [ModuleDataFreshness.vehicleOffline].
ModuleDataStatus evaluateV2ModuleData({
  required DateTime? moduleDataAsOf,
  required DateTime nowUtc,
  bool? carOnline,
}) {
  final threshold = V2PublishInterval.connected * _staleFactor;
  if (moduleDataAsOf == null) {
    return ModuleDataStatus(
      freshness: ModuleDataFreshness.noTimestamp,
      threshold: threshold,
    );
  }
  final signedAge = nowUtc.difference(moduleDataAsOf);
  final age = signedAge.isNegative ? Duration.zero : signedAge;
  final ModuleDataFreshness freshness;
  if (age <= threshold) {
    freshness = ModuleDataFreshness.fresh;
  } else {
    freshness = carOnline == false
        ? ModuleDataFreshness.vehicleOffline
        : ModuleDataFreshness.stale;
  }
  return ModuleDataStatus(
    freshness: freshness,
    threshold: threshold,
    age: age,
  );
}
