import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/utils/modem_pin.dart';

/// One line of the module's log from the direct link, or a marker the app adds
/// when that link changes state.
///
/// Stamped with the phone's clock on arrival: the module's line carries only
/// its uptime (`I (12345) tag: …`).
class LiveLogLine {
  const LiveLogLine(this.receivedAt, this.text) : link = null;

  /// The direct link changed to [link] at [receivedAt]; [text] is empty.
  const LiveLogLine.marker(this.receivedAt, this.link) : text = '';

  final DateTime receivedAt;

  /// The module's line, trailing newline dropped and SIM PIN masked
  /// ([maskModemPin]).
  final String text;

  /// Set on a marker: the state the direct link changed to.
  final OvmsMqttState? link;

  bool get isMarker => link != null;
}

/// The module's live log, from the direct link's websocket.
///
/// The module registers every websocket client as a logging console and sends
/// each log line as a `{"log": "…"}` frame. The last [maxLines] are kept for
/// the provider's lifetime even while no page is open, since what matters
/// usually happened just before opening it.
///
/// Listeners are notified at most once per [notifyWindow]: at debug level many
/// lines arrive per second.
class ModuleLiveLog extends ChangeNotifier {
  ModuleLiveLog({
    required Stream<Map<String, dynamic>> frames,
    ValueListenable<OvmsMqttState>? linkState,
    this.maxLines = 5000,
    this.notifyWindow = const Duration(milliseconds: 150),
  }) : _linkState = linkState {
    _frames = frames.listen(_onFrame);
    linkState?.addListener(_onLinkState);
    _wasConnected = linkState?.value == OvmsMqttState.connected;
  }

  /// How many lines are kept; the oldest is dropped first.
  final int maxLines;

  /// The least time between two notifications.
  final Duration notifyWindow;

  final ValueListenable<OvmsMqttState>? _linkState;
  late final StreamSubscription<Map<String, dynamic>> _frames;
  final ListQueue<LiveLogLine> _lines = ListQueue();
  Timer? _notifyTimer;
  bool _dirty = false;
  bool _wasConnected = false;
  int _dropped = 0;

  /// The lines kept, oldest first.
  Iterable<LiveLogLine> get lines => _lines;

  int get length => _lines.length;
  bool get isEmpty => _lines.isEmpty;

  /// How many lines have been pushed out of the buffer since the last clear.
  int get droppedLines => _dropped;

  /// How many lines have arrived since the last clear, dropped ones included; a
  /// frozen page counts new lines with it.
  int get received => _received;
  int _received = 0;

  /// Moves on every change of [lines], so a page can cache what it derived from
  /// them.
  int get revision => _revision;
  int _revision = 0;

  void _onFrame(Map<String, dynamic> frame) {
    final log = frame['log'];
    if (log is! String) return;
    // Masked on arrival, so neither page nor saved file holds the SIM PIN: the
    // cellular component logs it in clear (`Using PIN code "…"`).
    final text = maskModemPin(log.trimRight());
    if (text.isEmpty) return;
    _add(LiveLogLine(DateTime.now(), text));
  }

  /// Marks only the link coming up and going away. It is the only trace of a
  /// module restart, which cuts off its own log line.
  void _onLinkState() {
    final state = _linkState!.value;
    final connected = state == OvmsMqttState.connected;
    if (connected == _wasConnected) return;
    _wasConnected = connected;
    _add(LiveLogLine.marker(DateTime.now(), state));
  }

  void _add(LiveLogLine line) {
    _received++;
    _revision++;
    _lines.addLast(line);
    while (_lines.length > maxLines) {
      _lines.removeFirst();
      _dropped++;
    }
    _dirty = true;
    _notifyTimer ??= Timer(notifyWindow, _flushNotify);
  }

  void _flushNotify() {
    _notifyTimer = null;
    if (!_dirty) return;
    _dirty = false;
    notifyListeners();
  }

  /// Forgets every line kept so far.
  void clear() {
    _lines.clear();
    _revision++;
    _dropped = 0;
    _received = 0;
    _notifyTimer?.cancel();
    _notifyTimer = null;
    _dirty = false;
    notifyListeners();
  }

  /// The lines as text, each behind the phone's timestamp, in the shape of the
  /// module's own log file. Markers read `--- direct link: connected ---`.
  static String render(Iterable<LiveLogLine> lines) {
    final buffer = StringBuffer();
    for (final line in lines) {
      buffer
        ..write(formatLiveLogStamp(line.receivedAt))
        ..write(' ')
        ..writeln(line.isMarker
            ? '--- direct link: ${line.link!.name} ---'
            : line.text);
    }
    return buffer.toString();
  }

  /// [render] as bytes, for saving.
  Uint8List toBytes() => utf8.encode(render(_lines));

  @override
  void dispose() {
    _frames.cancel();
    _linkState?.removeListener(_onLinkState);
    _notifyTimer?.cancel();
    _notifyTimer = null;
    super.dispose();
  }
}

/// Local time as `2026-09-20 14:32:10.123 +0200`, the shape of the module's log
/// file, so the same level parser reads both. The zone is a numeric offset
/// because the parser counts tokens and a zone name may contain spaces.
String formatLiveLogStamp(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  String three(int n) => n.toString().padLeft(3, '0');
  final offset = time.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}:${two(time.second)}.'
      '${three(time.millisecond)} '
      '$sign${two(minutes ~/ 60)}${two(minutes % 60)}';
}
