import 'dart:math';

/// When the next reconnect attempt is due, as arithmetic without clock,
/// randomness or socket:
///
///  * Grow exponentially but never give up, or the app stays in `error` after
///    an overnight Doze cycle.
///  * Back off hard when the broker accepts and immediately kicks us: faster
///    reconnects make a session-takeover loop worse.
///  * Without network per the OS, keep retrying, only slower: the connectivity
///    event may never arrive (Android reports lost WiFi while cellular is up).
class ReconnectPolicy {
  const ReconnectPolicy({
    this.initialDelayMs = 500,
    this.maxDelayMs = 60000,
    this.maxBackoffExponent = 12,
    this.rapidDisconnectFloorMs = 30000,
    this.rapidDisconnectFloorAfter = 3,
    this.noConnectivityFloorMs = 20000,
    this.jitterFraction = 0.25,
  });

  final int initialDelayMs;
  final int maxDelayMs;

  /// Caps the exponent, not the attempt count: [maxDelayMs] is reached long
  /// before, and an unbounded exponent would overflow the double in a long
  /// outage.
  final int maxBackoffExponent;

  final int rapidDisconnectFloorMs;
  final int rapidDisconnectFloorAfter;
  final int noConnectivityFloorMs;

  /// Jitter is 0…[jitterFraction] of the base delay, so clients that lost the
  /// same broker do not return in lockstep.
  final double jitterFraction;

  /// The delay before attempt number [attempts] + 1, before jitter.
  ///
  /// [consecutiveRapidDisconnects] counts connections dropped before they were
  /// considered stable. [hasConnectivity] is the OS's report, which can be
  /// wrong, so it sets a floor and never stops the retries.
  int baseDelayMs({
    required int attempts,
    int consecutiveRapidDisconnects = 0,
    bool hasConnectivity = true,
  }) {
    var delay = min(
      maxDelayMs,
      (initialDelayMs * pow(1.5, min(attempts, maxBackoffExponent))).toInt(),
    );
    if (consecutiveRapidDisconnects >= rapidDisconnectFloorAfter) {
      delay = max(delay, rapidDisconnectFloorMs);
    }
    if (!hasConnectivity) {
      delay = max(delay, noConnectivityFloorMs);
    }
    return delay;
  }

  /// The jitter to add on top of [baseDelayMs], drawn from [random].
  int jitterMs(int baseDelayMs, Random random) =>
      random.nextInt((baseDelayMs * jitterFraction).toInt() + 1);
}

/// Whether a timer due after [expectedDelayMs] that ran after
/// [actualElapsedMs] proves the process was suspended (Doze, iOS suspend).
///
/// Used instead of an `isInBackground` flag: a headless engine gets no
/// lifecycle callbacks, believes it is in the foreground and would drain the
/// battery reconnecting.
bool timersWereSuspended({
  required int expectedDelayMs,
  required int actualElapsedMs,
  int thresholdMs = 60000,
}) =>
    actualElapsedMs - expectedDelayMs > thresholdMs;
