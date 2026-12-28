import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which protocol the configured server speaks.
///
/// * [pyovms]: web login and API key, with trips, charge logs, routing and
///   push.
/// * [mqtt]: a plain broker; none of those, but the full metric namespace.
/// * [v2]: the original OVMS TCP protocol. Seven fixed record types, no HTTP
///   APIs, data once a minute. See `docs/technical/v2-protocol.md`.
enum ServerKind { mqtt, pyovms, v2 }

/// Single source of truth for the `server_type` preference, as notifiers so
/// that listeners follow a server switch immediately.
///
/// [isPyovms] gates PyOVMS-only features; [isV2] gates what a V2 server cannot
/// do in addition. Both derive from [kind].
///
/// Describes the server configuration, not the transport in use: it stays valid
/// while the app is on the direct WiFi link to the module.
class ServerProfile {
  ServerProfile._();

  static const String prefsKey = 'server_type';
  static const String _pyovmsValue = 'pyovms';
  static const String _mqttValue = 'mqtt';
  static const String _v2Value = 'v2';

  /// The configured server's protocol. [ServerKind.mqtt] until [load] has run,
  /// since every PyOVMS-only feature fails against a plain broker.
  static final ValueNotifier<ServerKind> kind =
      ValueNotifier<ServerKind>(ServerKind.mqtt);

  /// Whether the configured server speaks PyOVMS; false for a plain broker and
  /// for a V2 server.
  static final ValueNotifier<bool> isPyovms = ValueNotifier<bool>(false);

  /// Whether the configured server speaks the original V2 TCP protocol.
  static final ValueNotifier<bool> isV2 = ValueNotifier<bool>(false);

  /// Reads the persisted value into the notifiers. Runs once during startup.
  static Future<void> load([SharedPreferences? prefs]) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    _apply(_parse(store.getString(prefsKey)));
  }

  /// Records the protocol of a server the app has been set up against.
  ///
  /// Call it only when a setup completes (a PyOVMS login, or saving and
  /// connecting a broker or V2 server), not while the form is edited: a mere
  /// tap on "PyOVMS" must not enable its features on a plain-MQTT install.
  static Future<void> write(ServerKind value,
      [SharedPreferences? prefs]) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    await store.setString(prefsKey, _serialise(value));
    _apply(value);
  }

  static void _apply(ServerKind value) {
    kind.value = value;
    isPyovms.value = value == ServerKind.pyovms;
    isV2.value = value == ServerKind.v2;
  }

  static ServerKind _parse(String? stored) {
    switch (stored) {
      case _pyovmsValue:
        return ServerKind.pyovms;
      case _v2Value:
        return ServerKind.v2;
      default:
        return ServerKind.mqtt;
    }
  }

  static String _serialise(ServerKind value) {
    switch (value) {
      case ServerKind.pyovms:
        return _pyovmsValue;
      case ServerKind.v2:
        return _v2Value;
      case ServerKind.mqtt:
        return _mqttValue;
    }
  }
}
