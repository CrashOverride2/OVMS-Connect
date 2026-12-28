import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/services/wifi_connect_service.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Transport in use: [cloud] is MQTT, [direct] the module's own Wi-Fi access
/// point, [v2] the original OVMS TCP protocol (`lib/core/services/v2/`).
enum ConnectionMode { cloud, direct, v2 }

/// Result of probing the module's web server for reachability and identity.
class DirectModuleProbeResult {
  final bool reachable;

  /// Vehicle/module id from `<title data-moduleid="...">`; null if the page is
  /// reachable but lacks the attribute (very old firmware).
  final String? moduleId;
  final String? error;

  const DirectModuleProbeResult({
    required this.reachable,
    this.moduleId,
    this.error,
  });
}

class DirectCommandException implements Exception {
  final String message;
  final bool unauthorized;

  /// The request never reached the module or was never answered (timeout,
  /// refused or dropped socket), as opposed to an answer such as a status code
  /// or login form.
  final bool linkFailed;

  DirectCommandException(this.message,
      {this.unauthorized = false, this.linkFailed = false});

  @override
  String toString() => message;
}

/// How long a backgrounded app keeps the websocket; same rule as
/// [kV2BackgroundGrace]. It only spares a trip through the app switcher:
/// metrics arrive four times a second unseen, and a reconnect brings a full
/// dump.
const Duration kDirectBackgroundGrace = Duration(seconds: 10);

/// How long the websocket may go without a frame before it is taken for dead.
///
/// A healthy link delivers a frame at least once a second (`m.monotonic`),
/// while a Wi-Fi out of range reports neither close nor error. The margin is
/// wide because a firmware upload blocks the web server for many seconds.
const Duration kDirectSilenceTimeout = Duration(seconds: 30);

/// One decoded websocket frame, and whether
/// [DirectConnectionService.decodeFrame] had to repair it.
class DirectFrame {
  final Object? json;
  final bool repaired;

  const DirectFrame(this.json, {required this.repaired});
}

/// Direct connection to the OVMS module over its Wi-Fi access point.
///
/// `ws://<host>/msg` pushes a full metrics dump on connect, then deltas
/// (~250 ms) plus event/notify frames. Commands go over
/// `POST http://<host>/api/execute` with the module password as `apikey`. The
/// websocket needs it as `?apikey=` too: with a password set, the firmware
/// refuses the upgrade otherwise (`http.server ws.auth`, default on).
class DirectConnectionService {
  DirectConnectionService({
    Duration backgroundGrace = kDirectBackgroundGrace,
    Duration silenceTimeout = kDirectSilenceTimeout,
    Duration readyTimeout = const Duration(seconds: 6),
  })  : _backgroundGrace = backgroundGrace,
        _silenceTimeout = silenceTimeout,
        _readyTimeout = readyTimeout;

  static const String defaultHost = '192.168.4.1';

  /// Firmware limit for a shell command.
  static const int maxCommandLength = 2000;

  static const Duration _initialReconnectDelay = Duration(seconds: 2);
  static const Duration _maxReconnectDelay = Duration(seconds: 30);
  static const Duration _stableConnectionThreshold = Duration(seconds: 30);

  final Duration _backgroundGrace;
  final Duration _silenceTimeout;
  final Duration _readyTimeout;

  final ValueNotifier<OvmsMqttState> connectionStateNotifier =
      ValueNotifier(OvmsMqttState.disconnected);

  final StreamController<Map<String, dynamic>> _frameController =
      StreamController<Map<String, dynamic>>.broadcast();

  /// Decoded JSON frames from the websocket:
  /// `{"metrics": {...}}`, `{"event": "..."}`, `{"notify": {...}}`, ...
  Stream<Map<String, dynamic>> get frames => _frameController.stream;

  WebSocketChannel? _channel;
  // Cancelled in _closeChannel, through a local taken before the field is
  // cleared.
  // ignore: cancel_subscriptions
  StreamSubscription? _channelSubscription;
  String? _host;
  String? _apiKey;
  bool _manuallyDisconnected = true;
  bool _appInBackground = false;
  bool _disposed = false;
  Duration _reconnectDelay = _initialReconnectDelay;
  Timer? _reconnectTimer;
  Timer? _stableConnectionTimer;
  Timer? _backgroundTimer;
  Timer? _silenceTimer;

  /// Time since the current websocket last delivered a frame.
  final Stopwatch _sinceLastFrame = Stopwatch();

  /// Age and frame count of the current websocket, traced when it ends to tell
  /// a socket refused at once from one that ran for a while.
  final Stopwatch _socketOpened = Stopwatch();
  int _framesThisSocket = 0;

  /// Identifies the websocket attempt that owns the connection. Advanced by
  /// every open, disconnect, background close and dead link; every await and
  /// callback checks it, so a replaced attempt can no longer touch anything.
  int _generation = 0;

  String? get currentHost => _host;
  bool get isManuallyDisconnected => _manuallyDisconnected;
  bool get isConnected =>
      connectionStateNotifier.value == OvmsMqttState.connected;

  /// Maps a websocket metric name ("v.b.soc") onto the MQTT topic suffix
  /// used by the flat metrics map ("v/b/soc").
  static String metricNameToTopicSuffix(String name) =>
      name.replaceAll('.', '/');

  /// Renders a websocket JSON value the way the module publishes it over
  /// MQTT, so processMessage parses both transports identically.
  static String payloadStringOf(dynamic value) {
    if (value is List) return value.join(',');
    if (value is bool) return value ? 'yes' : 'no';
    return value?.toString() ?? '';
  }

  /// Probes `http://<host>/` (unauthenticated) and extracts the module id
  /// from `<title data-moduleid="...">`.
  static Future<DirectModuleProbeResult> probeModule(
    String host, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    try {
      final response = await http
          .get(Uri.parse('http://$host/'),
              headers: WifiConnectService.relayHeadersFor(host))
          .timeout(timeout);
      if (response.statusCode != 200) {
        return DirectModuleProbeResult(
          reachable: false,
          error: 'HTTP ${response.statusCode}',
        );
      }
      final match =
          RegExp(r'data-moduleid="([^"]*)"').firstMatch(response.body);
      final moduleId = match?.group(1);
      return DirectModuleProbeResult(
        reachable: true,
        moduleId: (moduleId == null || moduleId.isEmpty) ? null : moduleId,
      );
    } catch (e) {
      traceLog('DIRECT', 'probe of $host failed: ${transportErrorText(e)}');
      return DirectModuleProbeResult(reachable: false, error: e.toString());
    }
  }

  /// Opens the websocket to `ws://<host>/msg`; true once connected. The
  /// [apiKey] (module password) authorizes it and is kept for [executeCommand].
  Future<bool> connect({required String host, String? apiKey}) async {
    if (_disposed) return false;
    _host = host;
    _apiKey = apiKey;
    _manuallyDisconnected = false;
    _reconnectDelay = _initialReconnectDelay;
    return _openWebSocket();
  }

  /// Applies a changed module password. An open websocket stays (it was
  /// authorized on the upgrade); one that is down is retried at once instead of
  /// waiting out the backoff.
  void updateApiKey(String? apiKey) {
    if (apiKey == _apiKey) return;
    _apiKey = apiKey;
    if (!_disposed && !_manuallyDisconnected && _host != null &&
        connectionStateNotifier.value != OvmsMqttState.connected) {
      unawaited(_openWebSocket());
    }
  }

  /// The websocket URI, with the module password as `apikey` when one is set.
  /// Never log it: errors go through [transportErrorText].
  Uri _webSocketUri(String host) {
    final key = _apiKey;
    return Uri.parse('ws://$host/msg').replace(
        queryParameters:
            (key != null && key.isNotEmpty) ? {'apikey': key} : null);
  }

  Future<bool> _openWebSocket() async {
    if (_disposed || _manuallyDisconnected || _host == null) return false;
    _cancelReconnectTimer();
    // Past the background grace nothing would close a new websocket;
    // setAppInBackground(false) opens it on the way back.
    if (_appInBackground && !(_backgroundTimer?.isActive ?? false)) {
      connectionStateNotifier.value = OvmsMqttState.backgrounded;
      return false;
    }

    // Taken before the first await and checked after every one: connect(), a
    // reconnect timer and the return from background can overlap, and two open
    // sockets would deliver every frame twice and tear each other down.
    final generation = ++_generation;
    final host = _host!;
    _stopSilenceWatch();
    await _closeChannel();
    if (!_isCurrent(generation)) return false;

    connectionStateNotifier.value =
        connectionStateNotifier.value == OvmsMqttState.reconnecting
            ? OvmsMqttState.reconnecting
            : OvmsMqttState.connecting;

    WebSocketChannel? channel;
    final handshake = Stopwatch()..start();
    traceLog('DIRECT', 'opening websocket to $host (generation $generation, '
        'auth ${(_apiKey?.isNotEmpty ?? false) ? 'apikey' : 'none'})');
    try {
      // The upgrade request is the relay's first request head, so it carries
      // the secret when [host] is the loopback relay.
      channel = IOWebSocketChannel.connect(_webSocketUri(host),
          headers: WifiConnectService.relayHeadersFor(host));
      await channel.ready.timeout(_readyTimeout);
    } catch (e) {
      // A handshake that timed out may still complete later and leave an
      // unread socket open.
      if (channel != null) unawaited(_closeQuietly(channel));
      if (!_isCurrent(generation)) return false;
      // The handshake exception carries the URI, i.e. the apikey:
      traceLog('DIRECT', 'websocket to $host failed after '
          '${handshake.elapsedMilliseconds} ms: ${transportErrorText(e)}');
      _scheduleReconnect();
      return false;
    }
    if (!_isCurrent(generation)) {
      unawaited(_closeQuietly(channel));
      return false;
    }
    _channel = channel;
    _framesThisSocket = 0;
    _nonFiniteReported.clear();
    _socketOpened
      ..reset()
      ..start();
    final opened = channel;
    _channelSubscription = channel.stream.listen(
      (data) => _onFrame(generation, data),
      onDone: () {
        if (generation == _generation) {
          traceLog('DIRECT', 'websocket closed by the other side after '
              '${_socketOpened.elapsedMilliseconds} ms, $_framesThisSocket '
              'frames (code ${opened.closeCode}, '
              'reason "${opened.closeReason ?? ''}")');
        }
        _onSocketClosed(generation);
      },
      onError: (Object e) {
        if (generation == _generation) {
          traceLog('DIRECT', 'websocket error after '
              '${_socketOpened.elapsedMilliseconds} ms, $_framesThisSocket '
              'frames: ${transportErrorText(e)}');
        }
        _onSocketClosed(generation);
      },
      cancelOnError: true,
    );
    _startSilenceWatch(generation);
    connectionStateNotifier.value = OvmsMqttState.connected;
    _startStableConnectionTimer();
    traceLog('DIRECT', 'websocket to $host open after '
        '${handshake.elapsedMilliseconds} ms');
    return true;
  }

  bool _isCurrent(int generation) =>
      generation == _generation && !_disposed && !_manuallyDisconnected;

  void _onFrame(int generation, dynamic data) {
    if (generation != _generation) return;
    _framesThisSocket++;
    _sinceLastFrame
      ..reset()
      ..start();
    if (data is! String) return;
    final DirectFrame frame;
    try {
      frame = decodeFrame(data);
    } catch (e) {
      traceLog('DIRECT', 'dropping malformed frame (${data.length} chars): '
          '${e is FormatException ? e.message : e}');
      return;
    }
    final decoded = frame.json;
    if (decoded is! Map<String, dynamic>) return;
    if (frame.repaired) {
      // Named once per socket: the module repeats the value up to four times a
      // second.
      final names = nonFiniteMetricNames(decoded)
          .where(_nonFiniteReported.add)
          .toList();
      if (names.isNotEmpty) {
        traceLog('DIRECT', 'module sent non-numbers (nan/inf) in '
            '${names.join(', ')}; kept as text, as MQTT delivers them');
      }
    }
    _frameController.add(decoded);
  }

  /// Metrics already named in a trace for sending nan/inf on this socket.
  final Set<String> _nonFiniteReported = {};

  /// Matches a value the module renders for a float that is not a number.
  static final RegExp _nonFiniteValue =
      RegExp(r'^-?(nan|inf|infinity)$', caseSensitive: false);

  /// Decodes one websocket frame, repairing non-finite floats.
  ///
  /// The firmware (`OvmsMetricFloat::AsJSON`) writes NaN and infinity as bare
  /// `nan` / `inf`, which is invalid JSON and would lose the whole frame of
  /// some fifty metrics. Quoting them gives `processMessage` the same `nan` as
  /// MQTT.
  @visibleForTesting
  static DirectFrame decodeFrame(String data) {
    try {
      return DirectFrame(jsonDecode(data), repaired: false);
    } on FormatException {
      final repaired = _quoteNonFiniteTokens(data);
      if (identical(repaired, data)) rethrow;
      return DirectFrame(jsonDecode(repaired), repaired: true);
    }
  }

  /// The metrics of a decoded frame whose value is, or holds, a non-number.
  @visibleForTesting
  static List<String> nonFiniteMetricNames(Map<String, dynamic> frame) {
    final metrics = frame['metrics'];
    if (metrics is! Map) return const [];
    bool bad(dynamic v) => v is String && _nonFiniteValue.hasMatch(v);
    return [
      for (final MapEntry(:key, :value) in metrics.entries)
        if (bad(value) || (value is List && value.any(bad))) key.toString(),
    ];
  }

  /// [data] with every bare `nan`, `inf` or `infinity` (any case, optionally
  /// negative) outside a JSON string quoted; unchanged when there is none.
  static String _quoteNonFiniteTokens(String data) {
    final out = StringBuffer();
    var inString = false;
    var escaped = false;
    var changed = false;
    var i = 0;
    while (i < data.length) {
      final c = data[i];
      if (inString) {
        out.write(c);
        if (escaped) {
          escaped = false;
        } else if (c == r'\') {
          escaped = true;
        } else if (c == '"') {
          inString = false;
        }
        i++;
        continue;
      }
      if (c == '"') {
        inString = true;
        out.write(c);
        i++;
        continue;
      }
      if (c == '-' || c == 'n' || c == 'N' || c == 'i' || c == 'I') {
        var end = i + (c == '-' ? 1 : 0);
        while (end < data.length && _isLetter(data.codeUnitAt(end))) {
          end++;
        }
        final token = data.substring(i, end);
        if (_nonFiniteValue.hasMatch(token)) {
          out
            ..write('"')
            ..write(token)
            ..write('"');
          changed = true;
          i = end;
          continue;
        }
      }
      out.write(c);
      i++;
    }
    return changed ? out.toString() : data;
  }

  static bool _isLetter(int unit) =>
      (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);

  void _onSocketClosed(int generation) {
    if (generation != _generation) return;
    _traceRelayState();
    _stableConnectionTimer?.cancel();
    _stopSilenceWatch();
    if (_disposed || _manuallyDisconnected) return;
    _scheduleReconnect();
  }

  /// Traces the Android relay's state (network, addresses, last upstream error)
  /// next to a close, which the AP network under it may have caused.
  void _traceRelayState() {
    final host = _host;
    if (!traceEnabled || host == null ||
        WifiConnectService.relayHeadersFor(host).isEmpty) {
      return;
    }
    unawaited(WifiConnectService.relayDiagnostics().then((diagnostics) {
      if (diagnostics != null) traceLog('DIRECT', 'relay: $diagnostics');
    }));
  }

  /// Polls for [kDirectSilenceTimeout] several times per window instead of
  /// re-arming a timer on each of the four frames a second.
  void _startSilenceWatch(int generation) {
    _silenceTimer?.cancel();
    _sinceLastFrame
      ..reset()
      ..start();
    _silenceTimer = Timer.periodic(_silenceTimeout ~/ 4, (_) {
      _checkSilence(generation);
    });
  }

  void _stopSilenceWatch() {
    _silenceTimer?.cancel();
    _silenceTimer = null;
  }

  /// Replaces a websocket that has been quiet for longer than
  /// [_silenceTimeout].
  void _checkSilence(int generation) {
    if (generation != _generation || _channel == null) return;
    if (_sinceLastFrame.elapsed <= _silenceTimeout) return;
    traceLog('DIRECT', 'no frame from $_host for '
        '${_sinceLastFrame.elapsed.inSeconds}s after $_framesThisSocket '
        'frames — taking the link for dead');
    // Retires the socket first, so its own late close does not schedule a
    // second reconnect.
    _traceRelayState();
    _generation++;
    _stopSilenceWatch();
    _stableConnectionTimer?.cancel();
    unawaited(_closeChannel());
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _manuallyDisconnected) return;
    connectionStateNotifier.value = OvmsMqttState.reconnecting;
    if (_appInBackground) {
      traceLog('DIRECT', 'reconnect deferred until the app is back');
      return; // resumed via setAppInBackground(false)
    }
    _cancelReconnectTimer();
    traceLog('DIRECT', 'reconnecting in ${_reconnectDelay.inSeconds} s');
    _reconnectTimer = Timer(_reconnectDelay, () {
      _reconnectDelay = _reconnectDelay * 2 > _maxReconnectDelay
          ? _maxReconnectDelay
          : _reconnectDelay * 2;
      _openWebSocket();
    });
  }

  void _startStableConnectionTimer() {
    _stableConnectionTimer?.cancel();
    _stableConnectionTimer = Timer(_stableConnectionThreshold, () {
      _reconnectDelay = _initialReconnectDelay;
    });
  }

  void _cancelReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// Closes the websocket after [kDirectBackgroundGrace] in the background
  /// (state [OvmsMqttState.backgrounded]) and reopens it on return.
  ///
  /// Must be told every change, even while not in use: the flag outlives a
  /// [disconnect], and a missed return would refuse the next [connect].
  void setAppInBackground(bool inBackground) {
    if (inBackground) {
      // The platform reports several steps (hidden, then paused); the grace
      // runs from the first.
      if (_appInBackground) return;
      _appInBackground = true;
      // A pending reconnect would open a websocket only for the grace to close
      // it.
      _cancelReconnectTimer();
      _backgroundTimer?.cancel();
      _backgroundTimer = null;
      // Not in use: nothing to close, and an inert service runs no timers.
      if (_manuallyDisconnected || _disposed) return;
      _backgroundTimer = Timer(_backgroundGrace, _closeForBackground);
      return;
    }
    _appInBackground = false;
    _backgroundTimer?.cancel();
    _backgroundTimer = null;
    if (_manuallyDisconnected || _disposed) return;
    if (connectionStateNotifier.value == OvmsMqttState.connected) {
      // Timers do not run while the app is suspended: check now for a link that
      // died meanwhile.
      _checkSilence(_generation);
      return;
    }
    _reconnectDelay = _initialReconnectDelay;
    _openWebSocket();
  }

  void _closeForBackground() {
    if (!_appInBackground || _disposed || _manuallyDisconnected) return;
    traceLog('DIRECT', 'closing the websocket after the background grace');
    _generation++;
    _cancelReconnectTimer();
    _stopSilenceWatch();
    _stableConnectionTimer?.cancel();
    unawaited(_closeChannel());
    connectionStateNotifier.value = OvmsMqttState.backgrounded;
  }

  void disconnect() {
    if (!_manuallyDisconnected) traceLog('DIRECT', 'disconnect requested');
    _manuallyDisconnected = true;
    _generation++;
    _cancelReconnectTimer();
    _backgroundTimer?.cancel();
    _backgroundTimer = null;
    _stopSilenceWatch();
    _stableConnectionTimer?.cancel();
    unawaited(_closeChannel());
    connectionStateNotifier.value = OvmsMqttState.disconnected;
  }

  /// Closes the websocket in use. Both fields are cleared before the first
  /// await, so a newer websocket assigned meanwhile is never the one closed.
  Future<void> _closeChannel() async {
    final subscription = _channelSubscription;
    final channel = _channel;
    _channelSubscription = null;
    _channel = null;
    await subscription?.cancel();
    if (channel != null) await _closeQuietly(channel);
  }

  Future<void> _closeQuietly(WebSocketChannel channel) async {
    try {
      await channel.sink.close();
    } catch (e) {
      // Closing a broken socket throws; the channel is dropped either way.
      appLog('DirectConnectionService: Closing channel threw: $e');
    }
  }

  /// Executes a shell command via `POST /api/execute` and returns the
  /// plain-text output. The apikey is omitted when no password is set (no auth
  /// required).
  Future<String> executeCommand(
    String command, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final host = _host ?? defaultHost;
    if (command.length > maxCommandLength) {
      throw DirectCommandException(
          'Command too long (max $maxCommandLength characters)');
    }
    final body = <String, String>{
      'command': command,
      'output': 'text',
      if (_apiKey != null && _apiKey!.isNotEmpty) 'apikey': _apiKey!,
    };
    // `Future.timeout` alone would leave the socket open until the OS gives up,
    // so the request is aborted.
    final abort = Completer<void>();
    final request = http.AbortableRequest(
        'POST', Uri.parse('http://$host/api/execute'),
        abortTrigger: abort.future)
      ..headers.addAll(WifiConnectService.relayHeadersFor(host))
      ..bodyFields = body;
    Future<http.Response> exchange() async =>
        http.Response.fromStream(await request.send());
    try {
      final http.Response response;
      try {
        response = await exchange().timeout(timeout);
      } on TimeoutException {
        if (!abort.isCompleted) abort.complete();
        rethrow;
      }
      if (response.statusCode == 403) {
        // The firmware answers a wrong apikey with "ERROR: Unauthorized" but a
        // missing one with an HTML login form; the message must tell them
        // apart.
        final body = utf8.decode(response.bodyBytes, allowMalformed: true);
        final wrongKey = body.contains('Unauthorized');
        throw DirectCommandException(
          wrongKey
              ? 'Unauthorized (wrong module password / API key)'
              : 'Unauthorized (no API key sent — set the module password in the vehicle settings)',
          unauthorized: true,
        );
      }
      if (response.statusCode != 200) {
        throw DirectCommandException(
            'Command failed (HTTP ${response.statusCode})');
      }
      final text = utf8.decode(response.bodyBytes, allowMalformed: true);
      // With no apikey sent, the firmware may serve its HTML login form with
      // HTTP 200; that is not command output.
      if (text.contains('<form') && text.contains('/login')) {
        throw DirectCommandException(
          'Unauthorized (no API key sent — set the module password in the vehicle settings)',
          unauthorized: true,
        );
      }
      return text;
    } on DirectCommandException {
      rethrow;
    } catch (e) {
      appLog('DirectConnectionService: executeCommand failed: $e');
      // `package:http` wraps every socket-level failure in a ClientException;
      // the timeout is `Future.timeout`'s own.
      throw DirectCommandException(e.toString(),
          linkFailed: e is TimeoutException || e is http.ClientException);
    }
  }

  void dispose() {
    _disposed = true;
    disconnect();
    _frameController.close();
    connectionStateNotifier.dispose();
  }
}
