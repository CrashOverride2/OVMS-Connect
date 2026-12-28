import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/services/reconnect_policy.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

import 'ovms_v2_codec.dart';
import 'ovms_v2_command_queue.dart';
import 'ovms_v2_crypto.dart';

/// The V2 TCP transport: one socket, one vehicle, one RC4 stream per direction.
/// Shaped like [DirectConnectionService], the contract `OvmsDataProvider`
/// switches transports on.

/// One record off the wire: a single-character type and everything after it.
class V2Record {
  const V2Record(this.code, this.payload, {this.distanceUnit});

  final String code;
  final String payload;

  /// The `K`/`M` in force when this record arrived, from the last `S`; null
  /// until the first one. Stamped here because the record stream is
  /// asynchronous, and the connection's value may be newer than the record.
  final String? distanceUnit;

  @override
  String toString() => 'V2Record($code, $payload)';
}

/// The byte pipe the connection runs over; a seam for tests.
abstract class V2Socket {
  Stream<List<int>> get input;
  void add(List<int> data);
  Future<void> close();
}

/// Opens a real socket, optionally wrapped in TLS.
typedef V2SocketConnector = Future<V2Socket> Function(
  String host,
  int port, {
  required bool useTls,
  required bool allowBadCertificate,
  required Duration timeout,
});

class _IoV2Socket implements V2Socket {
  _IoV2Socket(this._socket) {
    // `Socket.add` never throws; a refused write (errno 103 when Android cuts a
    // backgrounded app's sockets) goes to `done`, where it would be an uncaught
    // error. Only logged: the input stream reports the same loss and triggers
    // the reconnect.
    _socket.done.then<void>((_) {}, onError: (Object e) {
      appLog('OvmsV2Connection: socket write side failed: $e');
    });
  }

  final Socket _socket;

  @override
  Stream<List<int>> get input => _socket;

  @override
  void add(List<int> data) => _socket.add(data);

  @override
  Future<void> close() async {
    try {
      _socket.destroy();
    } catch (_) {
      // Already gone; nothing to do.
    }
  }
}

Future<V2Socket> _connectIoSocket(
  String host,
  int port, {
  required bool useTls,
  required bool allowBadCertificate,
  required Duration timeout,
}) async {
  if (!useTls) {
    return _IoV2Socket(await Socket.connect(host, port, timeout: timeout));
  }
  // Owned by the _IoV2Socket it is handed to, which destroys it on close.
  // ignore: close_sinks
  final socket = await SecureSocket.connect(
    host,
    port,
    timeout: timeout,
    onBadCertificate: allowBadCertificate ? (_) => true : null,
  );
  return _IoV2Socket(socket);
}

/// Why a connection attempt ended, as far as the UI needs to distinguish.
enum V2ConnectionError {
  /// The host could not be reached at all.
  network,

  /// The server closed the connection during the handshake: wrong vehicle ID
  /// *or* wrong password. It closes silently, so that IDs cannot be enumerated;
  /// the network dropping at that moment looks the same, and the message shown
  /// must allow for both.
  rejected,

  /// The server answered but its digest did not match our password.
  serverAuthFailed,

  /// A message could not be decrypted. The RC4 stream is one continuous
  /// keystream, so only a fresh connection recovers.
  streamDesync,

  /// The server chose a protection scheme other than `0` (HMAC-MD5 + RC4), the
  /// only one implemented. Continuing would decode noise, report it as
  /// [streamDesync] and retry forever.
  unsupportedProtection,
}

/// Default plain and TLS ports (`server.v2/port`).
const int kV2DefaultPort = 6867;
const int kV2DefaultTlsPort = 6870;

/// How often to send the keepalive; the server drops an idle app after 1200 s.
///
/// It is a bare empty line, not `MP-0 A`: that would consume RC4 keystream, and
/// the server does not answer an `A` from an app.
const Duration kV2KeepaliveInterval = Duration(seconds: 60);

/// How many handshakes may be refused in a row before retrying stops.
///
/// A refusal looks like a network drop, so the backoff would retry forever,
/// while PyOVMS blocks an address for 60 minutes after ten failures within a
/// minute (`app/security_manager.py`). After the last attempt the state is
/// [OvmsMqttState.error] with [V2ConnectionError.rejected].
const int kV2MaxHandshakeRejections = 3;

/// Minimum wait between two attempts refused during the handshake. The ordinary
/// policy makes about ten attempts in the first minute, exactly the server's
/// blocking threshold.
const Duration kV2RejectedRetryDelay = Duration(seconds: 20);

/// Longest run of bytes accepted without a line break. The longest legitimate
/// line, a base64 command answer, is well under a kilobyte.
const int _maxLineLength = 64 * 1024;

/// How long a backgrounded app keeps its socket.
///
/// Nothing is received while suspended, and a login replays the full vehicle
/// state, so the grace only spares a trip through the app switcher.
const Duration kV2BackgroundGrace = Duration(seconds: 10);

class OvmsV2Connection {
  OvmsV2Connection({
    V2SocketConnector? connector,
    Duration keepaliveInterval = kV2KeepaliveInterval,
    Duration backgroundGrace = kV2BackgroundGrace,
    Duration connectTimeout = const Duration(seconds: 15),
    Duration rejectedRetryDelay = kV2RejectedRetryDelay,
    ReconnectPolicy reconnectPolicy = const ReconnectPolicy(),
    Random? random,
  })  : _connect = connector ?? _connectIoSocket,
        _keepaliveInterval = keepaliveInterval,
        _backgroundGrace = backgroundGrace,
        _connectTimeout = connectTimeout,
        _rejectedRetryDelay = rejectedRetryDelay,
        _reconnectPolicy = reconnectPolicy,
        // The client token goes out in clear text and must not be predictable.
        // Tests inject a seeded generator.
        _random = random ?? Random.secure();

  final V2SocketConnector _connect;
  final Duration _keepaliveInterval;
  final Duration _backgroundGrace;
  final Duration _connectTimeout;
  final Duration _rejectedRetryDelay;
  final ReconnectPolicy _reconnectPolicy;
  final Random _random;

  final ValueNotifier<OvmsMqttState> connectionStateNotifier =
      ValueNotifier<OvmsMqttState>(OvmsMqttState.disconnected);

  final StreamController<V2Record> _records =
      StreamController<V2Record>.broadcast();

  /// Decoded records, in arrival order.
  Stream<V2Record> get records => _records.stream;

  V2ConnectionError? lastError;

  /// Technical detail behind [lastError], in English, for the status banner and
  /// the log. Must never contain a line off the wire: the server hello's digest
  /// is derived from the vehicle's password.
  String? lastErrorDetail;

  /// Whether records on *this* connection are wrapped in the module's paranoid
  /// layer: a second RC4 layer keyed on the *module* password
  /// (`MP-0 EM<code><base64>`), which this app cannot read. Without this flag
  /// the vehicle would just look empty.
  ///
  /// Only `EM` sets it, never `ET`: the server stores an announced `ET<token>`,
  /// never clears it, and replays it at every login even after paranoid mode
  /// was switched off. A login makes the module retransmit everything, so an
  /// `EM` arrives at once.
  bool paranoidModeDetected = false;

  /// The distance unit the module publishes in, `K` or `M`, from `S` field 2.
  /// It also governs `D`, `L` and `X`, so it is stamped onto every record. Null
  /// until the first `S` of the login burst.
  String? distanceUnit;

  /// Whether the *module* is logged in to the server, from `Z`. The V2
  /// connection itself says nothing about that. The server sends `Z` at login
  /// and on every change.
  ///
  /// Null until the first `Z`, which means unknown, not offline:
  /// [moduleDataAsOf] then uses arrival time.
  bool? carOnline;

  /// When the current readings were actually up to date, in wall time.
  ///
  /// Arrival time is not enough: at login the server replays its stored
  /// records, however old. `T` carries their age in seconds and comes beside
  /// every `Z`. A record moves this to *now* only while the car is not known to
  /// be offline; under `Z`=0 it is a replay.
  ///
  /// Null between the handshake and the login burst.
  DateTime? moduleDataAsOf;

  late final OvmsV2CommandQueue commands = OvmsV2CommandQueue(
    send: (payload) => _sendMessage('C$payload'),
  );

  V2Socket? _socket;
  // Cancelled in _teardownSocket, through a local taken before the field is
  // cleared.
  // ignore: cancel_subscriptions
  StreamSubscription<List<int>>? _subscription;
  OvmsV2Rc4? _tx;
  OvmsV2Rc4? _rx;
  final StringBuffer _lineBuffer = StringBuffer();

  String? _host;
  int _port = kV2DefaultPort;
  String? _vehicleId;
  String? _password;
  bool _useTls = false;
  bool _allowBadCertificate = false;

  bool _manuallyDisconnected = true;
  bool _appInBackground = false;
  bool _disposed = false;
  bool _handshakeComplete = false;
  int _handshakeRejections = 0;
  Completer<bool>? _handshakeSettled;
  int _attempts = 0;
  int _generation = 0;
  Timer? _reconnectTimer;
  Timer? _keepaliveTimer;

  /// Ends an attempt whose socket opened but whose server says nothing.
  Timer? _handshakeTimer;
  Timer? _backgroundTimer;

  bool get isConnected =>
      connectionStateNotifier.value == OvmsMqttState.connected;
  bool get isManuallyDisconnected => _manuallyDisconnected;
  String? get vehicleId => _vehicleId;

  /// Connects and authenticates.
  ///
  /// Completes when the handshake has settled (authenticated, refused or timed
  /// out), not when the hello line is written: the server's reply comes later,
  /// and a caller would still read `connecting`.
  Future<bool> connect({
    required String host,
    required String vehicleId,
    required String password,
    int? port,
    bool useTls = false,
    bool allowBadCertificate = false,
  }) async {
    _host = host;
    _vehicleId = vehicleId.toUpperCase(); // the server upper-cases it anyway
    _password = password;
    _useTls = useTls;
    _allowBadCertificate = allowBadCertificate;
    _port = port ?? (useTls ? kV2DefaultTlsPort : kV2DefaultPort);
    _manuallyDisconnected = false;
    _attempts = 0;
    _handshakeRejections = 0;

    final settled = _handshakeSettled = Completer<bool>();
    if (!await _open() && !settled.isCompleted) {
      // _open gave up before it had a socket to be dropped.
      settled.complete(false);
    }
    // Bounds the wait only. The attempt itself is ended by `_handshakeTimer`,
    // which starts once the socket is open, so a slow TCP connect does not
    // shorten the server's time to answer.
    return settled.future.timeout(_connectTimeout, onTimeout: () => false);
  }

  /// Resolves whatever [connect] is waiting on, once.
  void _settleHandshake(bool authenticated) {
    final settled = _handshakeSettled;
    if (settled == null || settled.isCompleted) return;
    settled.complete(authenticated);
  }

  Future<bool> _open() async {
    if (_disposed || _manuallyDisconnected) return false;
    final host = _host;
    final vehicleId = _vehicleId;
    final password = _password;
    if (host == null || vehicleId == null || password == null) return false;

    // The only place a socket is built, so a scheduled reconnect is superseded.
    // Left alive, its timer would later tear down the healthy socket opened
    // here (e.g. by `setAppInBackground(false)`).
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    // Past the background grace nothing would drop a new socket;
    // setAppInBackground(false) opens it on the way back.
    if (_appInBackground && !(_backgroundTimer?.isActive ?? false)) {
      connectionStateNotifier.value = OvmsMqttState.backgrounded;
      return false;
    }

    // Taken before the first await and checked after every one: disconnect(),
    // the background grace and a newer _open advance it, and this attempt must
    // then build nothing.
    final generation = ++_generation;
    _handshakeComplete = false;
    await _teardownSocket();
    if (generation != _generation || _disposed || _manuallyDisconnected) {
      return false;
    }
    connectionStateNotifier.value = OvmsMqttState.connecting;
    lastError = null;
    lastErrorDetail = null;
    _handshakeComplete = false;
    paranoidModeDetected = false;
    distanceUnit = null;
    // Both belong to the session: the next login brings a fresh `Z`/`T` pair,
    // and the new burst must not be judged by the old one.
    carOnline = null;
    moduleDataAsOf = null;
    _lineBuffer.clear();

    V2Socket socket;
    try {
      socket = await _connect(
        host,
        _port,
        useTls: _useTls,
        allowBadCertificate: _allowBadCertificate,
        timeout: _connectTimeout,
      );
    } catch (e) {
      // A failure of an attempt already retired is not an error.
      if (generation != _generation || _disposed) return false;
      appLog('OvmsV2Connection: connect to $host:$_port failed: $e');
      lastError = V2ConnectionError.network;
      lastErrorDetail = 'Connect to $host:$_port failed: $e';
      _onDropped(generation);
      return false;
    }
    if (generation != _generation || _disposed || _manuallyDisconnected) {
      await socket.close();
      return false;
    }

    _socket = socket;
    final clientToken = generateV2Token(_random);

    _subscription = socket.input.listen(
      (chunk) => _onBytes(generation, chunk, clientToken),
      onError: (Object e) {
        appLog('OvmsV2Connection: socket error: $e');
        _onDropped(generation);
      },
      onDone: () => _onDropped(generation),
      cancelOnError: true,
    );

    // The hello line is plaintext: the ciphers do not exist until both tokens
    // have been exchanged.
    final digest = v2HmacBase64(password, clientToken);
    _writeRaw('MP-A 0 $clientToken $digest $vehicleId\r\n');
    // The write itself can have dropped the connection.
    if (generation != _generation) return false;
    connectionStateNotifier.value = OvmsMqttState.connecting;
    // A middlebox or hung server may keep the socket open and never answer,
    // which causes no drop and so no reconnect. It says nothing about the
    // password, so it is a network failure, not a refusal.
    _handshakeTimer = Timer(_connectTimeout, () {
      if (generation != _generation || _handshakeComplete || _disposed) return;
      appLog('OvmsV2Connection: no server hello from $host:$_port within '
          '${_connectTimeout.inSeconds}s, reconnecting');
      lastError = V2ConnectionError.network;
      lastErrorDetail = '$host:$_port accepted the connection but did not '
          'answer the login';
      _onDropped(generation);
    });
    return true;
  }

  void _onBytes(int generation, List<int> chunk, String clientToken) {
    if (generation != _generation || _disposed) return;
    // Everything on this wire is ASCII (base64), so decoding before de-framing
    // is safe.
    _lineBuffer.write(latin1.decode(chunk));
    if (_lineBuffer.length > _maxLineLength) {
      // No legitimate line is this long. Unbounded, a peer or middlebox could
      // make the app allocate without limit. Treated as a desync: only a new
      // connection helps.
      appLog('OvmsV2Connection: no line break in ${_lineBuffer.length} bytes '
          'from $_host:$_port — dropping the connection');
      lastError = V2ConnectionError.streamDesync;
      lastErrorDetail = '$_host:$_port sent more than $_maxLineLength bytes '
          'without a line break — this does not look like a V2 server';
      _lineBuffer.clear();
      _onDropped(generation);
      return;
    }
    final content = _lineBuffer.toString();
    final lines = content.split('\n');
    _lineBuffer
      ..clear()
      ..write(lines.removeLast()); // trailing partial line
    for (final line in lines) {
      _onLine(generation, line.trim(), clientToken);
      if (generation != _generation) return;
    }
  }

  void _onLine(int generation, String line, String clientToken) {
    if (line.isEmpty) return; // the server's own keepalive
    if (!_handshakeComplete) {
      _completeHandshake(generation, line, clientToken);
      return;
    }

    final rx = _rx;
    if (rx == null) return;
    List<int> bytes;
    try {
      bytes = rx.process(base64.decode(line));
    } catch (e) {
      // The keystream has advanced by an unknown amount and cannot be
      // resynchronised.
      appLog('OvmsV2Connection: undecryptable message, reconnecting: $e');
      lastError = V2ConnectionError.streamDesync;
      lastErrorDetail =
          'Undecryptable message from $_host:$_port — the RC4 stream is out '
          'of step and the connection has to be rebuilt';
      _onDropped(generation);
      return;
    }
    // Once decrypted, the keystream is in step. Invalid UTF-8 is the record's
    // own content, not a desync; the server replays stored records at every
    // login, so tearing down would reconnect in a loop.
    final plain = utf8.decode(bytes, allowMalformed: true);

    if (!plain.startsWith('MP-0 ') || plain.length < 6) return;
    final code = plain[5];
    final payload = plain.substring(6);

    if (code == 'c') {
      // Answers are broadcast to every app on this vehicle; one that matches
      // nothing here is routine.
      commands.handleResponse(payload);
      return;
    }

    // 'EM<code><data>' is a wrapped record that needs the module password.
    // 'ET<token>' only announces a token; see [paranoidModeDetected].
    if (code == 'E' && payload.isNotEmpty) {
      if (payload[0] == 'M' && !paranoidModeDetected) {
        paranoidModeDetected = true;
        appLog('OvmsV2Connection: module is in paranoid mode — record '
            'contents cannot be decoded without the module password');
      } else if (payload[0] == 'T') {
        appLog('OvmsV2Connection: server holds a paranoid token for '
            '$_vehicleId; waiting for a wrapped record before saying the '
            'module is in paranoid mode');
      }
    }
    // Before the record goes out, so an `S` governs its own fields.
    distanceUnit = v2DistanceUnit(code, payload) ?? distanceUnit;
    _noteDataAge(code, payload);
    _records.add(V2Record(code, payload, distanceUnit: distanceUnit));
  }

  /// Updates [carOnline] and [moduleDataAsOf] from one record. `Z` and `T` are
  /// sent as a pair, but the order is not guaranteed, so neither may depend on
  /// the other.
  void _noteDataAge(String code, String payload) {
    switch (code) {
      case 'Z':
        // `1`/`0`; anything unparseable keeps the previous answer.
        final online = int.tryParse(payload.trim());
        if (online != null) carOnline = online > 0;
      case 'T':
        final seconds = int.tryParse(payload.trim());
        if (seconds != null && seconds >= 0) {
          moduleDataAsOf =
              DateTime.now().subtract(Duration(seconds: seconds));
        }
      default:
        // From an offline car this is a replay of stored data, whose age `T`
        // states; it must not be dated now.
        if (carOnline != false) moduleDataAsOf = DateTime.now();
    }
  }

  void _completeHandshake(int generation, String line, String clientToken) {
    final password = _password;
    if (password == null) return;

    final parts = line.split(RegExp(r'\s+'));
    if (parts.length < 4 || parts[0] != 'MP-S') {
      appLog('OvmsV2Connection: unexpected server hello: $line');
      lastError = V2ConnectionError.rejected;
      lastErrorDetail =
          '$_host:$_port did not answer with a V2 server hello (MP-S)';
      _onDropped(generation);
      return;
    }

    // Only scheme `0` exists. Any other would derive a wrong session key and
    // show up as an endless desync.
    if (parts[1] != '0') {
      appLog('OvmsV2Connection: server chose protection scheme ${parts[1]}');
      lastError = V2ConnectionError.unsupportedProtection;
      lastErrorDetail = '$_host:$_port answered with protection scheme '
          '${parts[1]}; this app implements scheme 0 (HMAC-MD5/RC4) only';
      _manuallyDisconnected = true; // retrying cannot help
      _onDropped(generation);
      return;
    }

    final serverToken = parts[2];
    if (v2HmacBase64(password, serverToken) != parts[3]) {
      appLog('OvmsV2Connection: server digest did not authenticate');
      lastError = V2ConnectionError.serverAuthFailed;
      lastErrorDetail = '$_host:$_port authenticated with a digest this '
          'password does not produce';
      _manuallyDisconnected = true; // retrying cannot help
      _onDropped(generation);
      return;
    }

    final key = v2SessionKey(
      password: password,
      serverToken: serverToken,
      clientToken: clientToken,
    );
    _tx = OvmsV2Rc4(key);
    _rx = OvmsV2Rc4(key);
    _handshakeComplete = true;
    _handshakeTimer?.cancel();
    _handshakeTimer = null;
    _attempts = 0;
    _handshakeRejections = 0;
    connectionStateNotifier.value = OvmsMqttState.connected;
    _startKeepalive();
    appLog('OvmsV2Connection: authenticated as $_vehicleId');
    _settleHandshake(true);
  }

  /// Sends a command and returns the payload that went out, or `null` if the
  /// text produced no command.
  ///
  /// [window] is the caller's reply window; see [OvmsV2CommandQueue.submit].
  /// [onResult] is never called before this returns; see [_submit].
  String? sendCommand(
    String requestId,
    String freeText,
    void Function(String requestId, String text) onResult, {
    Duration? window,
  }) =>
      _submit(
          requestId,
          onResult,
          (deliver) =>
              commands.submit(requestId, freeText, deliver, window: window));

  /// Sends an already-formed `C…` payload without the free-text translation,
  /// but through the same per-number queue as [sendCommand]. See
  /// [OvmsV2CommandQueue.submitRaw].
  String? sendRawCommand(
    String requestId,
    String payload,
    void Function(String requestId, String text) onResult, {
    Duration? window,
  }) =>
      _submit(
          requestId,
          onResult,
          (deliver) =>
              commands.submitRaw(requestId, payload, deliver, window: window));

  /// Hands a command to the queue and defers any result that comes back
  /// *during* the call to the next turn of the event loop.
  ///
  /// `Not connected` or a write failing at once (`_writeRaw` → `_onDropped` →
  /// `abortAll`) would otherwise answer before the caller has the request id.
  /// The provider's broadcast stream reaches only current listeners, so the
  /// answer would be lost and the caller would wait out its window.
  String? _submit(
    String requestId,
    void Function(String requestId, String text) onResult,
    String? Function(void Function(String requestId, String text) deliver)
        submit,
  ) {
    var handingOver = true;
    void deliver(String id, String text) {
      if (handingOver) {
        Timer.run(() => onResult(id, text));
      } else {
        onResult(id, text);
      }
    }

    try {
      if (!isConnected) {
        deliver(requestId, kV2NotConnected);
        return null;
      }
      return submit(deliver);
    } finally {
      handingOver = false;
    }
  }

  void _sendMessage(String body) {
    final tx = _tx;
    if (tx == null || !_handshakeComplete) return;
    _writeRaw('${base64.encode(tx.process(utf8.encode('MP-0 $body')))}\r\n');
  }

  void _writeRaw(String text) {
    try {
      _socket?.add(latin1.encode(text));
    } catch (e) {
      appLog('OvmsV2Connection: write failed: $e');
      _onDropped(_generation);
    }
  }

  void _startKeepalive() {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = Timer.periodic(_keepaliveInterval, (_) {
      // A bare line keeps the server's idle timer fed without moving the RC4
      // stream.
      _writeRaw('\r\n');
    });
  }

  void _onDropped(int generation) {
    if (generation != _generation || _disposed) return;
    // Retires this attempt at once: the remaining lines of a chunk must not be
    // read off a dropped connection. With the handshake flag cleared, each
    // would count as a refused server hello, and three stop V2 for good.
    _generation++;

    // An open socket closed before the handshake finished is the server
    // refusing us: it answers an unknown vehicle ID or wrong password with
    // silence, so this is the only place to notice. A socket that never opened
    // is [V2ConnectionError.network] and must not count, or a phone without
    // reception would stop retrying for good.
    final refusedDuringHandshake =
        !_handshakeComplete && lastError != V2ConnectionError.network;
    _handshakeComplete = false;
    if (refusedDuringHandshake) {
      lastError ??= V2ConnectionError.rejected;
      lastErrorDetail ??= '$_host:$_port closed the connection during the '
          'handshake for $_vehicleId (wrong vehicle ID or wrong password — a '
          'V2 server refuses both without saying which)';
      _handshakeRejections++;
    }
    commands.abortAll(kV2AbortConnectionLost);
    unawaited(_teardownSocket());

    if (_manuallyDisconnected) {
      connectionStateNotifier.value =
          lastError == null ? OvmsMqttState.disconnected : OvmsMqttState.error;
    } else if (_handshakeRejections >= kV2MaxHandshakeRejections) {
      appLog('OvmsV2Connection: handshake refused $_handshakeRejections times '
          'for $_vehicleId — giving up rather than earning an IP block');
      // Stops the chain; a fresh connect() from the UI clears it again.
      _manuallyDisconnected = true;
      connectionStateNotifier.value = OvmsMqttState.error;
    } else {
      connectionStateNotifier.value = OvmsMqttState.reconnecting;
      _scheduleReconnect(
          floor:
              refusedDuringHandshake ? _rejectedRetryDelay : Duration.zero);
    }

    // Last, so that a caller woken by this reads the settled state.
    _settleHandshake(false);
  }

  void _scheduleReconnect({Duration floor = Duration.zero}) {
    if (_disposed || _manuallyDisconnected) return;
    // Nothing arrives while suspended; setAppInBackground(false) restarts it.
    if (_appInBackground) return;
    _reconnectTimer?.cancel();
    final base = max(_reconnectPolicy.baseDelayMs(attempts: _attempts),
        floor.inMilliseconds);
    final delay = base + _reconnectPolicy.jitterMs(base, _random);
    _attempts++;
    _reconnectTimer = Timer(Duration(milliseconds: delay), () {
      unawaited(_open());
    });
  }

  /// Drops the socket after the background grace and reconnects on return. That
  /// loses nothing: V2 delivers nothing to a suspended app, and a login replays
  /// the whole vehicle state.
  ///
  /// Must be told every change, even while not in use: the flag outlives a
  /// [disconnect], and a missed return would refuse the next [connect].
  void setAppInBackground(bool inBackground) {
    if (inBackground) {
      // The platform reports several steps (hidden, then paused); the grace
      // runs from the first.
      if (_appInBackground) return;
      _appInBackground = true;
      // A pending reconnect would log in again only for the grace to drop that
      // socket.
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      _backgroundTimer?.cancel();
      _backgroundTimer = null;
      // Not in use: nothing to drop, and an inert service runs no timers.
      if (_manuallyDisconnected || _disposed) return;
      _backgroundTimer = Timer(_backgroundGrace, () {
        if (!_appInBackground || _disposed || _manuallyDisconnected) return;
        _reconnectTimer?.cancel();
        _generation++;
        _handshakeComplete = false;
        commands.abortAll(kV2AbortSuspended);
        unawaited(_teardownSocket());
        connectionStateNotifier.value = OvmsMqttState.backgrounded;
        _settleHandshake(false);
      });
      return;
    }
    _appInBackground = false;
    _backgroundTimer?.cancel();
    _backgroundTimer = null;
    if (_manuallyDisconnected || _disposed) return;
    if (connectionStateNotifier.value == OvmsMqttState.connected) return;
    _attempts = 0;
    unawaited(_open());
  }

  void disconnect() {
    _manuallyDisconnected = true;
    // Requested by the user: a remaining error would keep the status banner up.
    lastError = null;
    lastErrorDetail = null;
    _generation++;
    _handshakeComplete = false;
    _reconnectTimer?.cancel();
    _backgroundTimer?.cancel();
    _keepaliveTimer?.cancel();
    commands.abortAll(kV2AbortDisconnected);
    unawaited(_teardownSocket());
    connectionStateNotifier.value = OvmsMqttState.disconnected;
    _settleHandshake(false);
  }

  Future<void> _teardownSocket() async {
    _handshakeTimer?.cancel();
    _handshakeTimer = null;
    _keepaliveTimer?.cancel();
    _keepaliveTimer = null;
    final subscription = _subscription;
    final socket = _socket;
    _subscription = null;
    _socket = null;
    _tx = null;
    _rx = null;
    await subscription?.cancel();
    await socket?.close();
  }

  void dispose() {
    _disposed = true;
    disconnect();
    commands.dispose();
    _records.close();
    connectionStateNotifier.dispose();
  }
}

/// Convenience for callers that want readings rather than raw records.
List<V2Reading> readingsOf(V2Record record) =>
    decodeV2(record.code, record.payload, distanceUnit: record.distanceUnit);
