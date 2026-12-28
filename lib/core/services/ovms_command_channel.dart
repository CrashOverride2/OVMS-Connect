import 'dart:async';
import 'dart:math';

import 'package:ovms_connect/core/services/v2/ovms_v2_command_queue.dart'
    show kV2CommandTimeout, kV2MaxQueueWait, v2RequestLifetime;
import 'package:ovms_connect/core/utils/app_log.dart';

/// Sends one command to the module and returns the request id its reply will
/// carry, or null when it could not be sent. Matches
/// `OvmsDataProvider.sendCommand` and `ConfigProviderHost.sendCommand`.
///
/// [timeout] is how long the sender keeps the request open (null: its
/// default). A later reply is dropped, so a slow command (`ota status`,
/// `wifi scan`) must pass it here too. V2 may keep it open longer: at least
/// [kV2CommandTimeout] once sent, after up to [kV2MaxQueueWait] behind a
/// command with the same number.
///
/// The sender ends every accepted request with an event under its id: the
/// reply, or a made-up one ([kSyntheticReplyKey]) when its window closes.
typedef CommandSender = Future<String?> Function(String command,
    {String? customRequestId, Duration? timeout});

/// Set by a sender on a console event it made up itself: a timeout, a dropped
/// direct link, a command abandoned by the V2 queue.
///
/// Such text appears in the console in place of the reply but is no reply;
/// without the mark a timeout text without `Error:` would read as success.
/// [OvmsCommandChannel] resolves it as "no reply", whichever of the provider's
/// window and the channel's timer ends first.
const String kSyntheticReplyKey = 'synthetic';

/// The [kSyntheticReplyKey] value for a command that was accepted but never
/// reached the module (V2 drops queued commands when the connection goes).
/// Any other value leaves open whether the module ran it.
const String kSyntheticUnsent = 'unsent';

/// Whether [reply] is the module declining to run the command at all.
///
/// The firmware's V3 server runs two remote commands at a time
/// (`OVMSSERVERV3_MAX_COMMAND_TASKS`) and answers a third at once with this
/// line. It starts with `Error`, so a refused `config list` would read as a
/// parameter without instances; [OvmsCommandChannel.send] retries instead.
///
/// The V2 server words it differently, and the queue prefixes `ERROR: `.
bool isModuleBusyReply(String reply) => _busyReply.hasMatch(reply);

final RegExp _busyReply = RegExp(
    r'^\s*error:\s*(failed:\s*)?too many commands running',
    caseSensitive: false);

/// What the direct link and V2 deliver for a command that succeeded without
/// output; MQTT delivers the empty text.
const String kEmptyReplyText = '--- OK ---';

/// Correlates a single OVMS command with its reply.
///
/// Sends, then listens on the shared broadcast stream for the matching
/// `requestId` until a timeout. Whichever path completes first cancels both
/// subscription and timer; the response stream closing (provider disposed)
/// ends the wait too.
class OvmsCommandChannel {
  /// The provider's broadcast stream of `{requestId, command, response}` maps.
  final Stream<Map<String, String>> responses;

  final CommandSender _send;
  final String? Function()? _activeVehicleId;
  final bool _bound;
  final String _logLabel;

  /// The car a bound channel sends to, once there has been one.
  String? _boundVehicleId;

  /// [activeVehicleId] names the car a command sent now would reach (the
  /// provider sends to the active one). With it, a command is never repeated
  /// to another car than the one it was first sent to.
  ///
  /// [bound] ties the channel for life to the car active when it was made: a
  /// module page must not send to another car than it was read from. Such a
  /// command resolves as null, unsent.
  OvmsCommandChannel({
    required this.responses,
    required CommandSender send,
    String? Function()? activeVehicleId,
    bool bound = false,
    String logLabel = 'OvmsCommandChannel',
  })  : _send = send,
        _activeVehicleId = activeVehicleId,
        _bound = bound,
        _boundVehicleId = bound ? activeVehicleId?.call() : null,
        _logLabel = logLabel;

  /// Sends [command] and resolves with the module's reply text.
  ///
  /// Null when it could not be sent, no reply arrived within [timeout], or the
  /// sender made one up ([kSyntheticReplyKey]); [sendTracked] tells "not sent"
  /// apart.
  ///
  /// A command the module was too busy to run ([isModuleBusyReply]) is sent
  /// again after growing pauses while [timeout] lasts, each repeat with only
  /// the remaining time; still refused then, it resolves as null.
  Future<String?> send(
    String command, {
    Duration timeout = const Duration(seconds: 15),
    String? customRequestId,
  }) async =>
      (await sendTracked(command,
              timeout: timeout, customRequestId: customRequestId))
          .reply;

  /// [send], also saying whether the module was given the command. Needed for
  /// `module reset`, where silence is the expected answer.
  Future<({bool sent, String? reply})> sendTracked(
    String command, {
    Duration timeout = const Duration(seconds: 15),
    String? customRequestId,
  }) async {
    // Counts the pauses, not a clock: a refusal comes back at once.
    var waited = Duration.zero;
    final target = _bound
        ? (_boundVehicleId ??= _activeVehicleId?.call())
        : _activeVehicleId?.call();
    for (var attempt = 0;; attempt++) {
      final left = timeout - waited;
      // Read in the same step as the sender reads it, so nothing can change in
      // between.
      final activeVehicleId = _activeVehicleId;
      if (activeVehicleId != null && activeVehicleId() != target) {
        appLog('$_logLabel: another vehicle is active now, not sending '
            '"${redactShellCommand(command)}"');
        return (sent: false, reply: null);
      }
      final requestId =
          await _send(command, customRequestId: customRequestId, timeout: left);
      if (requestId == null) {
        appLog('$_logLabel: could not send command '
            '"${redactShellCommand(command)}"');
        return (sent: false, reply: null);
      }
      final (:sent, :reply) =
          await _awaitEnd(requestId, timeout: left, command: command);
      if (!sent) return (sent: false, reply: null);
      if (reply == null || !isModuleBusyReply(reply)) {
        return (sent: true, reply: reply);
      }
      // Refused means not run, so repeating is safe. The random part keeps
      // commands refused together from coming back together.
      final wait = busyRetryDelay * (attempt + 1) +
          busyRetryDelay * _retryJitter.nextDouble();
      if (waited + wait >= timeout) {
        appLog('$_logLabel: module still busy, giving up on '
            '"${redactShellCommand(command)}"');
        return (sent: false, reply: null);
      }
      waited += wait;
      await Future<void>.delayed(wait);
    }
  }

  /// First wait before repeating a command the module was too busy to run
  /// ([isModuleBusyReply]); each further one is this much longer, each plus up
  /// to this much at random.
  static const Duration busyRetryDelay = Duration(milliseconds: 300);

  static final Random _retryJitter = Random();

  /// Waits for the reply carrying [requestId], or null if the sender ends the
  /// request without one ([kSyntheticReplyKey]) or none arrives. [command]
  /// only labels the timeout log line.
  ///
  /// [timeout] is the window the request was sent with. The channel's own
  /// timer fires only after [v2RequestLifetime] of it: V2 may queue a request
  /// and keeps it open for at least [kV2CommandTimeout] (the server takes up
  /// to 20 s), so giving up earlier would report an applied `config set` as
  /// failed. Elsewhere the sender's own end arrives at [timeout] first.
  Future<String?> awaitResponse(
    String requestId, {
    Duration timeout = const Duration(seconds: 15),
    String? command,
  }) async =>
      (await _awaitEnd(requestId, timeout: timeout, command: command)).reply;

  Future<({bool sent, String? reply})> _awaitEnd(
    String requestId, {
    required Duration timeout,
    String? command,
  }) {
    final completer = Completer<({bool sent, String? reply})>();
    StreamSubscription<Map<String, String>>? subscription;
    Timer? timer;

    // The single exit. Both fields are nullable, not `late`: the listener
    // closure is built before `timer` is assigned.
    void finish(String? response, {bool sent = true}) {
      if (completer.isCompleted) return;
      timer?.cancel();
      subscription?.cancel();
      completer.complete((sent: sent, reply: response));
    }

    subscription = responses.listen(
      (event) {
        if (event['requestId'] != requestId) return;
        if (event[kSyntheticReplyKey] != null) {
          appLog('$_logLabel: no reply to "${_label(command, requestId)}" '
              '(${event[kSyntheticReplyKey]})');
          finish(null, sent: event[kSyntheticReplyKey] != kSyntheticUnsent);
          return;
        }
        finish(event['response'] ?? '');
      },
      onDone: () => finish(null),
      onError: (Object e) {
        appLog('$_logLabel: response stream failed for '
            '"${_label(command, requestId)}": $e');
        finish(null);
      },
    );

    final backstop = v2RequestLifetime(timeout);
    timer = Timer(backstop, () {
      appLog('$_logLabel: no reply to "${_label(command, requestId)}" within '
          '${backstop.inSeconds}s');
      finish(null);
    });

    return completer.future;
  }

  /// The command, redacted, or the request id when no command was given.
  static String _label(String? command, String requestId) =>
      command == null ? requestId : redactShellCommand(command);
}
