/// MQTT connection state machine: only valid transitions, to prevent races
/// between connection lifecycle events.
library;

/// States of a module connection, used by all three transports. Named to avoid
/// a conflict with mqtt5_client's `MqttConnectionState`.
enum OvmsMqttState {
  /// Initial state or after intentional disconnect.
  disconnected,

  connecting,

  /// Connected and subscribed.
  connected,

  /// Connection lost, attempting to reconnect.
  reconnecting,

  /// Changing vehicle subscriptions without disconnecting.
  switchingVehicle,

  /// App is in background, connection may be paused.
  backgrounded,

  /// Unrecoverable error.
  error,
}

/// Classifies the last connection failure. The UI maps it to a localized text;
/// the service's English message is for the log only.
enum MqttErrorKind {
  /// Handshake did not complete within the connection timeout.
  timeout,

  /// Broker answered but refused the connection (reason code in the detail).
  rejected,

  /// TLS handshake failed once; may still be transient.
  tls,

  /// TLS handshake failed repeatedly: port / TLS settings are wrong.
  tlsConfiguration,

  /// Socket-level failure (DNS, unreachable host, connection reset).
  network,

  unknown,
}

/// Events that trigger state transitions.
enum MqttConnectionEvent {
  /// User initiated connect.
  connect,

  connectionSuccess,

  /// Connect attempt failed.
  connectionFailed,

  /// Connection lost unexpectedly.
  connectionLost,

  /// User initiated disconnect.
  disconnect,

  /// Reconnection attempt started.
  reconnectAttempt,

  /// User requested vehicle switch.
  switchVehicle,

  switchComplete,

  enterBackground,

  enterForeground,

  fatalError,

  /// Error cleared, ready to retry.
  clearError,
}

/// Manages the MQTT connection state with valid transitions only.
class OvmsMqttStateMachine {
  OvmsMqttState _state = OvmsMqttState.disconnected;
  String? _errorMessage;
  int _reconnectAttempts = 0;
  DateTime? _lastStateChange;

  OvmsMqttState get state => _state;

  String? get errorMessage => _errorMessage;

  /// Reconnection attempts since the last stable connection.
  int get reconnectAttempts => _reconnectAttempts;

  Duration? get timeSinceLastChange =>
      _lastStateChange != null ? DateTime.now().difference(_lastStateChange!) : null;

  bool get isConnecting =>
      _state == OvmsMqttState.connecting ||
      _state == OvmsMqttState.reconnecting;

  bool get isConnected =>
      _state == OvmsMqttState.connected ||
      _state == OvmsMqttState.switchingVehicle;

  bool get isOperational =>
      _state == OvmsMqttState.connected ||
      _state == OvmsMqttState.backgrounded;

  bool get shouldReconnect =>
      _state == OvmsMqttState.reconnecting ||
      (_state == OvmsMqttState.disconnected && _reconnectAttempts > 0);

  /// Applies [event]; returns false if the transition is invalid.
  bool processEvent(MqttConnectionEvent event) {
    final newState = _getNextState(event);
    if (newState == null) {
      return false;
    }

    _state = newState;
    _lastStateChange = DateTime.now();

    switch (event) {
      case MqttConnectionEvent.connectionSuccess:
        // _reconnectAttempts is NOT reset here: MqttService does it after 15 s
        // of stable connection, or rapid connect/disconnect loops would stay at
        // the minimum backoff forever.
        _errorMessage = null;
        break;
      case MqttConnectionEvent.reconnectAttempt:
        _reconnectAttempts++;
        break;
      case MqttConnectionEvent.disconnect:
        _reconnectAttempts = 0;
        _errorMessage = null;
        break;
      case MqttConnectionEvent.fatalError:
        // The error message is set separately via setError().
        break;
      case MqttConnectionEvent.clearError:
        _errorMessage = null;
        _reconnectAttempts = 0;
        break;
      default:
        break;
    }

    return true;
  }

  void setError(String message) {
    _errorMessage = message;
  }

  /// Back to the initial state, reconnect counter included.
  void reset() {
    _state = OvmsMqttState.disconnected;
    _errorMessage = null;
    _reconnectAttempts = 0;
    _lastStateChange = null;
  }

  /// Resets only the attempt counter (called by the stable-connection timer).
  void resetReconnectAttempts() {
    _reconnectAttempts = 0;
  }

  /// The next state for [event], or null if the transition is invalid.
  OvmsMqttState? _getNextState(MqttConnectionEvent event) {
    switch (_state) {
      case OvmsMqttState.disconnected:
        switch (event) {
          case MqttConnectionEvent.connect:
            return OvmsMqttState.connecting;
          case MqttConnectionEvent.reconnectAttempt:
            return OvmsMqttState.reconnecting;
          case MqttConnectionEvent.fatalError:
            return OvmsMqttState.error;
          default:
            return null;
        }

      case OvmsMqttState.connecting:
        switch (event) {
          case MqttConnectionEvent.connectionSuccess:
            return OvmsMqttState.connected;
          case MqttConnectionEvent.connectionFailed:
            return OvmsMqttState.disconnected;
          case MqttConnectionEvent.disconnect:
            return OvmsMqttState.disconnected;
          case MqttConnectionEvent.fatalError:
            return OvmsMqttState.error;
          default:
            return null;
        }

      case OvmsMqttState.connected:
        switch (event) {
          case MqttConnectionEvent.connectionLost:
            return OvmsMqttState.reconnecting;
          case MqttConnectionEvent.disconnect:
            return OvmsMqttState.disconnected;
          case MqttConnectionEvent.switchVehicle:
            return OvmsMqttState.switchingVehicle;
          case MqttConnectionEvent.enterBackground:
            return OvmsMqttState.backgrounded;
          case MqttConnectionEvent.fatalError:
            return OvmsMqttState.error;
          default:
            return null;
        }

      case OvmsMqttState.reconnecting:
        switch (event) {
          case MqttConnectionEvent.connect:
            return OvmsMqttState.connecting; // Allow connect during reconnection
          case MqttConnectionEvent.connectionSuccess:
            return OvmsMqttState.connected;
          case MqttConnectionEvent.connectionFailed:
            return OvmsMqttState.disconnected;
          case MqttConnectionEvent.reconnectAttempt:
            return OvmsMqttState.reconnecting; // Stay in reconnecting
          case MqttConnectionEvent.disconnect:
            return OvmsMqttState.disconnected;
          case MqttConnectionEvent.fatalError:
            return OvmsMqttState.error;
          default:
            return null;
        }

      case OvmsMqttState.switchingVehicle:
        switch (event) {
          case MqttConnectionEvent.switchComplete:
            return OvmsMqttState.connected;
          case MqttConnectionEvent.connectionLost:
            return OvmsMqttState.reconnecting;
          case MqttConnectionEvent.disconnect:
            return OvmsMqttState.disconnected;
          case MqttConnectionEvent.fatalError:
            return OvmsMqttState.error;
          default:
            return null;
        }

      case OvmsMqttState.backgrounded:
        switch (event) {
          case MqttConnectionEvent.enterForeground:
            return OvmsMqttState.connected;
          case MqttConnectionEvent.connectionLost:
            return OvmsMqttState.reconnecting;
          case MqttConnectionEvent.disconnect:
            return OvmsMqttState.disconnected;
          case MqttConnectionEvent.fatalError:
            return OvmsMqttState.error;
          default:
            return null;
        }

      case OvmsMqttState.error:
        switch (event) {
          case MqttConnectionEvent.connect:
            return OvmsMqttState.connecting; // Allow retry from error state
          case MqttConnectionEvent.clearError:
            return OvmsMqttState.disconnected;
          case MqttConnectionEvent.disconnect:
            return OvmsMqttState.disconnected;
          default:
            return null;
        }
    }
  }

  @override
  String toString() {
    return 'OvmsMqttStateMachine(state: $_state, reconnectAttempts: $_reconnectAttempts, error: $_errorMessage)';
  }
}
