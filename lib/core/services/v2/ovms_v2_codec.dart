/// Decodes the OVMS V2 record types into the app's metric topic space.
///
/// V2 ships fixed, comma-separated, positional records; the tables here map the
/// positions to relative topics like `v/b/soc`, so `processMessage` ingests V2
/// exactly like MQTT.
///
/// Authority for every index is the module's transmit side
/// (`ovms_server_v2.cpp`, `TransmitMsg*`); `messages.rst` is wrong in several
/// places, noted below. Field numbers in comments are the module's 1-based
/// ones, table indices are 0-based.
library;

/// One decoded reading: relative metric topic and payload, in the string form
/// an MQTT message would have.
typedef V2Reading = MapEntry<String, String>;

/// Miles to kilometres, and mph to km/h.
///
/// V2 distances are converted to metric here. Only V2 follows the module's
/// `units.distance` (`m_units_distance` in `OvmsServerV2`); MQTT always
/// publishes native metric units. V2 states its unit in `S` field 2, so the app
/// receives the same stream as over MQTT.
///
/// In return the app must never be in `UnitSystem.imperial` ("as received") on
/// a V2 session; see `OvmsDataProvider._matchAppUnitsToV2`.
const double kV2MileToKm = 1.609344;

/// How a field is converted on its way to the metric.
enum _Scale {
  none,

  /// Wire carries tenths of the unit (odometer, trip meter, charge energy).
  tenths,

  /// Wire carries `0`/`1` where MQTT has `no`/`yes`. Must be converted:
  /// `parseMetricPayload` makes digits an `int`, and `getMetric<bool>` would
  /// return null.
  flag,

  /// Wire carries signal quality 0…31 for a metric in dBm
  /// (`TransmitMsgFirmware`). Converted back with the firmware's own
  /// `UnitConvert`: `-113 + 2v` for `v <= 31`.
  signalQuality,
}

class _Field {
  const _Field(
    this.index,
    this.topic, {
    this.scale = _Scale.none,
    this.text = false,
    this.unsetIfMinusOne = false,
    this.followsDistanceUnit = false,
  });

  final int index;
  final String topic;
  final _Scale scale;

  /// The module converted this field by the `K`/`M` flag in `S` field 2; see
  /// [kV2MileToKm].
  ///
  /// Exactly eleven fields, from the calls that pass `m_units_distance` or
  /// `units_speed`: five in `S`, three in `L`, two in `D`, one in `X`. Service
  /// range (`F` 7) is always km, and `D` 9 (speed) is never converted.
  final bool followsDistanceUnit;

  /// Field went through the module's `mp_encode` and needs its line breaks
  /// back; see [decodeMpEncodedText].
  final bool text;

  /// `-1` means "not known" for this field and is skipped.
  final bool unsetIfMinusOne;
}

class _Bit {
  const _Bit(this.mask, this.topic);

  final int mask;
  final String topic;
}

class _BitField {
  const _BitField(this.index, this.bits);

  final int index;
  final List<_Bit> bits;
}

// S: status and charging (ovms_server_v2.cpp:1092)

/// Fields not mapped, and why:
///
/// * 2 (`K`/`M`) is not a metric; see [v2DistanceUnit].
/// * 11, 18, 25, 26, 27, 31 are hardcoded `0` in the module.
/// * 14 and 15 repeat the textual state (5) and mode (6) as numbers.
/// * 21 is `min(28, 29)`, both of which are mapped.
/// * 24 (cooldown) is inverted (`0` = active, `-1` = inactive) and duplicates
///   Doors3 bit 1 in the `D` record.
/// * 32 is battery power, but only while charging and with the sign flipped;
///   `L` field 10 always has it correctly signed.
const List<_Field> _statusFields = <_Field>[
  _Field(0, 'v/b/soc'), //                                    1
  _Field(2, 'v/c/voltage'), //                                3
  _Field(3, 'v/c/current'), //                                4
  _Field(4, 'v/c/state'), //                                  5  textual
  _Field(5, 'v/c/mode'), //                                   6  textual
  _Field(6, 'v/b/range/ideal', followsDistanceUnit: true), //  7
  _Field(7, 'v/b/range/est', followsDistanceUnit: true), //    8
  _Field(8, 'v/c/climit'), //                                 9
  _Field(9,
      'v/c/time'), //                                  10  SECONDS, not minutes
  _Field(11, 'v/c/kwh', scale: _Scale.tenths), //             12
  _Field(15, 'v/c/timermode', scale: _Scale.flag), //         16
  _Field(16, 'v/c/timerstart'), //                           17
  _Field(18, 'v/b/cac'), //                                  19
  _Field(19, 'v/c/duration/full'), //                        20
  _Field(21, 'v/c/limit/range', followsDistanceUnit: true), //22
  _Field(22, 'v/c/limit/soc'), //                            23
  _Field(27, 'v/c/duration/range'), //                       28
  _Field(28, 'v/c/duration/soc'), //                         29
  _Field(29, 'v/b/range/full', followsDistanceUnit: true), // 30
  _Field(32, 'v/b/voltage'), //                              33
  _Field(33, 'v/b/soh'), //                                  34
  _Field(34, 'v/c/power'), //                                35
  _Field(35, 'v/c/efficiency'), //                           36
  _Field(36, 'v/b/current'), //                              37
  _Field(37, 'v/b/range/speed', followsDistanceUnit: true), //38
  _Field(38, 'v/c/kwh/grid'), //                             39
  _Field(39, 'v/c/kwh/grid/total'), //                       40
  _Field(40, 'v/b/capacity'), //                             41
  _Field(41, 'v/c/timestamp',
      unsetIfMinusOne: true), //                          42  unix epoch seconds
];

/// Reverse of the module's `chargesubstate_key` (`main/ovms_utils.cpp`): `S`
/// has the substate only as this number, unlike state and mode.
const Map<int, String> _chargeSubstates = <int, String>{
  0x01: 'scheduledstop',
  0x02: 'scheduledstart',
  0x03: 'onrequest',
  0x05: 'timerwait',
  0x07: 'powerwait',
  0x0d: 'stopped',
  0x0e: 'interrupted',
};

// D: doors and environment (ovms_server_v2.cpp:1719)

/// Field 3 is the lock state as `4`/`5`, handled separately below.
///
/// Field 9 (speed) is deliberately not mapped: it is always km/h, while `L`
/// field 7 follows the configured unit. Mapping both would make `v/p/speed`
/// depend on which record arrived last.
const List<_Field> _environmentFields = <_Field>[
  _Field(3, 'v/i/temp'), //                                   4
  _Field(4, 'v/m/temp'), //                                   5
  _Field(5, 'v/b/temp'), //                                   6
  _Field(6, 'v/p/trip',
      scale: _Scale.tenths, followsDistanceUnit: true), //          7
  _Field(7, 'v/p/odometer',
      scale: _Scale.tenths, followsDistanceUnit: true), //          8
  _Field(9, 'v/e/parktime'), //                              10
  _Field(10, 'v/e/temp'), //                                 11
  _Field(14, 'v/b/12v/voltage'), //                          15
  _Field(16, 'v/b/12v/voltage/ref'), //                      17
  _Field(18, 'v/c/temp'), //                                 19
  _Field(19, 'v/b/12v/current'), //                          20
  _Field(20, 'v/e/cabintemp'), //                            21
];

/// The five door/status bitmasks, from the unions at
/// `ovms_server_v2.cpp:57-124`.
///
/// Unlike the protocol documentation says, Doors1 bit 5 (`0x20`) is unused, and
/// the alarm flag is Doors4 bit 1 (`0x02`), not bit 2.
const List<_BitField> _environmentBits = <_BitField>[
  _BitField(0, <_Bit>[
    //                                     1  Doors1
    _Bit(0x01, 'v/d/fl'),
    _Bit(0x02, 'v/d/fr'),
    _Bit(0x04, 'v/d/cp'),
    _Bit(0x08, 'v/c/pilot'),
    _Bit(0x10, 'v/c/charging'),
    _Bit(0x40, 'v/e/handbrake'),
    _Bit(0x80, 'v/e/on'),
  ]),
  _BitField(1, <_Bit>[
    //                                     2  Doors2
    _Bit(0x08, 'v/e/locked'),
    _Bit(0x10, 'v/e/valet'),
    _Bit(0x20, 'v/e/headlights'),
    _Bit(0x40, 'v/d/hood'),
    _Bit(0x80, 'v/d/trunk'),
  ]),
  _BitField(11, <_Bit>[
    //                                   12  Doors3
    _Bit(0x01, 'v/e/awake'),
    _Bit(0x02, 'v/e/cooling'),
  ]),
  _BitField(15, <_Bit>[
    //                                   16  Doors4
    _Bit(0x02, 'v/e/alarm'),
  ]),
  _BitField(17, <_Bit>[
    //                                   18  Doors5
    _Bit(0x01, 'v/d/rl'),
    _Bit(0x02, 'v/d/rr'),
    _Bit(0x10, 'v/e/charging12v'),
    _Bit(0x20, 'v/e/aux12v'),
    _Bit(0x80, 'v/e/hvac'),
  ]),
];

// L: location (ovms_server_v2.cpp:1313)

/// Not mapped: field 6 (GPS staleness flag) and field 9 (drive mode, a
/// vehicle-specific hex string).
///
/// Fields 11 and 12 are kWh, not Wh as `messages.rst` says: the module builds
/// them from `v.b.energy.used`/`recd`.
const List<_Field> _locationFields = <_Field>[
  _Field(0, 'v/p/latitude'), //                               1
  _Field(1, 'v/p/longitude'), //                              2
  _Field(2, 'v/p/direction'), //                              3
  _Field(3, 'v/p/altitude'), //                               4
  _Field(4, 'v/p/gpslock', scale: _Scale.flag), //             5
  _Field(6, 'v/p/speed', followsDistanceUnit: true), //        7  unit-converted
  _Field(7, 'v/p/trip',
      scale: _Scale.tenths, followsDistanceUnit: true), //          8
  _Field(9, 'v/b/power'), //                                 10
  _Field(10, 'v/b/energy/used'), //                          11  kWh
  _Field(11, 'v/b/energy/recd'), //                          12  kWh
  _Field(12, 'v/i/power'), //                                13
  _Field(13, 'v/i/efficiency'), //                           14
  _Field(14, 'v/p/gpsmode'), //                              15  may be empty
  _Field(15, 'v/p/satcount'), //                             16
  _Field(16, 'v/p/gpshdop'), //                              17
  _Field(17, 'v/p/gpsspeed', followsDistanceUnit: true), //  18
  _Field(18, 'v/p/gpssq'), //                                19
];

// F: firmware and identity (ovms_server_v2.cpp:1575)

/// Field 4 (`canwrite`) has no metric. Field 3 is the signal quality of the
/// *active* network (`ms_m_net_sq`, also written by Wi-Fi), hence `m/net/sq`
/// and not the modem's own metric; for its scale see [_Scale.signalQuality].
///
/// The five text fields went through `mp_encode`; see [decodeMpEncodedText].
const List<_Field> _firmwareFields = <_Field>[
  _Field(0, 'm/version', text: true), //                      1
  _Field(1, 'v/vin', text: true), //                          2
  _Field(2, 'm/net/sq', scale: _Scale.signalQuality), //       3  0…31, not dBm
  _Field(4, 'v/type'), //                                     5
  _Field(5, 'm/net/provider', text: true), //                 6
  _Field(6, 'v/e/serv/range',
      unsetIfMinusOne: true), //                              7  km
  _Field(7, 'v/e/serv/time',
      unsetIfMinusOne: true), //                              8  epoch s
  _Field(8, 'm/hardware', text: true), //                     9
  _Field(9, 'm/net/mdm/mode', text: true), //                10
];

// X: generator / V2G (ovms_server_v2.cpp:1221)

const List<_Field> _generatorFields = <_Field>[
  _Field(0, 'v/g/generating', scale: _Scale.flag),
  _Field(1, 'v/g/pilot', scale: _Scale.flag),
  _Field(2, 'v/g/voltage'),
  _Field(3, 'v/g/current'),
  _Field(4, 'v/g/power'),
  _Field(5, 'v/g/efficiency'),
  _Field(6, 'v/g/type'),
  _Field(7, 'v/g/state'),
  _Field(8, 'v/g/substate'),
  _Field(9, 'v/g/mode'),
  _Field(10, 'v/g/climit'),
  _Field(11, 'v/g/limit/range', followsDistanceUnit: true),
  _Field(12, 'v/g/limit/soc'),
  _Field(13, 'v/g/kwh'),
  _Field(14, 'v/g/kwh/grid'),
  _Field(15, 'v/g/kwh/grid/total'),
  _Field(16, 'v/g/time'),
  _Field(17, 'v/g/timermode', scale: _Scale.flag),
  _Field(18, 'v/g/timerstart'),
  _Field(19, 'v/g/duration/empty'),
  _Field(20, 'v/g/duration/range'),
  _Field(21, 'v/g/duration/soc'),
  _Field(22, 'v/g/temp'),
  _Field(23, 'v/g/timestamp', unsetIfMinusOne: true),
];

/// Decodes one V2 record into readings for [OvmsDataProvider.processMessage].
///
/// [code] is the single-character record type, [payload] everything after it.
/// Unknown codes and unparseable payloads yield an empty list, as the protocol
/// requires. An empty field means "unknown" and is skipped, because the UI
/// shows a row for every metric that is present.
///
/// [distanceUnit] is the last `K`/`M` from an `S` record (see [kV2MileToKm]);
/// `null` means kilometres, the module's default. `S` itself ignores it.
List<V2Reading> decodeV2(String code, String payload, {String? distanceUnit}) {
  final factor = distanceUnit == 'M' ? kV2MileToKm : 1.0;
  switch (code) {
    case 'S':
      return _decodeStatus(payload);
    case 'D':
      return _decodeEnvironment(payload, factor);
    case 'L':
      return _decodeScalars(payload, _locationFields, factor);
    case 'F':
      return _decodeScalars(payload, _firmwareFields, 1.0);
    case 'Y':
      return _decodeTpms(payload);
    case 'X':
      return _decodeScalars(payload, _generatorFields, factor);
    default:
      // Deliberately not decoded:
      // 'W': legacy TPMS, sent right after 'Y' and superseded by it (PSI, other
      //   wheel order, and the fork replaces temperatures <= 1 °C by 1).
      // 'Z' (car online) and 'T' (data age): no metrics. 'T' is only sent at
      //   login and when the online state changes, so a `m/time/utc` from it
      //   would freeze and mark a healthy car stale.
      // 'f': the server's version. 'V'/'g': empty stubs on V3 modules.
      return const <V2Reading>[];
  }
}

/// The unit (`K` or `M`) the module publishes distances and speeds in, from `S`
/// field 2; `null` for any other record.
String? v2DistanceUnit(String code, String payload) {
  if (code != 'S') return null;
  final parts = payload.split(',');
  if (parts.length < 2) return null;
  final unit = parts[1].trim();
  return (unit == 'K' || unit == 'M') ? unit : null;
}

/// Restores the line breaks `mp_encode` turned into `\r` in a free-text field.
///
/// Firmware up to 3.3.006 (or newer with `[server.v2]
/// workaround.legacy_field_enc`) also turns commas into `;`. That cannot be
/// undone, since a `;` may be genuine and the app cannot tell the firmware.
String decodeMpEncodedText(String value) => value.replaceAll('\r', '\n');

List<V2Reading> _decodeStatus(String payload) {
  final parts = payload.split(',');
  // `S` states its unit in field 2, so it uses that rather than the flag of an
  // earlier record.
  final unit = parts.length > 1 ? parts[1].trim() : '';
  final readings =
      _mapFields(parts, _statusFields, unit == 'M' ? kV2MileToKm : 1.0);

  // The substate is only sent as a numeric key.
  final substate = _intAt(parts, 12);
  if (substate != null) {
    final name = _chargeSubstates[substate];
    if (name != null) readings.add(V2Reading('v/c/substate', name));
  }
  return readings;
}

List<V2Reading> _decodeEnvironment(String payload, double factor) {
  final parts = payload.split(',');
  final readings = _mapFields(parts, _environmentFields, factor);

  for (final field in _environmentBits) {
    final flags = _intAt(parts, field.index);
    if (flags == null) continue;
    for (final bit in field.bits) {
      readings
          .add(V2Reading(bit.topic, (flags & bit.mask) != 0 ? 'yes' : 'no'));
    }
  }

  // Field 3 states the lock as 4 (locked) or 5 (unlocked); Doors2 bit 3 agrees
  // with it.
  final lock = _intAt(parts, 2);
  if (lock == 4 || lock == 5) {
    readings.add(V2Reading('v/e/locked', lock == 4 ? 'yes' : 'no'));
  }
  return readings;
}

/// Decodes the modern TPMS record.
///
/// `Y` has a wheel-name section, four reading sections, each
/// `<count>,<value>…,<validity>`, and a sensor-mapping section. Validity is
/// `-1` undefined, `0` stale, `1` valid; an undefined section is `0,-1`. A
/// value is empty where the module had a NaN.
///
/// Each section becomes one comma-joined payload, which `parseMetricPayload`
/// splits into a list metric.
List<V2Reading> _decodeTpms(String payload) {
  final parts = payload.split(',');
  var cursor = 0;

  /// Reads one `<count>,<value>…,<validity>` section.
  ///
  /// `null` means the record ran out or does not parse: [cursor] is meaningless
  /// and the caller must stop. An empty list is a well-formed section without a
  /// reading (`0,-1`): the caller skips it and reads on.
  List<String>? readSection() {
    if (cursor >= parts.length) return null;
    final count = int.tryParse(parts[cursor].trim());
    if (count == null || count < 0) return null;
    cursor++;
    final values = <String>[];
    for (var i = 0; i < count && cursor < parts.length; i++, cursor++) {
      values.add(parts[cursor].trim());
    }
    if (cursor >= parts.length) return null;
    final validity = int.tryParse(parts[cursor].trim());
    cursor++;
    if (validity == null) return null;
    // -1: the module has no such reading; 0: a stale but real one.
    if (validity < 0) return const <String>[];
    return values;
  }

  // The wheel-name section has no validity marker of its own.
  if (parts.isEmpty) return const <V2Reading>[];
  final nameCount = int.tryParse(parts[cursor].trim());
  if (nameCount == null || nameCount < 0) return const <V2Reading>[];
  cursor += 1 + nameCount;

  final readings = <V2Reading>[];
  for (final topic in const <String>[
    'v/t/pressure',
    'v/t/temp',
    'v/t/health',
    'v/t/alert',
  ]) {
    final values = readSection();
    if (values == null) break; // record is unreadable from here on
    if (values.isEmpty || values.every((v) => v.isEmpty)) continue;
    readings.add(V2Reading(topic, values.join(',')));
  }
  return readings;
}

List<V2Reading> _decodeScalars(
        String payload, List<_Field> fields, double factor) =>
    _mapFields(payload.split(','), fields, factor);

List<V2Reading> _mapFields(
    List<String> parts, List<_Field> fields, double factor) {
  final readings = <V2Reading>[];
  for (final field in fields) {
    final raw = _rawAt(parts, field.index);
    if (raw == null) continue;
    if (field.unsetIfMinusOne && raw == '-1') continue;
    final scale = field.followsDistanceUnit ? factor : 1.0;
    switch (field.scale) {
      case _Scale.tenths:
        final value = double.tryParse(raw);
        if (value == null) continue;
        readings.add(V2Reading(field.topic, _trim(value / 10 * scale)));
      case _Scale.flag:
        // Rendered as over MQTT, so that `getMetric<bool>` works.
        final value = int.tryParse(raw);
        if (value == null) continue;
        readings.add(V2Reading(field.topic, value != 0 ? 'yes' : 'no'));
      case _Scale.signalQuality:
        final value = int.tryParse(raw);
        // `0` is what the firmware writes for an unset metric (and for every
        // dBm above -51); as -113 dBm it would show a signal the module never
        // reported.
        if (value == null || value <= 0 || value > 31) continue;
        readings.add(V2Reading(field.topic, '${-113 + value * 2}'));
      case _Scale.none:
        if (scale != 1.0) {
          // The protocol has no non-numeric value here; if one comes, pass it
          // through rather than drop it.
          final value = double.tryParse(raw);
          if (value != null) {
            readings.add(V2Reading(field.topic, _trim(value * scale)));
            continue;
          }
        }
        readings.add(V2Reading(
            field.topic, field.text ? decodeMpEncodedText(raw) : raw));
    }
  }
  return readings;
}

String? _rawAt(List<String> parts, int index) {
  if (index >= parts.length) return null;
  final raw = parts[index].trim();
  return raw.isEmpty ? null : raw;
}

int? _intAt(List<String> parts, int index) {
  final raw = _rawAt(parts, index);
  return raw == null ? null : int.tryParse(raw);
}

/// Renders a scaled value as MQTT would, without a trailing `.0`.
///
/// Rounded to one decimal, which is all the wire carries; it also hides the
/// float noise of the mile conversion.
String _trim(double value) {
  final rounded = (value * 10).roundToDouble() / 10;
  if (rounded == rounded.roundToDouble() && rounded.abs() < 1e15) {
    return rounded.toStringAsFixed(0);
  }
  return rounded.toStringAsFixed(1);
}
