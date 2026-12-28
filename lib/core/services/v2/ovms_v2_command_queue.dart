import 'dart:async';

import 'ovms_v2_codec.dart';

/// Sends commands over the V2 protocol and matches the answers.
///
/// A command is `C<number>[,args]`, its answer `c<number>,<result>[,data]`; the
/// number is the only link between them. Hence:
///
/// * Only one command per number may be in flight. The server silently drops a
///   second one, so it is queued here.
/// * Answers are broadcast to every connected app, so one that nobody waits for
///   is no error.
/// * The server gives up after 20 s. Our timeout must be longer, or a slow
///   command fails here while succeeding there.
///
/// Free-text commands (`charge start`) are translated by [v2CommandFor]; the
/// rest travels as `7,<text>`.

/// The commands that answer with a series of lines: one
/// `MP-0 c<n>,0,<index>,32,<value>` per slot of a fixed 32-slot table
/// (`ovms_server_v2.cpp:460` and `:496`).
const Set<int> kV2MultiLineCommands = <int>{1, 3};

/// Minimum time a command is waited for, even if the caller asks for less.
///
/// Above the server's own 20 s, so that its failure is reported rather than
/// pre-empted. Counted from the dispatch, as the server's 20 s are.
const Duration kV2CommandTimeout = Duration(seconds: 30);

/// How long a command may be held back behind another with the same number
/// before it is given up unsent.
///
/// Separate from [kV2CommandTimeout], which a held command still gets in full
/// once sent (all module configuration pages share command 7). Bounded, so a
/// command whose caller has given up is never sent; it is reported as
/// [kV2NotSent].
const Duration kV2MaxQueueWait = Duration(seconds: 60);

/// The longest a V2 request with [window] can stay open: queue wait plus reply
/// window. A waiter must not give up earlier, or it abandons a command the
/// module may still run.
Duration v2RequestLifetime(Duration window) =>
    (window > kV2CommandTimeout ? window : kV2CommandTimeout) +
    kV2MaxQueueWait;

/// Texts the queue returns when the module gave no answer. They show in the
/// console like a reply, but [isV2SyntheticReply] lets the provider treat them
/// as *no* reply. A partial series is not one of them: its slots are real.
const String kV2NoResponse = 'ERROR: no response from vehicle';
const String kV2NotSent =
    'ERROR: not sent — an earlier command of the same kind is still waiting '
    'for its answer';

/// The connection ended while the command was still held back.
const String kV2AbortedUnsent =
    'ERROR: not sent — the connection ended while it was waiting';
const String kV2AbortConnectionClosed = 'ERROR: connection closed';
const String kV2AbortConnectionLost = 'ERROR: connection lost';
const String kV2AbortSuspended = 'ERROR: app suspended';
const String kV2AbortDisconnected = 'ERROR: disconnected';
const String kV2NotConnected = 'Error: Not connected.';

bool isV2SyntheticReply(String text) => const {
      kV2NoResponse,
      kV2NotSent,
      kV2AbortedUnsent,
      kV2AbortConnectionClosed,
      kV2AbortConnectionLost,
      kV2AbortSuspended,
      kV2AbortDisconnected,
      kV2NotConnected,
    }.contains(text);

/// The subset of [isV2SyntheticReply] where the module never got the command.
/// For `module reset`, whose expected answer is silence, that tells done from
/// not done.
bool isV2UnsentReply(String text) =>
    const {kV2NotSent, kV2AbortedUnsent, kV2NotConnected}.contains(text);

/// The commands whose argument the module reads as raw text (`sep+1`), not with
/// `atoi`: all four take the vehicle PIN.
///
/// They are guarded by `if (vehicle && sep)` (`ovms_server_v2.cpp:642-680`): a
/// `C20` without PIN is answered `c20,1` and does nothing.
///
/// Longest verb first, as the map is matched by prefix in insertion order:
/// otherwise `valet off 1234` becomes `21,off 1234`, i.e. valet mode *on*.
const Map<String, String> _v2PinCommands = <String, String>{
  'valet off': '23',
  'valet on': '21',
  'unvalet': '23',
  'unlock': '22',
  'valet': '21',
  'lock': '20',
};

/// The module's charge-mode keys (`chargemode_key`, `main/ovms_utils.cpp`).
/// Command 10 reads its argument with `atoi`, so it needs the number. The gap
/// at 2 is in the firmware.
const Map<String, String> _v2ChargeModes = <String, String>{
  'standard': '0',
  'storage': '1',
  'range': '3',
  'performance': '4',
};

/// The numeric command for a piece of free text, or `null` when it must travel
/// through command 7.
///
/// Numeric is preferred: command 7 needs the shell of OVMS v3 hardware, and
/// since commands are queued by number, it would serialise every button in the
/// app.
///
/// The verb is matched case-insensitively, but an argument is taken as typed: a
/// PIN may contain letters.
String? v2CommandFor(String freeText) {
  final normalised = freeText.trim().replaceAll(RegExp(r'\s+'), ' ');
  final lower = normalised.toLowerCase();
  switch (lower) {
    case 'charge start':
      return '11';
    case 'charge stop':
      return '12';
    case 'wakeup':
      return '18';
    case 'charge cooldown':
    case 'cooldown':
      return '25';
  }

  // `lock 1234` -> `20,1234`. The bare verb is not mapped: the module refuses
  // it without a PIN, and the shell at least says why.
  for (final entry in _v2PinCommands.entries) {
    if (lower.startsWith('${entry.key} ')) {
      return '${entry.value},${normalised.substring(entry.key.length + 1)}';
    }
  }

  // `homelink 1` -> `24,0`: the shell counts buttons 1..3 and subtracts one
  // (`vehicle_shell.cpp:122-142`), command 24 passes `atoi` straight to the
  // 0-based function (`ovms_server_v2.cpp:687`).
  //
  // Out of range is left to the shell, which answers with the valid range.
  final homelink = RegExp(r'^homelink ([123])$').firstMatch(lower);
  if (homelink != null) return '24,${int.parse(homelink.group(1)!) - 1}';

  // `climatecontrol on` -> `26,1`.
  final climate = RegExp(r'^climatecontrol (on|off)$').firstMatch(lower);
  if (climate != null) return '26,${climate.group(1) == 'on' ? 1 : 0}';

  // `charge mode range` -> `10,3`.
  final chargeMode = RegExp(r'^charge mode (\w+)$').firstMatch(lower);
  if (chargeMode != null) {
    final key = _v2ChargeModes[chargeMode.group(1)];
    // An unknown name is left to the shell: `atoi` would read it as 0 and set
    // Standard.
    if (key != null) return '10,$key';
  }

  // `charge current 16` -> `15,16` (amps).
  final chargeCurrent = RegExp(r'^charge current (\d+)$').firstMatch(lower);
  if (chargeCurrent != null) return '15,${chargeCurrent.group(1)}';

  return null;
}

/// Renders [freeText] as the payload of an `MP-0 C…` message. Text without a
/// numeric equivalent becomes `7,<text>`, the module's shell passthrough.
String v2CommandPayload(String freeText) =>
    v2CommandFor(freeText) ?? '7,${freeText.trim()}';

/// The command number a payload will be answered under.
int? v2CommandNumber(String payload) =>
    int.tryParse(payload.split(',').first.trim());

/// What a command's `<result>` field means (`messages.rst`). The module sends
/// 0, 1 and 2; 3 comes from servers.
String describeV2Result(int code) {
  switch (code) {
    case 0:
      return 'OK';
    case 1:
      return 'Failed';
    case 2:
      return 'Unsupported';
    case 3:
      return 'Not implemented';
    default:
      return 'Unknown result $code';
  }
}

/// One command awaiting its answer.
class _Pending {
  _Pending(this.requestId, this.payload, this.onResult, this.window,
      {this.multiLine = false});

  final String requestId;
  final String payload;
  final void Function(String requestId, String text) onResult;

  /// How long the answer is waited for once the command is sent.
  final Duration window;

  /// Whether this command answers with a series; see [kV2MultiLineCommands].
  final bool multiLine;

  /// The lines gathered so far, for a [multiLine] command.
  final List<String> collected = <String>[];

  /// Ends the request's window, counted from the moment it was sent.
  Timer? deadline;

  /// Ends a held-back command's chance to be sent ([OvmsV2CommandQueue]
  /// `maxQueueWait`).
  Timer? hold;

  void cancelTimers() {
    deadline?.cancel();
    hold?.cancel();
  }
}

/// Serialises V2 commands per command number and routes answers back.
class OvmsV2CommandQueue {
  OvmsV2CommandQueue({
    required void Function(String payload) send,
    Duration timeout = kV2CommandTimeout,
    Duration maxQueueWait = kV2MaxQueueWait,
  })  : _send = send,
        _timeout = timeout,
        _maxQueueWait = maxQueueWait;

  final void Function(String payload) _send;
  final Duration _timeout;
  final Duration _maxQueueWait;

  /// The command in flight for each command number.
  final Map<int, _Pending> _inFlight = <int, _Pending>{};

  /// Commands waiting for the same number to become free again.
  final Map<int, List<_Pending>> _waiting = <int, List<_Pending>>{};

  /// Queues [freeText] and returns the payload actually sent, or `null` if the
  /// text produced no command number.
  ///
  /// [onResult] is called exactly once, with the module's answer or a synthetic
  /// text ([isV2SyntheticReply]), at most [v2RequestLifetime] of [window] after
  /// this call. [window] is the caller's reply window, counted from the
  /// dispatch; the queue's `timeout` is the minimum granted.
  String? submit(
    String requestId,
    String freeText,
    void Function(String requestId, String text) onResult, {
    Duration? window,
  }) =>
      _enqueue(requestId, v2CommandPayload(freeText), onResult, window);

  /// Queues an already-formed `C…` payload, bypassing the free-text table.
  ///
  /// For numeric commands without shell text (`1` features, `3` parameters).
  /// [v2CommandPayload] would turn them into `7,<text>`, whose answers go
  /// through `mp_encode` and may lose their commas.
  String? submitRaw(
    String requestId,
    String payload,
    void Function(String requestId, String text) onResult, {
    Duration? window,
  }) =>
      _enqueue(requestId, payload, onResult, window);

  String? _enqueue(
    String requestId,
    String payload,
    void Function(String requestId, String text) onResult,
    Duration? requested,
  ) {
    final number = v2CommandNumber(payload);
    if (number == null) return null;

    final window =
        requested != null && requested > _timeout ? requested : _timeout;
    final pending = _Pending(requestId, payload, onResult, window,
        multiLine: kV2MultiLineCommands.contains(number));
    if (_inFlight.containsKey(number)) {
      // The server would discard it without answering. The wait is bounded, or
      // the module might run a command its caller already reported as failed.
      _waiting.putIfAbsent(number, () => <_Pending>[]).add(pending);
      pending.hold = Timer(_maxQueueWait, () => _dropHeld(number, pending));
    } else {
      _dispatch(number, pending);
    }
    return payload;
  }

  /// Feeds in one `c` answer; [payload] is everything after the `c`. Returns
  /// the request id it completed, or `null` when nobody here waits for it,
  /// which is routine as answers are broadcast to every app.
  String? handleResponse(String payload) {
    final parts = payload.split(',');
    final number = int.tryParse(parts.first.trim());
    if (number == null) return null;

    final pending = _inFlight[number];
    if (pending == null) return null;

    final result = parts.length > 1 ? int.tryParse(parts[1].trim()) : null;
    final body = parts.length > 2 ? parts.sublist(2).join(',') : '';

    if (pending.multiLine) {
      // A refusal is a single line (`c3,1,<message>`), never a series: complete
      // it at once instead of waiting for the timeout.
      if (result != null && result != 0) {
        _complete(number, pending, _renderAnswer(result, body));
        return pending.requestId;
      }
      // `<index>,<count>,<value>`. The last index ends the series; if a line is
      // lost, the timeout delivers what came.
      pending.collected.add(body);
      final index = parts.length > 2 ? int.tryParse(parts[2].trim()) : null;
      final total = parts.length > 3 ? int.tryParse(parts[3].trim()) : null;
      if (index == null || total == null) {
        // A success not shaped like a series is complete as it is: a vehicle
        // may override `ProcessMsgCommand` and answer 1 or 3 with a single
        // `c1,0,<text>`.
        _complete(number, pending, _renderAnswer(result, body));
        return pending.requestId;
      }
      if (index < total - 1) return null;
      _complete(number, pending, pending.collected.join('\n'));
      return pending.requestId;
    }

    final text = _renderAnswer(result, body);
    _complete(number, pending, text);
    return pending.requestId;
  }

  /// Fails everything outstanding when the connection has gone. Commands still
  /// held back never went out and are reported as [kV2AbortedUnsent].
  void abortAll(String reason) {
    final sent = [..._inFlight.values];
    final held = [..._waiting.values.expand((list) => list)];
    _inFlight.clear();
    _waiting.clear();
    for (final pending in [...sent, ...held]) {
      pending.cancelTimers();
    }
    for (final pending in sent) {
      pending.onResult(pending.requestId, reason);
    }
    for (final pending in held) {
      pending.onResult(pending.requestId, kV2AbortedUnsent);
    }
  }

  void dispose() => abortAll(kV2AbortConnectionClosed);

  void _dispatch(int number, _Pending pending) {
    pending.hold?.cancel();
    _inFlight[number] = pending;
    // The window starts now, as the server's own 20 s do, not with the wait
    // behind an earlier command.
    pending.deadline = Timer(pending.window, () => _expire(number, pending));
    _send(pending.payload);
  }

  void _expire(int number, _Pending pending) {
    if (_inFlight[number] != pending) return;
    // Deliver an incomplete series short: the slots that arrived are real.
    if (pending.multiLine && pending.collected.isNotEmpty) {
      _complete(number, pending, pending.collected.join('\n'));
      return;
    }
    _complete(number, pending, kV2NoResponse);
  }

  /// Reports a held-back command that could not be sent within its allowance;
  /// it is never sent.
  void _dropHeld(int number, _Pending pending) {
    final queue = _waiting[number];
    if (queue == null || !queue.remove(pending)) return;
    if (queue.isEmpty) _waiting.remove(number);
    pending.cancelTimers();
    pending.onResult(pending.requestId, kV2NotSent);
  }

  void _complete(int number, _Pending pending, String text) {
    pending.cancelTimers();
    if (_inFlight[number] == pending) _inFlight.remove(number);
    pending.onResult(pending.requestId, text);

    // The callback may have queued another command under this number, which
    // went straight out; the held-back ones wait for that one.
    if (_inFlight.containsKey(number)) return;
    final queue = _waiting[number];
    if (queue == null || queue.isEmpty) {
      _waiting.remove(number);
      return;
    }
    final next = queue.removeAt(0);
    if (queue.isEmpty) _waiting.remove(number);
    _dispatch(number, next);
  }

  /// Turns a result code and body into the console text, restoring the line
  /// breaks `mp_encode` replaced.
  String _renderAnswer(int? result, String body) {
    final text = decodeMpEncodedText(body).trim();
    if (result == 0) return text.isEmpty ? '--- OK ---' : text;
    final label = result == null ? 'Failed' : describeV2Result(result);
    return text.isEmpty ? 'ERROR: $label' : 'ERROR: $label: $text';
  }
}
