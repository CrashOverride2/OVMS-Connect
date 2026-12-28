import 'dart:async';

import 'package:ovms_connect/core/utils/app_log.dart';

import 'ovms_v2_command_queue.dart';
import 'ovms_v2_connection.dart';

/// The V2 protocol's own configuration channel: commands 1/2 (features) and 3/4
/// (parameters).
///
/// The generic configuration editor uses the shell through command 7, whose
/// answers pass `mp_encode`. Firmware up to 3.3.006 (or newer with
/// `[server.v2] workaround.legacy_field_enc`) irreversibly turns `,` into `;`
/// there, and the app cannot detect it, so editing a value such as a POSIX
/// timezone would corrupt it.
///
/// Commands 3 and 4 never call `mp_encode`: values go out raw in
/// `c3,<rc>,<index>,<count>,<value>`, and command 4 takes everything after its
/// second comma verbatim. What the channel covers is fixed in firmware.

/// Groups the slots on screen; the firmware's table has no such notion.
enum V2ParamGroup { vehicle, modem, network, connection }

/// One slot of the module's `pmap[]` table (`ovms_server_v2.cpp:129`).
class V2ParamSlot {
  const V2ParamSlot(
    this.slot,
    this.configPath,
    this.group, {
    this.secret = false,
    this.breaksConnection = false,
    this.needsServerRestart = false,
    this.carriesAppCredential = false,
  });

  final V2ParamGroup group;

  /// A write is stored, but the running V2 server keeps the old value:
  /// `OvmsServerV2` reads it only in its constructor. The screen must say so.
  final bool needsServerRestart;

  /// The number the protocol addresses it by.
  final int slot;

  /// The `param/instance` pair it maps to in the V3 configuration; shown as the
  /// subtitle.
  final String configPath;

  /// Holds a password. Never rendered, never logged; see [redactedParameters].
  final bool secret;

  /// Editing it cuts the connection doing the editing.
  final bool breaksConnection;

  /// Writing it replaces the credential this app authenticates with, so the app
  /// must update its own copy (`SecureCredentialStore`), or the reconnect uses
  /// up its three attempts on the old one and ends in `error`.
  ///
  /// Only slot 9, the vehicle's *server* password.
  final bool carriesAppCredential;
}

/// The channel had no connection to send on. A type of its own, so the screen
/// can localize it without matching the queue's English text.
class V2NotConnected implements Exception {
  const V2NotConnected();

  @override
  String toString() => 'Not connected to the V2 server';
}

/// The slot holding the module's vehicle type (`auto/vehicle.type`).
const int kV2VehicleTypeSlot = 14;

/// The wired slots, in the order the screen shows them.
///
/// Slots 3, 10–13 and 15–21 are `{"",""}` in the firmware (mostly V2-era
/// concepts without a V3 equivalent); they answer empty and are not listed.
const List<V2ParamSlot> kV2ParamSlots = <V2ParamSlot>[
  V2ParamSlot(23, 'vehicle/timezone', V2ParamGroup.vehicle),
  V2ParamSlot(2, 'vehicle/units.distance', V2ParamGroup.vehicle,
      needsServerRestart: true),
  V2ParamSlot(kV2VehicleTypeSlot, 'auto/vehicle.type', V2ParamGroup.vehicle),
  V2ParamSlot(0, 'vehicle/registered.phone', V2ParamGroup.vehicle),
  V2ParamSlot(5, 'modem/apn', V2ParamGroup.modem),
  V2ParamSlot(6, 'modem/apn.user', V2ParamGroup.modem),
  V2ParamSlot(7, 'modem/apn.password', V2ParamGroup.modem, secret: true),
  V2ParamSlot(22, 'network/dns', V2ParamGroup.network),
  V2ParamSlot(1, 'password/module', V2ParamGroup.connection, secret: true),
  V2ParamSlot(8, 'vehicle/id', V2ParamGroup.connection,
      breaksConnection: true),
  V2ParamSlot(4, 'server.v2/server', V2ParamGroup.connection,
      breaksConnection: true),
  V2ParamSlot(9, 'password/server.v2', V2ParamGroup.connection,
      secret: true, breaksConnection: true, carriesAppCredential: true),
];

/// How many feature slots the protocol defines.
///
/// The firmware answers all 32, with `"0"` for one the vehicle does not
/// support. Only a *write* tells them apart
/// (`c2,1,Feature not supported by vehicle`), so the screen offers all of them
/// and reports what the module says.
const int kV2FeatureCount = 32;

/// The features every vehicle inherits from `OvmsVehicle` (`vehicle.cpp:2736`).
/// The others differ between vehicle implementations, so they cannot be named
/// here; slot 15 is in [v2FeatureParam].
const Map<int, String> kV2BaseFeatures = <int, String>{
  8: 'vehicle/stream',
  9: 'vehicle/minsoc',
  14: 'vehicle/carbits',
};

/// The slot that allows writing to the CAN bus.
const int kV2CanWriteFeature = 15;

/// Vehicle types (`auto/vehicle.type`) that keep [kV2CanWriteFeature] in their
/// own parameter instead of `vehicle/canwrite`.
const Map<String, String> _canWriteParams = <String, String>{
  'I5': 'xiq',
  'KN': 'xkn',
  'KS': 'xks',
  'NL': 'xnl',
  'RT': 'xrt',
  'RZ': 'xrz',
  'SE': 'xse',
  'SQ': 'xsq',
  'VWUP': 'xvu',
};

/// The `param/instance` behind feature [slot] on a [vehicleType] module; null
/// when it is not known. Without a vehicle type slot 15 is just `canwrite`.
String? v2FeatureParam(int slot, String vehicleType) {
  if (slot != kV2CanWriteFeature) return kV2BaseFeatures[slot];
  if (vehicleType.isEmpty) return 'canwrite';
  return '${_canWriteParams[vehicleType] ?? 'vehicle'}/canwrite';
}

/// One setting inside a feature slot that packs several.
class V2FeatureFlag {
  const V2FeatureFlag(this.mask, this.param, this.key, {this.inverted = false});

  final int mask;
  final String param;
  final String key;

  /// The bit is set while the setting is off.
  final bool inverted;

  bool isOn(int bits) => ((bits & mask) != 0) != inverted;

  /// [bits] with this setting switched, the others untouched.
  int apply(int bits, {required bool on}) =>
      on != inverted ? bits | mask : bits & ~mask;
}

/// Slot 15 of the Renault Twizy: one write sets all five
/// (`OvmsVehicleRenaultTwizy::SetFeature`), so a plain `1` would change four
/// settings nobody asked about.
const List<V2FeatureFlag> kTwizyFeatureFlags = <V2FeatureFlag>[
  V2FeatureFlag(1, 'xrt', 'canwrite'),
  V2FeatureFlag(2, 'xrt', 'autoreset', inverted: true),
  V2FeatureFlag(4, 'xrt', 'kickdown', inverted: true),
  V2FeatureFlag(8, 'xrt', 'autopower', inverted: true),
  V2FeatureFlag(16, 'xrt', 'console'),
];

/// The settings packed into feature [slot] on a [vehicleType] module; empty for
/// a slot holding a single value.
List<V2FeatureFlag> v2FeatureFlags(int slot, String vehicleType) =>
    slot == kV2CanWriteFeature && vehicleType == 'RT'
        ? kTwizyFeatureFlags
        : const [];

/// What came back from a write.
class V2WriteOutcome {
  const V2WriteOutcome(this.ok, this.message, {this.notConnected = false});

  final bool ok;

  /// There was no connection to write over: the one failure the screen has a
  /// translated text for.
  final bool notConnected;

  /// The module's own words when it refused. Show them verbatim: only they tell
  /// which feature slots a vehicle implements.
  final String message;
}

/// Reads and writes the V2 configuration channel over [connection].
class V2ConfigChannel {
  V2ConfigChannel(this.connection);

  final OvmsV2Connection connection;

  /// Reads all 24 parameter slots. Slots the firmware does not map answer empty
  /// and are absent from the result.
  Future<Map<int, String>> readParameters() => _readTable('3');

  /// Reads all [kV2FeatureCount] feature slots.
  Future<Map<int, String>> readFeatures() => _readTable('1');

  Future<V2WriteOutcome> writeParameter(int slot, String value) =>
      _write('4,$slot,$value', 'parameter $slot');

  Future<V2WriteOutcome> writeFeature(int slot, String value) =>
      _write('2,$slot,$value', 'feature $slot');

  /// Strips the values of the secret slots, so a whole table can be logged.
  ///
  /// Command 3 returns `password/module`, `password/server.v2` and the APN
  /// password in clear text; they must never reach `appLog` or the trace log.
  static Map<int, String> redactedParameters(Map<int, String> values) {
    final secrets = {
      for (final s in kV2ParamSlots)
        if (s.secret) s.slot
    };
    return <int, String>{
      for (final entry in values.entries)
        entry.key: secrets.contains(entry.key)
            ? '<redacted ${entry.value.length}>'
            : entry.value,
    };
  }

  Future<Map<int, String>> _readTable(String command) {
    // Checked before submitting: `sendRawCommand` reports a closed connection
    // through the same callback as a module refusal, only as English text.
    if (!connection.isConnected) {
      return Future<Map<int, String>>.error(const V2NotConnected());
    }
    final done = Completer<Map<int, String>>();
    final sent = connection.sendRawCommand('v2cfg-$command', command,
        (_, text) {
      if (done.isCompleted) return;
      if (text.startsWith('ERROR:') || text.startsWith('Error:')) {
        // A drop while the table was in flight counts as not connected; the
        // queue's abort text is not meant for the user.
        done.completeError(connection.isConnected
            ? StateError(text)
            : const V2NotConnected());
        return;
      }
      done.complete(_parseTable(text));
    });
    if (sent == null && !done.isCompleted) {
      done.completeError(const V2NotConnected());
    }
    return done.future;
  }

  /// Each line is `<index>,<count>,<value>`. The value may contain commas, so
  /// only the first two fields are split off.
  Map<int, String> _parseTable(String text) {
    final values = <int, String>{};
    for (final line in text.split('\n')) {
      if (line.isEmpty) continue;
      final fields = line.split(',');
      if (fields.length < 3) continue;
      final index = int.tryParse(fields[0].trim());
      if (index == null) continue;
      final value = fields.sublist(2).join(',');
      if (value.isNotEmpty) values[index] = value;
    }
    return values;
  }

  Future<V2WriteOutcome> _write(String payload, String label) {
    if (!connection.isConnected) {
      return Future<V2WriteOutcome>.value(
          const V2WriteOutcome(false, 'Not connected', notConnected: true));
    }
    final done = Completer<V2WriteOutcome>();
    final sent = connection.sendRawCommand('v2cfg-w', payload, (_, text) {
      if (done.isCompleted) return;
      // The queue renders a non-zero result code as `ERROR: <label>[: <text>]`
      // and an empty success as `--- OK ---`.
      final ok = !text.startsWith('ERROR:') && !text.startsWith('Error:');
      appLog('V2ConfigChannel: write $label -> ${ok ? 'ok' : text}');
      done.complete(V2WriteOutcome(ok, text,
          notConnected: !ok && !connection.isConnected));
    });
    if (sent == null && !done.isCompleted) {
      done.complete(
          const V2WriteOutcome(false, 'Not connected', notConnected: true));
    }
    return done.future;
  }
}

/// The command numbers this channel uses; the readers are in
/// [kV2MultiLineCommands].
const Set<int> kV2ConfigCommands = <int>{1, 2, 3, 4};
