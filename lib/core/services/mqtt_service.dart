import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:mqtt5_client/mqtt5_client.dart';
import 'package:mqtt5_client/mqtt5_server_client.dart';
import 'mqtt_connection_state.dart';
import 'reconnect_policy.dart';
import 'mqtt_logger.dart';
import 'network_monitor_service.dart';

export 'mqtt_connection_state.dart'
    show OvmsMqttState, OvmsMqttStateMachine, MqttConnectionEvent, MqttErrorKind;

/// One publish as it arrived from the broker.
///
/// [retained] marks the broker's stored copy, sent in answer to a SUBSCRIBE.
/// MQTT gives it no timestamp, so only a non-retained message proves that the
/// module is currently talking.
class MqttInboundMessage {
  const MqttInboundMessage({
    required this.topic,
    required this.payload,
    required this.retained,
  });

  final String topic;
  final String payload;
  final bool retained;
}

// Can notify without a value change: after a reconnect within the UI debounce
// window the provider must still re-subscribe its topics.
class _ForceableValueNotifier<T> extends ValueNotifier<T> {
  _ForceableValueNotifier(super.value);
  void forceNotify() => notifyListeners();
}

/// MQTT v5 client with a state machine for the connection.
///
/// - Dead connections are detected by the 30 s keepalive. Timers are suspended
///   in the background, so foreground return and subscribe timeouts also check
///   for real inbound traffic.
/// - Reconnects retry forever with capped backoff, in the foreground only; a
///   watchdog restarts the chain when nothing is pending.
/// - OS connectivity is advisory: it may slow retries, never stop them, because
///   the signal can be wrong or stale.
/// - The client identifier has a per-instance suffix, so concurrent engine
///   instances do not take over each other's session.
/// - Batch (un)subscribes send all packets before awaiting ACKs: 2 round trips
///   instead of 8 on a vehicle switch.
class MqttService {
  MqttServerClient? _client;

  final OvmsMqttStateMachine _stateMachine = OvmsMqttStateMachine();

  final ValueNotifier<OvmsMqttState> connectionStateNotifier =
      _ForceableValueNotifier(OvmsMqttState.disconnected);

  final ValueNotifier<int> autoReconnectAttemptsNotifier = ValueNotifier(0);

  final StreamController<MqttInboundMessage> _messageStreamController =
      StreamController<MqttInboundMessage>.broadcast();

  // Protocol-level identifier sent to the broker: persistent ID plus a
  // per-instance suffix (see constructor).
  final String _mqttClientId;
  final NetworkMonitorService? _networkMonitor;

  /// The zone the service was created in; everything it schedules must run
  /// here.
  ///
  /// The library calls back from inside the error zone around `connect`
  /// ([_connectInGuardedZone]). A reconnect timer armed there would nest the
  /// next guarded zone inside it on every drop, and errors of this class would
  /// be taken for socket errors and never reach the global handler.
  final Zone _homeZone = Zone.current;

  /// The zones the last few connects ran the library in, newest last (debug
  /// builds only).
  @visibleForTesting
  final List<Zone> debugConnectZones = [];

  String? _lastConnectionError;
  MqttErrorKind? _lastConnectionErrorKind;

  /// Technical description of the last failure, in English on purpose: for the
  /// log and the error dialog's details section.
  String? get lastConnectionError => _lastConnectionError;

  /// Classification of [lastConnectionError] for localized display.
  MqttErrorKind? get lastConnectionErrorKind => _lastConnectionErrorKind;

  void _setConnectionError(MqttErrorKind kind, String technicalMessage) {
    _lastConnectionErrorKind = kind;
    _lastConnectionError = technicalMessage;
    OvmsMqttLogger.log('MQTT: $technicalMessage');
  }

  Timer? _reconnectTimer;
  // Re-arms the reconnect chain when it ends up idle in a non-connected state
  // (see _onWatchdogTick).
  Timer? _watchdogTimer;
  // Resets the reconnect counter only after a stable period, so the backoff
  // still grows in rapid connect/disconnect loops.
  Timer? _stableConnectionTimer;
  static const int _stableConnectionSeconds = 15;
  // Delays the UI change to "reconnecting", so broker-initiated reconnects
  // within the window (e.g. TurboServ's ~30 s refresh cycle) stay invisible.
  Timer? _uiReconnectDebounceTimer;
  static const int _uiReconnectDebounceMs = 1500;

  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _messageSubscription;
  StreamSubscription<bool>? _connectivitySubscription;

  Map<String, dynamic>? _lastConnectionParams;
  DateTime? _lastConnectedTime;
  // Token of the current connect() attempt, bumped by each new attempt, a
  // timeout and disconnect(). An attempt that resolves with an outdated token
  // must be discarded, or it would drive the reconnect path a second time.
  int _connectionGeneration = 0;
  // Last time the socket delivered a PINGRESP or a publish. Tells an idle
  // connection from a silently half-open one.
  DateTime? _lastPongTime;
  DateTime? _lastInboundTime;

  bool _isInBackground = false;
  DateTime? _backgroundedAt;

  // A reconnect was skipped because timers had been suspended. The watchdog
  // stays out until the next connect(), or it would restart the chain that
  // was just stopped.
  bool _reconnectSkippedAfterSuspend = false;

  // Single-flight guard: concurrent callers (startup, reconnect timer,
  // foreground return) share one connect(), because two parallel CONNECTs with
  // one client identity make the broker kick sessions in a loop. A connect with
  // other parameters ([_inFlightParams]), or after disconnect(), starts its
  // own.
  Future<bool>? _inFlightConnect;
  Map<String, dynamic>? _inFlightParams;

  // Consecutive disconnects with an uptime < 5 s (session takeover, overload):
  // the backoff gets a floor delay instead of starting from attempt #1.
  int _consecutiveRapidDisconnects = 0;

  // Consecutive TLS handshake failures. Repeated ones are a configuration error
  // (e.g. TLS against the plaintext port 1883) that a retry cannot fix.
  int _consecutiveTlsFailures = 0;

  final Map<String, Completer<bool>> _pendingSubscriptions = {};
  final Map<String, Completer<bool>> _pendingUnsubscriptions = {};
  final Set<String> _subscribedTopics = {};

  // The reconnect schedule and its constants live in ReconnectPolicy.
  static const ReconnectPolicy _reconnectPolicy = ReconnectPolicy();
  final Random _random = Random();

  // After this many consecutive TLS failures auto-retry stops.
  static const int _maxConsecutiveTlsFailures = 4;
  // Cadence of the reconnect-chain watchdog (see _onWatchdogTick).
  static const int _watchdogIntervalSeconds = 30;
  // A reconnect timer firing this much later than scheduled means timers were
  // suspended and the app was not visible (Doze, iOS suspend, headless engine).
  // The attempt is skipped; foreground return or connectivity drives it
  // instead.
  static const int _timerLatenessThresholdMs = 60000;
  // No inbound traffic for 1.5x the keepalive period means the socket is dead,
  // even without a disconnect event (none fires while timers are suspended).
  static const int _staleInboundThresholdSeconds = 45;
  static const int _connectionTimeoutSeconds = 30;
  static const int _connectionTimeoutSecondsRetry = 15;
  // Sent in the CONNECT packet; must match keepAlivePeriod on the client
  // object, so server timeout (1.5x this value) and client pings use the same
  // period.
  static const int _keepAlivePeriodSeconds = 30;
  // The library disconnects when a PINGREQ stays unanswered this long. Must be
  // above _keepAlivePeriodSeconds, so it never fires on a healthy idle broker.
  static const int _noPingResponseSeconds = 40;

  /// Whether the user disconnected (or never connected).
  bool get isManuallyDisconnected =>
      _stateMachine.state == OvmsMqttState.disconnected &&
      _lastConnectionParams == null;

  MqttService({
    required String persistentClientId,
    NetworkMonitorService? networkMonitor,
  })  : _networkMonitor = networkMonitor,
        // The broker identifies sessions by this identifier, so two engine
        // instances sharing one (e.g. a background engine beside the app) would
        // kick each other off in a loop. Topics use the bare persistent ID.
        _mqttClientId =
            '$persistentClientId-${Random().nextInt(0x10000).toRadixString(16).padLeft(4, '0')}' {
    OvmsMqttLogger.log('MQTT: Instance client id: $_mqttClientId');
    _initializeConnectivityListener();
    _watchdogTimer = Timer.periodic(
      const Duration(seconds: _watchdogIntervalSeconds),
      _onWatchdogTick,
    );
  }

  Stream<MqttInboundMessage> get messages => _messageStreamController.stream;
  OvmsMqttState get state => _stateMachine.state;

  void _initializeConnectivityListener() {
    if (_networkMonitor == null) {
      OvmsMqttLogger.log('MQTT: Network monitor not available');
      return;
    }

    _connectivitySubscription = _networkMonitor!.connectivityStream.listen(
      (bool hasConnectivity) => _onConnectivityChanged(hasConnectivity),
      onError: (Object e) => OvmsMqttLogger.log('MQTT: Connectivity stream error: $e'),
    );
  }

  void _onConnectivityChanged(bool hasConnectivity) {
    OvmsMqttLogger.log('MQTT: Network changed (hasConnectivity: $hasConnectivity)');

    // Advisory only: OS connectivity flapping (e.g. Android dropping
    // NET_CAPABILITY_VALIDATED on weak Wi-Fi) must not disconnect a healthy
    // socket. Keepalive and socket errors detect a dead one.
    if (!hasConnectivity) {
      // Do not cancel a pending retry: the matching "network is back" event
      // does not always arrive. _scheduleReconnection slows the cadence
      // instead.
      OvmsMqttLogger.log('MQTT: Network unavailable (advisory, retries continue)');
      return;
    }

    // Network is back: when not connected, retry sooner than the backoff would.
    final needsReconnect =
        (_stateMachine.state == OvmsMqttState.disconnected ||
            _stateMachine.state == OvmsMqttState.reconnecting ||
            _stateMachine.state == OvmsMqttState.error) &&
        _lastConnectionParams != null &&
        !_isInBackground;

    if (needsReconnect) {
      OvmsMqttLogger.log('MQTT: Network available, triggering immediate reconnection');
      resetReconnectTimerAndAttemptConnect();
    }
  }

  bool get _hasConnectivity {
    if (_networkMonitor == null) return true;
    return _networkMonitor!.hasConnectivity;
  }

  Future<bool> connect({
    required String server,
    required int port,
    String? username,
    String? password,
    bool useTLS = false,
    bool ignoreSslErrors = false,
    String? ovmsUsername,
    String? vehicleId,
    String? willTopic,
  }) async {
    final params = <String, dynamic>{
      'server': server,
      'port': port,
      'username': username,
      'password': password,
      'useTLS': useTLS,
      'ignoreSslErrors': ignoreSslErrors,
      'ovmsUsername': ovmsUsername,
      'vehicleId': vehicleId,
      'willTopic': willTopic,
    };
    _reconnectSkippedAfterSuspend = false;

    // Single-flight: share the attempt in flight, but only one with the same
    // parameters. Any other caller would get that attempt's outcome reported as
    // its own, and nothing would connect with what it asked for.
    final existing = _inFlightConnect;
    if (existing != null) {
      if (mapEquals(_inFlightParams, params)) {
        OvmsMqttLogger.log(
            'MQTT: Connect already in flight, awaiting existing attempt');
        return existing;
      }
      // _doConnect takes a new generation before its first await, which
      // retires the attempt in flight at its next one.
      OvmsMqttLogger.log(
          'MQTT: Connect with other parameters supersedes the attempt in flight');
    }

    final attempt = _doConnect(params);
    _inFlightConnect = attempt;
    _inFlightParams = params;
    try {
      return await attempt;
    } finally {
      // Only clear the slot if this attempt still owns it; a newer one may have
      // taken it meanwhile.
      if (identical(_inFlightConnect, attempt)) {
        _inFlightConnect = null;
        _inFlightParams = null;
      }
    }
  }

  Future<bool> _doConnect(Map<String, dynamic> params) async {
    final server = params['server'] as String;
    final port = params['port'] as int;
    final username = params['username'] as String?;
    final password = params['password'] as String?;
    final useTLS = params['useTLS'] as bool;
    final ignoreSslErrors = params['ignoreSslErrors'] as bool;
    final willTopic = params['willTopic'] as String?;

    // Taken before the first await and checked after every one: disconnect(), a
    // superseding connect() and the timeout advance it, and a retired attempt
    // must not build a client, open a socket or drive any state.
    final int generation = ++_connectionGeneration;

    if (!_hasConnectivity) {
      // Never a reason to skip the attempt: the signal may be wrong (Android
      // reports a lost Wi-Fi while cellular is up), and nothing would
      // reschedule. Without a network the connect simply fails fast.
      OvmsMqttLogger.log('MQTT: OS reports no network — attempting anyway');
    }

    _lastConnectionError = null;
    _lastConnectionErrorKind = null;
    _lastConnectionParams = params;

    if (_client != null && _stateMachine.isConnected) {
      final sameParams = _client!.server == server &&
          _client!.port == port &&
          _client!.clientIdentifier == _mqttClientId &&
          _client!.secure == useTLS;
      if (sameParams) {
        OvmsMqttLogger.log('MQTT: Already connected with same parameters');
        return true;
      }
      OvmsMqttLogger.log('MQTT: Parameters changed, reconnecting');
      await _cleanupClient();
      if (generation != _connectionGeneration) return false;
    }

    if (!_stateMachine.processEvent(MqttConnectionEvent.connect)) {
      // connected, backgrounded and switchingVehicle reject `connect`. Bailing
      // out would leave no retry scheduled, and a new client is built anyway,
      // so reset.
      OvmsMqttLogger.log(
          'MQTT: ${_stateMachine.state} rejects connect, resetting state machine');
      _stateMachine.reset();
      if (!_stateMachine.processEvent(MqttConnectionEvent.connect)) {
        OvmsMqttLogger.log('MQTT: Still cannot enter connecting, aborting');
        return false;
      }
    }
    _updateConnectionNotifier();

    _reconnectTimer?.cancel();

    await _cleanupClient();
    if (generation != _connectionGeneration) {
      OvmsMqttLogger.log(
          'MQTT: Connect attempt retired during cleanup (disconnect or newer attempt)');
      return false;
    }
    // One attempt per client: the library's own retry loop (default three)
    // cannot be stopped, so a dropped client would send CONNECT again under the
    // same id and the broker would kick the live session.
    // [_scheduleReconnection] retries.
    _client = MqttServerClient.withPort(server, _mqttClientId, port,
        maxConnectionAttempts: 1);
    _configureClient(useTLS, ignoreSslErrors);

    final timeoutSeconds = _stateMachine.reconnectAttempts == 0
        ? _connectionTimeoutSeconds
        : _connectionTimeoutSecondsRetry;

    try {
      OvmsMqttLogger.log('MQTT: Connecting to $server:$port (TLS: $useTLS)');

      var connMessage = MqttConnectMessage()
          .withClientIdentifier(_mqttClientId)
          .startClean()
          .withSessionExpiryInterval(300)
          // Must be set here: MqttConnectMessage.keepAlive defaults to 0, which
          // FlashMQ replaces with its own 5 s default, dropping us between
          // pings.
          .keepAliveFor(_keepAlivePeriodSeconds);

      // Last will: tells the module we are gone when the process is killed or
      // the socket dies. A clean disconnect() discards it, hence the explicit
      // active=0 publishes. The will delay defaults to 0, so it is sent at once
      // despite the session expiry above.
      if (willTopic != null && willTopic.isNotEmpty) {
        final willPayload = MqttPayloadBuilder()..addString('0');
        connMessage = connMessage
            .will()
            .withWillTopic(willTopic)
            .withWillQos(MqttQos.atLeastOnce)
            .withWillPayload(willPayload.payload!);
        OvmsMqttLogger.log('MQTT: Last will set on $willTopic');
      }

      _client!.connectionMessage = connMessage;

      // The timeout must be on the awaited future, not on a side timer:
      // mqtt5_client gives Socket.connect none, so on a Wi-Fi out of range it
      // can stay pending for minutes, and the single-flight guard would make
      // every later connect() wait for this dead attempt.
      final connResult = await _connectInGuardedZone(
        _client!,
        username?.isEmpty ?? true ? null : username,
        password?.isEmpty ?? true ? null : password,
      ).timeout(Duration(seconds: timeoutSeconds));

      // A newer attempt already drives the state; using this stale result would
      // schedule a second reconnect.
      if (generation != _connectionGeneration) {
        OvmsMqttLogger.log('MQTT: Stale connect() result ignored (superseded by timeout/newer attempt)');
        return false;
      }

      if (connResult?.state == MqttConnectionState.connected) {
        _onConnectionSuccess();
        return true;
      } else {
        _setConnectionError(MqttErrorKind.rejected,
            'Connection failed: ${connResult?.reasonCode ?? 'unknown'}');
        _onConnectionFailed();
        return false;
      }
    } on TimeoutException {
      if (generation != _connectionGeneration) return false;
      // The socket is wedged (unreachable gateway, stalled TLS handshake).
      // Advance the generation so the orphaned attempt cannot drive any state,
      // drop the client and reconnect from scratch.
      _connectionGeneration++;
      _setConnectionError(
          MqttErrorKind.timeout, 'Connection timeout after ${timeoutSeconds}s');
      _abandonClient();
      _onConnectionFailed();
      return false;
    } on TlsException catch (e) {
      if (generation != _connectionGeneration) return false;
      _setConnectionError(MqttErrorKind.tls, 'TLS Error: ${e.message}');
      _consecutiveTlsFailures++;
      if (_consecutiveTlsFailures >= _maxConsecutiveTlsFailures) {
        // A configuration problem (e.g. TLS against plaintext port 1883), not a
        // network hiccup: stop retrying and show the error. Foreground return
        // and connectivity changes still allow a fresh attempt.
        _setConnectionError(MqttErrorKind.tlsConfiguration,
            'TLS handshake failed $_consecutiveTlsFailures times — check server port and TLS settings');
        _enterErrorState(_lastConnectionError!);
        return false;
      }
      _onConnectionFailed();
      return false;
    } on SocketException catch (e) {
      if (generation != _connectionGeneration) return false;
      _setConnectionError(MqttErrorKind.network,
          'Network Error: ${e.osError?.message ?? e.message}');
      _onConnectionFailed();
      return false;
    } on MqttNoConnectionException catch (e) {
      if (generation != _connectionGeneration) return false;
      // The library throws on a refused CONNACK (wrong user name or password);
      // the reason code tells it from a socket that never opened.
      final reason = _client?.connectionStatus?.reasonCode;
      if (reason == null ||
          reason == MqttConnectReasonCode.success ||
          reason == MqttConnectReasonCode.notSet) {
        _setConnectionError(MqttErrorKind.unknown, 'Connection Error: $e');
      } else {
        _setConnectionError(
            MqttErrorKind.rejected, 'Connection failed: $reason');
      }
      _onConnectionFailed();
      return false;
    } catch (e) {
      if (generation != _connectionGeneration) return false;
      _setConnectionError(MqttErrorKind.unknown, 'Connection Error: $e');
      _onConnectionFailed();
      return false;
    }
  }

  /// The library's `connect`, run in an error zone that outlives it.
  ///
  /// mqtt5_client never listens to the socket's `done` future, so a write into
  /// a socket the OS destroyed (`ECONNABORTED`, errno 103, on Android) is an
  /// uncaught error in the zone the socket was created in, i.e. this one. It is
  /// only logged: the read side still reports through onError → onDisconnected.
  ///
  /// The result travels through a completer created outside, because a future
  /// does not deliver errors across a zone boundary and [_doConnect] must catch
  /// them.
  Future<MqttConnectionStatus?> _connectInGuardedZone(
    MqttServerClient client,
    String? username,
    String? password,
  ) {
    final result = Completer<MqttConnectionStatus?>();
    // A child of the home zone, never of the previous connect's.
    _homeZone.run(() => runZonedGuarded(
      () {
        assert(() {
          debugConnectZones.add(Zone.current);
          if (debugConnectZones.length > 8) debugConnectZones.removeAt(0);
          return true;
        }());
        client.connect(username, password).then(
          (status) {
            if (!result.isCompleted) result.complete(status);
          },
          onError: (Object error, StackTrace stack) {
            if (!result.isCompleted) result.completeError(error, stack);
          },
        );
      },
      (Object error, StackTrace stack) {
        if (!result.isCompleted) {
          result.completeError(error, stack);
          return;
        }
        OvmsMqttLogger.log('MQTT: Socket error outside any listener: $error');
      },
    ));
    return result.future;
  }

  void _configureClient(bool useTLS, bool ignoreSslErrors) {
    if (_client == null) return;

    _client!.secure = useTLS;
    _client!.logging(on: false);
    _client!.keepAlivePeriod = _keepAlivePeriodSeconds;
    _client!.autoReconnect = false;

    // Detects silently half-open sockets: without a PINGRESP in this window the
    // library fires onDisconnected, which enters the normal reconnect path.
    _client!.disconnectOnNoResponsePeriod = _noPingResponseSeconds;
    _client!.pongCallback = _onPongReceived;

    // The library calls these from the guarded zone around connect; run them in
    // the home zone ([_homeZone]).
    _client!.onConnected = () => _homeZone.run(_onConnectedCallback);
    _client!.onDisconnected = () => _homeZone.run(_onDisconnectedCallback);
    _client!.onSubscribed =
        (s) => _homeZone.run(() => _onSubscribedCallback(s));
    _client!.onSubscribeFail =
        (s) => _homeZone.run(() => _onSubscribeFailCallback(s));
    _client!.onUnsubscribed =
        (s) => _homeZone.run(() => _onUnsubscribedCallback(s));

    if (useTLS) {
      if (ignoreSslErrors) {
        _client!.securityContext = SecurityContext(withTrustedRoots: false);
        _client!.onBadCertificate = (certificate) {
          OvmsMqttLogger.log('MQTT: Ignoring bad certificate (ignoreSslErrors=true)');
          return true;
        };
      } else {
        _client!.onBadCertificate = (certificate) {
          OvmsMqttLogger.log('MQTT: Bad certificate rejected');
          _lastConnectionError = 'TLS Error: Invalid certificate';
          return false;
        };
      }
    }
  }

  /// Drops the current client without letting it drive any further state.
  ///
  /// The callbacks must be detached first: a wedged client can fire
  /// onDisconnected minutes later and would tear down the healthy new
  /// connection.
  void _abandonClient() {
    final stale = _client;
    _client = null;
    if (stale == null) return;
    stale.onDisconnected = null;
    stale.onConnected = null;
    stale.onSubscribed = null;
    stale.onSubscribeFail = null;
    stale.onUnsubscribed = null;
    stale.pongCallback = null;
    try {
      stale.disconnect();
    } catch (e) {
      // Harmless as the client is discarded, but logged as evidence about the
      // socket when diagnosing a reconnect loop.
      OvmsMqttLogger.log('MQTT: Discarding stale client threw: $e');
    }
  }

  void _onConnectionSuccess() {
    _stateMachine.processEvent(MqttConnectionEvent.connectionSuccess);
    _lastConnectedTime = DateTime.now();
    // Seed liveness from the connect moment so the getter is not stale.
    _lastInboundTime = _lastConnectedTime;
    _lastPongTime = null;
    // A successful handshake proves the TLS settings are fine.
    _consecutiveTlsFailures = 0;
    _updateConnectionNotifier();
    _listenToMessages();
    OvmsMqttLogger.log('MQTT: Connected successfully');

    // Reset the reconnect counter only once the connection proves stable, or
    // the backoff could never grow in a rapid connect/disconnect loop.
    _stableConnectionTimer?.cancel();
    _stableConnectionTimer = Timer(Duration(seconds: _stableConnectionSeconds), () {
      _stableConnectionTimer = null;
      if (_stateMachine.isConnected || _stateMachine.isOperational) {
        _stateMachine.resetReconnectAttempts();
        autoReconnectAttemptsNotifier.value = 0;
        _consecutiveRapidDisconnects = 0;
        OvmsMqttLogger.log('MQTT: Connection stable for ${_stableConnectionSeconds}s, resetting reconnect counter');
      }
    });
  }

  /// Enters the terminal error state. For configuration problems only;
  /// transient network failures retry forever with capped backoff.
  void _enterErrorState(String message) {
    _reconnectTimer?.cancel();
    _stateMachine.processEvent(MqttConnectionEvent.fatalError);
    _stateMachine.setError(message);
    _updateConnectionNotifier();
  }

  void _onConnectionFailed() {
    _stateMachine.processEvent(MqttConnectionEvent.connectionFailed);
    _updateConnectionNotifier();
    _scheduleReconnection();
  }

  void _onConnectedCallback() {
    OvmsMqttLogger.log('MQTT: onConnected callback');
  }

  /// Called by the library on a PINGRESP.
  void _onPongReceived() {
    _lastPongTime = DateTime.now();
  }

  /// When the socket last delivered data (PINGRESP or publish). Use this, not
  /// the connection state, to judge whether the link is alive.
  DateTime? get lastInboundActivity {
    final pong = _lastPongTime;
    final msg = _lastInboundTime;
    if (pong == null) return msg;
    if (msg == null) return pong;
    return pong.isAfter(msg) ? pong : msg;
  }

  void _onDisconnectedCallback() {
    _stableConnectionTimer?.cancel();
    _stableConnectionTimer = null;

    // Origin and MQTT5 reason code tell broker- from client-initiated
    // disconnects (0x8E = Session Taken Over, 0x8D = Keep Alive Timeout, 0x96 =
    // Message Rate Too High).
    final status = _client?.connectionStatus;
    final origin = status?.disconnectionOrigin;
    final reasonCode = status?.reasonCode;
    final uptime = _lastConnectedTime != null
        ? '${DateTime.now().difference(_lastConnectedTime!).inSeconds}s'
        : '?s';
    final lastInbound = lastInboundActivity != null
        ? '${DateTime.now().difference(lastInboundActivity!).inSeconds}s ago'
        : '?';
    OvmsMqttLogger.log(
      'MQTT: onDisconnected | state: ${_stateMachine.state}'
      ' | origin: $origin | reason: $reasonCode | uptime: $uptime'
      ' | lastInbound: $lastInbound',
    );

    if (_stateMachine.state == OvmsMqttState.connecting ||
        _stateMachine.state == OvmsMqttState.reconnecting) {
      return;
    }

    if (_stateMachine.isConnected || _stateMachine.isOperational) {
      _stateMachine.processEvent(MqttConnectionEvent.connectionLost);
      _updateConnectionNotifier();

      if (_lastConnectedTime != null) {
        final duration = DateTime.now().difference(_lastConnectedTime!);
        if (duration.inSeconds < 5) {
          _consecutiveRapidDisconnects++;
          OvmsMqttLogger.log(
              'MQTT: Rapid disconnect detected (${duration.inSeconds}s, $_consecutiveRapidDisconnects in a row)');
        }
      }

      _scheduleReconnection();
    }
  }

  void _scheduleReconnection() {
    // Never reconnect in the background; foreground return does it.
    if (_isInBackground) {
      OvmsMqttLogger.log('MQTT: Skipping reconnection (app in background)');
      return;
    }

    // ReconnectPolicy documents why each rule of the schedule exists.
    final baseDelay = _reconnectPolicy.baseDelayMs(
      attempts: _stateMachine.reconnectAttempts,
      consecutiveRapidDisconnects: _consecutiveRapidDisconnects,
      hasConnectivity: _hasConnectivity,
    );
    if (!_hasConnectivity) {
      OvmsMqttLogger.log('MQTT: No network reported, slowing retry cadence');
    }
    final delayMs = baseDelay + _reconnectPolicy.jitterMs(baseDelay, _random);

    _stateMachine.processEvent(MqttConnectionEvent.reconnectAttempt);
    autoReconnectAttemptsNotifier.value = _stateMachine.reconnectAttempts;

    OvmsMqttLogger.log('MQTT: Reconnect attempt #${_stateMachine.reconnectAttempts} in ${delayMs}ms');

    final scheduledAt = DateTime.now();
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(
      Duration(milliseconds: delayMs),
      () => _onReconnectTimerFired(scheduledAt, delayMs),
    );
  }

  void _onReconnectTimerFired(DateTime scheduledAt, int expectedDelayMs) {
    // Firing much later than scheduled means timers were suspended (Doze, iOS
    // suspend, headless engine): the app was not visible, whatever
    // _isInBackground says, as headless engines get no lifecycle events. Skip,
    // or it would reconnect all night.
    final elapsedMs = DateTime.now().difference(scheduledAt).inMilliseconds;
    if (timersWereSuspended(
      expectedDelayMs: expectedDelayMs,
      actualElapsedMs: elapsedMs,
      thresholdMs: _timerLatenessThresholdMs,
    )) {
      final lateMs = elapsedMs - expectedDelayMs;
      OvmsMqttLogger.log(
          'MQTT: Reconnect timer fired ${(lateMs / 1000).round()}s late — timers were suspended, skipping background attempt');
      _reconnectSkippedAfterSuspend = true;
      _stateMachine.resetReconnectAttempts();
      autoReconnectAttemptsNotifier.value = 0;
      return;
    }

    if (_isInBackground) {
      OvmsMqttLogger.log('MQTT: Skipping reconnect attempt (app in background)');
      return;
    }

    _attemptReconnection();
  }

  void _attemptReconnection() {
    if (_lastConnectionParams == null) {
      OvmsMqttLogger.log('MQTT: Cannot reconnect, no saved parameters');
      return;
    }

    connect(
      server: _lastConnectionParams!['server'] as String,
      port: _lastConnectionParams!['port'] as int,
      username: _lastConnectionParams!['username'] as String?,
      password: _lastConnectionParams!['password'] as String?,
      useTLS: _lastConnectionParams!['useTLS'] as bool,
      ignoreSslErrors: _lastConnectionParams!['ignoreSslErrors'] as bool,
      ovmsUsername: _lastConnectionParams!['ovmsUsername'] as String?,
      vehicleId: _lastConnectionParams!['vehicleId'] as String?,
      willTopic: _lastConnectionParams!['willTopic'] as String?,
    );
  }

  /// Safety net for the reconnect chain: restarts it when the state is not
  /// connected and nothing is pending, e.g. after an invalid transition or an
  /// abandoned attempt.
  void _onWatchdogTick(Timer _) {
    if (_isInBackground || _reconnectSkippedAfterSuspend) return;
    // Never connected, or a user-initiated disconnect: nothing to restore.
    if (_lastConnectionParams == null) return;
    if (_stateMachine.isConnected) return;
    // Terminal config error (TLS mismatch): retrying cannot help.
    if (_stateMachine.state == OvmsMqttState.error) return;
    if (_inFlightConnect != null) return;
    if (_reconnectTimer?.isActive ?? false) return;

    OvmsMqttLogger.log(
        'MQTT: Watchdog — ${_stateMachine.state} with nothing pending, restarting reconnect chain');
    resetReconnectTimerAndAttemptConnect();
  }

  /// Runs the reconnect timer's callback as if it had been due at
  /// [scheduledAt].
  @visibleForTesting
  void debugFireReconnectTimer(DateTime scheduledAt) {
    _reconnectTimer?.cancel();
    _onReconnectTimerFired(scheduledAt, 0);
  }

  @visibleForTesting
  void debugWatchdogTick() => _onWatchdogTick(_watchdogTimer!);

  /// Resets the reconnect state and reconnects immediately.
  void resetReconnectTimerAndAttemptConnect() {
    if (_lastConnectionParams == null) {
      OvmsMqttLogger.log('MQTT: Cannot reconnect, no saved parameters');
      return;
    }

    if (_stateMachine.isConnected) {
      OvmsMqttLogger.log('MQTT: Already connected, ignoring reconnect request');
      return;
    }

    if (_inFlightConnect != null) {
      // Resetting the state machine now would make it reject the running
      // attempt's success event, so only the backoff is cleared.
      OvmsMqttLogger.log('MQTT: Reconnect requested while connect in flight, resetting attempts only');
      _stateMachine.resetReconnectAttempts();
      autoReconnectAttemptsNotifier.value = 0;
      return;
    }

    OvmsMqttLogger.log('MQTT: Resetting and attempting immediate reconnection');
    _reconnectTimer?.cancel();
    _stateMachine.reset();
    autoReconnectAttemptsNotifier.value = 0;
    _attemptReconnection();
  }

  /// Tells the service about app lifecycle changes.
  ///
  /// Background periods under 10 s (e.g. Face ID) keep the connection; after
  /// longer ones it is kept only if it still shows inbound activity.
  void setAppInBackground(bool isInBackground) {
    _isInBackground = isInBackground;

    if (isInBackground) {
      _backgroundedAt = DateTime.now();
      // A pending reconnect must not fire while backgrounded, or it would
      // connect in every Doze maintenance window all night.
      _reconnectTimer?.cancel();
      if (_stateMachine.processEvent(MqttConnectionEvent.enterBackground)) {
        OvmsMqttLogger.log('MQTT: Entering background mode');
      }
      _updateConnectionNotifier();
    } else {
      final backgroundDuration = _backgroundedAt != null
          ? DateTime.now().difference(_backgroundedAt!)
          : const Duration(minutes: 60);
      _backgroundedAt = null;

      OvmsMqttLogger.log('MQTT: Returning to foreground (backgrounded ${backgroundDuration.inSeconds}s)');

      if (_stateMachine.state == OvmsMqttState.backgrounded) {
        if (backgroundDuration.inSeconds < 10) {
          _stateMachine.processEvent(MqttConnectionEvent.enterForeground);
          OvmsMqttLogger.log('MQTT: Brief background, keeping existing connection');
        } else {
          // The socket often survives a long background: reconnect only when it
          // shows no inbound activity.
          _stateMachine.processEvent(MqttConnectionEvent.enterForeground);
          if (!_forceReconnectIfStale(reason: 'long background')) {
            OvmsMqttLogger.log('MQTT: Long background but socket alive, keeping connection');
          }
        }
      } else if (!_stateMachine.isConnected && _lastConnectionParams != null) {
        // The socket died while backgrounded and _scheduleReconnection bailed
        // out, so no reconnect timer is pending. Also covers 'disconnected' and
        // 'error'.
        OvmsMqttLogger.log(
          'MQTT: Foreground return in ${_stateMachine.state} state, forcing reconnect');
        resetReconnectTimerAndAttemptConnect();
      }

      // The state may still say "connected" although the socket died while
      // timers were suspended. Check now instead of waiting up to 40 s for the
      // library's ping watchdog.
      _forceReconnectIfStale(reason: 'foreground return');

      _updateConnectionNotifier();
    }
  }

  /// Tears down and reconnects a "connected" link without inbound traffic for
  /// longer than [_staleInboundThresholdSeconds]. Returns true if it did.
  bool _forceReconnectIfStale({required String reason}) {
    if (!_stateMachine.isConnected) return false;
    final last = lastInboundActivity;
    if (last == null) return false;
    final ageSeconds = DateTime.now().difference(last).inSeconds;
    if (ageSeconds <= _staleInboundThresholdSeconds) return false;

    OvmsMqttLogger.log(
        'MQTT: Connection stale (no inbound for ${ageSeconds}s) — $reason, forcing reconnect');
    _reconnectTimer?.cancel();
    try {
      // Normally fires onDisconnected synchronously, which enters the regular
      // connectionLost → reconnect path.
      _client?.disconnect();
    } catch (e) {
      // The block below then drives the reconnect by hand; logged to tell the
      // two paths apart.
      OvmsMqttLogger.log('MQTT: Forced disconnect threw: $e');
    }
    if (_stateMachine.isConnected) {
      // Callback did not fire (client already gone): drive the path manually.
      _stateMachine.processEvent(MqttConnectionEvent.connectionLost);
      _updateConnectionNotifier();
      _scheduleReconnection();
    }
    return true;
  }

  void subscribe(String topic) {
    if (!_stateMachine.isConnected || _client == null) {
      OvmsMqttLogger.log('MQTT: Cannot subscribe, not connected');
      return;
    }
    if (_subscribedTopics.contains(topic)) return;
    OvmsMqttLogger.log('MQTT: Subscribing to $topic');
    _client!.subscribe(topic, MqttQos.atMostOnce);
  }

  Future<bool> subscribeWithAck(
    String topic, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (!_stateMachine.isConnected || _client == null) {
      OvmsMqttLogger.log('MQTT: Cannot subscribe, not connected');
      return false;
    }
    if (_subscribedTopics.contains(topic)) return true;

    final client = _client!;
    final completer = _ackFor(_pendingSubscriptions, topic);

    OvmsMqttLogger.log('MQTT: Subscribing to $topic (waiting for ACK)');
    client.subscribe(topic, MqttQos.atMostOnce);

    return completer.future.timeout(timeout, onTimeout: () {
      OvmsMqttLogger.log('MQTT: Subscribe timeout for $topic');
      // A missing SUBACK without other inbound traffic means a dead connection,
      // but only if this socket is still the one in use.
      if (identical(client, _client)) {
        _forceReconnectIfStale(reason: 'subscribe timeout');
      }
      return false;
    });
  }

  /// Subscribes to multiple topics; true if all succeeded. All SUBSCRIBE
  /// packets are sent before awaiting any ACK, so TCP can coalesce them.
  Future<bool> subscribeMultipleWithAck(
    List<String> topics, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (!_stateMachine.isConnected || _client == null) {
      OvmsMqttLogger.log('MQTT: Cannot subscribe, not connected');
      return false;
    }

    final newTopics = topics.where((t) => !_subscribedTopics.contains(t)).toList();
    if (newTopics.isEmpty) return true;

    final client = _client!;
    var timedOut = false;

    // Register all completers before sending.
    final completers = <String, Completer<bool>>{
      for (final topic in newTopics) topic: _ackFor(_pendingSubscriptions, topic),
    };

    for (final topic in newTopics) {
      OvmsMqttLogger.log('MQTT: Subscribing to $topic');
      client.subscribe(topic, MqttQos.atMostOnce);
    }

    final results = await Future.wait(
      completers.entries.map((e) => e.value.future.timeout(
        timeout,
        onTimeout: () {
          OvmsMqttLogger.log('MQTT: Subscribe timeout for ${e.key}');
          timedOut = true;
          return false;
        },
      )),
    );
    final allOk = results.every((r) => r);
    // Only a SUBACK missing on the client still in use says anything about its
    // socket. One failed by [_abortPendingAcks] does not, and a teardown would
    // hit the connection coming up.
    if (timedOut && identical(client, _client)) {
      // Without other inbound traffic the socket is dead.
      _forceReconnectIfStale(reason: 'subscribe timeout');
    }
    return allOk;
  }

  void unsubscribe(String topic) {
    if (!_stateMachine.isConnected || _client == null) {
      OvmsMqttLogger.log('MQTT: Cannot unsubscribe, not connected');
      return;
    }
    OvmsMqttLogger.log('MQTT: Unsubscribing from $topic');
    _client!.unsubscribeStringTopic(topic);
    _subscribedTopics.remove(topic);
  }

  Future<bool> unsubscribeWithAck(
    String topic, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (!_stateMachine.isConnected || _client == null) {
      OvmsMqttLogger.log('MQTT: Cannot unsubscribe, not connected');
      return false;
    }
    if (!_subscribedTopics.contains(topic)) return true;

    final completer = _ackFor(_pendingUnsubscriptions, topic);

    OvmsMqttLogger.log('MQTT: Unsubscribing from $topic (waiting for ACK)');
    _client!.unsubscribeStringTopic(topic);

    return completer.future.timeout(timeout, onTimeout: () {
      OvmsMqttLogger.log('MQTT: Unsubscribe timeout for $topic');
      _subscribedTopics.remove(topic);
      return true;
    });
  }

  /// Unsubscribes from multiple topics, sending all packets before awaiting any
  /// ACK. Best-effort: timeouts still return true.
  Future<bool> unsubscribeMultipleWithAck(
    List<String> topics, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (!_stateMachine.isConnected || _client == null) {
      OvmsMqttLogger.log('MQTT: Cannot unsubscribe, not connected');
      return false;
    }

    // A topic counts as subscribed only from its SUBACK on. Wait for pending
    // ones, or a vehicle switched away from right after the connect stays
    // subscribed for the whole session.
    final client = _client;
    final pending = [
      for (final topic in topics)
        if (_pendingSubscriptions[topic] case final ack?) ack.future,
    ];
    if (pending.isNotEmpty) {
      await Future.wait(pending).timeout(timeout, onTimeout: () => const []);
      if (!_stateMachine.isConnected || !identical(client, _client)) {
        return false;
      }
    }

    final existingTopics = topics.where((t) => _subscribedTopics.contains(t)).toList();
    if (existingTopics.isEmpty) return true;

    final completers = <String, Completer<bool>>{
      for (final topic in existingTopics)
        topic: _ackFor(_pendingUnsubscriptions, topic),
    };

    for (final topic in existingTopics) {
      OvmsMqttLogger.log('MQTT: Unsubscribing from $topic');
      _client!.unsubscribeStringTopic(topic);
    }

    await Future.wait(
      completers.entries.map((e) => e.value.future.timeout(
        timeout,
        onTimeout: () {
          OvmsMqttLogger.log('MQTT: Unsubscribe timeout for ${e.key}');
          _subscribedTopics.remove(e.key);
          return true;
        },
      )),
    );
    return true;
  }

  /// The completer a caller waiting for [topic]'s SUBACK or UNSUBACK awaits.
  ///
  /// Shared by all callers for the same topic, and kept in the map when one
  /// caller's wait times out: only the acknowledgement ([_settleAck]) or losing
  /// the client ([_abortPendingAcks]) removes it. Replacing or removing it
  /// earlier would leave another caller waiting for an ACK that already
  /// arrived.
  Completer<bool> _ackFor(Map<String, Completer<bool>> pending, String topic) =>
      pending[topic] ??= Completer<bool>();

  void _settleAck(
      Map<String, Completer<bool>> pending, String topic, bool result) {
    final completer = pending.remove(topic);
    if (completer != null && !completer.isCompleted) completer.complete(result);
  }

  /// Answers everyone waiting for an ACK of a client that is gone: subscribes
  /// as failed, unsubscribes as done. Otherwise each would wait out its
  /// timeout.
  void _abortPendingAcks() {
    final subscriptions = _pendingSubscriptions.values.toList();
    final unsubscriptions = _pendingUnsubscriptions.values.toList();
    _pendingSubscriptions.clear();
    _pendingUnsubscriptions.clear();
    for (final completer in subscriptions) {
      if (!completer.isCompleted) completer.complete(false);
    }
    for (final completer in unsubscriptions) {
      if (!completer.isCompleted) completer.complete(true);
    }
  }

  /// Legacy wrapper for [subscribeMultipleWithAck].
  Future<void> performSubscriptions(List<String> topics) async {
    await subscribeMultipleWithAck(topics);
  }

  /// Legacy wrapper for [subscribeMultipleWithAck].
  Future<void> performSubscriptionsWithAck(List<String> topics) async {
    await subscribeMultipleWithAck(topics);
  }

  /// Legacy wrapper for [unsubscribeMultipleWithAck].
  Future<bool> performUnsubscriptions(List<String> topics) async {
    return await unsubscribeMultipleWithAck(topics);
  }

  /// Switches vehicle topics without disconnecting.
  Future<bool> switchVehicleTopics({
    required List<String> oldTopics,
    required List<String> newTopics,
  }) async {
    if (!_stateMachine.isConnected) {
      OvmsMqttLogger.log('MQTT: Cannot switch topics, not connected');
      return false;
    }

    if (!_stateMachine.processEvent(MqttConnectionEvent.switchVehicle)) {
      OvmsMqttLogger.log('MQTT: Cannot enter vehicle switching state');
      return false;
    }
    _updateConnectionNotifier();

    OvmsMqttLogger.log('MQTT: Switching vehicle topics (${oldTopics.length} → ${newTopics.length})');

    try {
      await unsubscribeMultipleWithAck(oldTopics);
      await subscribeMultipleWithAck(newTopics);

      _stateMachine.processEvent(MqttConnectionEvent.switchComplete);
      _updateConnectionNotifier();
      OvmsMqttLogger.log('MQTT: Vehicle topic switch completed');
      return true;
    } catch (e) {
      OvmsMqttLogger.log('MQTT: Vehicle topic switch failed: $e');
      if (_stateMachine.state == OvmsMqttState.switchingVehicle) {
        _stateMachine.processEvent(MqttConnectionEvent.switchComplete);
        _updateConnectionNotifier();
      }
      return false;
    }
  }

  void _onSubscribedCallback(MqttSubscription subscription) {
    final topic = subscription.topic.rawTopic ?? '';
    if (topic.isEmpty) return;
    OvmsMqttLogger.log('MQTT: Subscribed to $topic');
    _subscribedTopics.add(topic);
    _settleAck(_pendingSubscriptions, topic, true);
  }

  void _onSubscribeFailCallback(MqttSubscription subscription) {
    final topic = subscription.topic.rawTopic ?? '';
    if (topic.isEmpty) return;
    OvmsMqttLogger.log('MQTT: Subscribe failed for $topic');
    _settleAck(_pendingSubscriptions, topic, false);
  }

  void _onUnsubscribedCallback(MqttSubscription subscription) {
    final topic = subscription.topic.rawTopic ?? '';
    if (topic.isEmpty) return;
    OvmsMqttLogger.log('MQTT: Unsubscribed from $topic');
    _subscribedTopics.remove(topic);
    _settleAck(_pendingUnsubscriptions, topic, true);
  }

  void _listenToMessages() {
    _messageSubscription?.cancel();

    // Read once and keep the reference: mqtt5_client 5.x returns null as soon
    // as the client disconnects, so a second read could be null.
    final updates = _client?.updates;
    if (updates == null) {
      OvmsMqttLogger.log('MQTT: Updates stream is null');
      return;
    }

    // In the home zone and not guarded: an error in this handler is a bug for
    // the global handler. Socket errors belong to the zone around `connect`
    // ([_connectInGuardedZone]).
    _messageSubscription = _homeZone.run(() => updates.listen(
      (List<MqttReceivedMessage<MqttMessage>> messages) {
        _lastInboundTime = DateTime.now();
        for (final message in messages) {
          if (message.payload is MqttPublishMessage) {
            final pubMsg = message.payload as MqttPublishMessage;
            final topic = message.topic ?? '';
            if (topic.isEmpty) continue;
            try {
              final payloadBytes = pubMsg.payload.message;
              if (payloadBytes != null) {
                // Lenient: a module value in another encoding must not cost the
                // whole reply.
                final payload = utf8.decode(payloadBytes, allowMalformed: true);
                _messageStreamController.add(MqttInboundMessage(
                  topic: topic,
                  payload: payload,
                  // Set on the broker's stored copy; see
                  // [MqttInboundMessage].
                  retained: pubMsg.header?.retain ?? false,
                ));
              }
            } catch (e) {
              OvmsMqttLogger.log('MQTT: Failed to decode message on $topic: $e');
            }
          }
        }
      },
      onError: (Object error) {
        OvmsMqttLogger.log('MQTT: Message stream error: $error');
        // Make sure a stream error triggers the reconnect path.
        if (_stateMachine.isConnected || _stateMachine.isOperational) {
          _homeZone.run(_onDisconnectedCallback);
        }
      },
      cancelOnError: false,
    ));

    OvmsMqttLogger.log('MQTT: Listening to messages');
  }

  /// Returns whether [message] was handed to the socket. False means it was
  /// dropped: nothing is queued for the next connection.
  bool publish(String topic, String message, {bool retain = false}) {
    // isOperational too: in 'backgrounded' the socket is still open, and the
    // active=0 of that very transition must go out.
    if (_client == null ||
        !(_stateMachine.isConnected || _stateMachine.isOperational)) {
      OvmsMqttLogger.log('MQTT: Cannot publish, not connected');
      return false;
    }

    // UTF-8 like the module and the other transports. `addString` writes one
    // byte up to U+00FF and raw UTF-16 above: `ü` would arrive as 0xFC, and `Ċ`
    // (U+010A) as a line feed past the control-character check.
    final builder = MqttPayloadBuilder();
    builder.addUTF8String(message);

    try {
      _client!.publishMessage(
        topic,
        MqttQos.atLeastOnce,
        builder.payload!,
        retain: retain,
      );
      return true;
    } catch (e) {
      // The socket can be dead before onDisconnected has run, and the library
      // then throws.
      OvmsMqttLogger.log('MQTT: Publish to $topic failed: $e');
      return false;
    }
  }

  void disconnect() {
    OvmsMqttLogger.log('MQTT: Disconnect called');

    // Retire any in-flight connect(), whose late result must not drive the
    // state, and release its single-flight slot, so a later connect() starts
    // its own attempt instead of awaiting the retired one.
    _connectionGeneration++;
    _inFlightConnect = null;
    _inFlightParams = null;
    _reconnectTimer?.cancel();
    _stableConnectionTimer?.cancel();
    _uiReconnectDebounceTimer?.cancel();
    _uiReconnectDebounceTimer = null;

    _subscribedTopics.clear();
    _abortPendingAcks();

    // Before the state is announced: listeners read [isManuallyDisconnected] to
    // tell this from a failed attempt.
    _lastConnectionParams = null;
    _stateMachine.processEvent(MqttConnectionEvent.disconnect);
    _updateConnectionNotifier();

    _abandonClient();
  }

  Future<void> _cleanupClient() async {
    unawaited(_messageSubscription?.cancel());
    _messageSubscription = null;
    _stableConnectionTimer?.cancel();
    _stableConnectionTimer = null;

    _abandonClient();

    _subscribedTopics.clear();
    _abortPendingAcks();

    await Future.delayed(const Duration(milliseconds: 100));
  }

  void _updateConnectionNotifier() {
    final newState = _stateMachine.state;

    // Debounce connected → reconnecting/connecting, so a quick reconnect (e.g.
    // TurboServ's ~30 s refresh cycle) causes no flash.
    if ((newState == OvmsMqttState.reconnecting ||
            newState == OvmsMqttState.connecting) &&
        connectionStateNotifier.value == OvmsMqttState.connected) {
      _uiReconnectDebounceTimer ??= Timer(
        Duration(milliseconds: _uiReconnectDebounceMs),
        () {
          _uiReconnectDebounceTimer = null;
          OvmsMqttLogger.log('MQTT: UI reconnect debounce expired, showing state: ${_stateMachine.state}');
          connectionStateNotifier.value = _stateMachine.state;
        },
      );
      return;
    }

    // Any other state cancels the debounce and updates the UI immediately.
    final hadDebounce = _uiReconnectDebounceTimer != null;
    _uiReconnectDebounceTimer?.cancel();
    _uiReconnectDebounceTimer = null;

    if (hadDebounce &&
        newState == OvmsMqttState.connected &&
        connectionStateNotifier.value == OvmsMqttState.connected) {
      // Reconnected within the debounce window: the value does not change, so
      // force-notify, or the provider would not re-subscribe its topics
      // (cleared during cleanup).
      (connectionStateNotifier as _ForceableValueNotifier<OvmsMqttState>).forceNotify();
      return;
    }

    connectionStateNotifier.value = newState;
  }

  void dispose() {
    OvmsMqttLogger.log('MQTT: Disposing');

    disconnect();
    _messageSubscription?.cancel();
    _connectivitySubscription?.cancel();
    _reconnectTimer?.cancel();
    _watchdogTimer?.cancel();
    _stableConnectionTimer?.cancel();
    _uiReconnectDebounceTimer?.cancel();
    _messageStreamController.close();
    connectionStateNotifier.dispose();
    autoReconnectAttemptsNotifier.dispose();
  }
}
