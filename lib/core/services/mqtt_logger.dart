import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class MqttLogEntry {
  final DateTime timestamp;
  final String message;

  const MqttLogEntry(this.timestamp, this.message);

  String get timeLabel {
    final t = timestamp;
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    final s = t.second.toString().padLeft(2, '0');
    final ms = t.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }

  /// Date and time, as the on-disk log can span multiple days.
  String get dateTimeLabel {
    final t = timestamp;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} $timeLabel';
  }
}

/// Logs MQTT (and OS-reported) events to three sinks:
/// - `dart:developer`: attached debugger or DevTools only, nothing in release;
/// - an in-memory ring buffer, in every build, so events before the developer
///   mode was switched on are still visible;
/// - a file (external storage on Android) while [diagnosticsEnabled].
class OvmsMqttLogger {
  static const int _maxEntries = 300;
  static const String _tag = 'OVMS-MQTT';
  static const String _fileName = 'ovms_mqtt_log.txt';

  /// Rotate the file once it grows past this size; one backup (.1) is kept.
  static const int _maxFileBytes = 4 * 1024 * 1024; // 4 MB

  /// How often the buffered file sink is flushed to disk.
  static const Duration _flushInterval = Duration(seconds: 2);

  /// Debug builds, and release/profile builds started with
  /// --dart-define=OVMS_DEBUG_TOOLS=true.
  static const bool fileLoggingEnabled =
      kDebugMode || bool.fromEnvironment('OVMS_DEBUG_TOOLS');

  /// The developer options' switch (persisted by `developer_mode.dart`): turns
  /// on file and traces in a store build. Kept here so `traceLog` can read it
  /// without importing the preferences.
  static final ValueNotifier<bool> developerMode = ValueNotifier(false);

  /// Whether traces and file are on.
  static bool get diagnosticsEnabled =>
      fileLoggingEnabled || developerMode.value;

  static final List<MqttLogEntry> _entries = [];

  /// Notifies whenever an entry is added or the buffer is cleared.
  static final ValueNotifier<int> version = ValueNotifier(0);

  // Open while [diagnosticsEnabled]; [_closeFileIfUnwanted] closes it, or the
  // OS when the process ends.
  // ignore: close_sinks
  static IOSink? _sink;
  static String? _filePath;
  static Timer? _flushTimer;

  /// Lines waiting for the disk, each with its ring-buffer entry (null for
  /// header and backlog markers).
  ///
  /// An [IOSink] throws a `StateError` on any write or flush while a `flush()`
  /// is pending, so only [_drainLoop] may touch the sink, one step at a time.
  static final List<(String, MqttLogEntry?)> _pending = [];
  static Future<void>? _draining;

  /// The newest ring-buffer entry on disk; [_writeBacklog] continues after it.
  static MqttLogEntry? _lastFiled;

  /// Serializes opening and closing the file: the developer switch can flip
  /// faster than the disk, and overlapping steps would leak a sink or open a
  /// second one. Each step checks [diagnosticsEnabled] when it runs.
  static Future<void> _fileOps = Future<void>.value();

  static Future<void> _serialized(Future<void> Function() op) {
    final next = _fileOps.then((_) => op());
    _fileOps = next.catchError((Object _) {});
    return next;
  }

  /// Path of the on-disk log file, or null before file logging was initialized.
  static String? get logFilePath => _filePath;

  /// Opens the log file (append mode) and writes a session header. Repeatable;
  /// no-op when [diagnosticsEnabled] is false. Never throws, so logging cannot
  /// break the app.
  static Future<void> initFileLogging() => _serialized(_openFileIfWanted);

  static Future<void> _openFileIfWanted() async {
    if (!diagnosticsEnabled || _sink != null) return;
    try {
      final dir = await _resolveLogDir();
      final path = p.join(dir.path, _fileName);
      final file = File(path);

      if (await file.exists() && await file.length() > _maxFileBytes) {
        final backup = File('$path.1');
        if (await backup.exists()) {
          await backup.delete();
        }
        await file.rename(backup.path);
      }

      _sink = file.openWrite(mode: FileMode.writeOnlyAppend);
      _filePath = path;
      _writeHeader();
      _writeBacklog();
      _flushTimer?.cancel();
      _flushTimer = Timer.periodic(_flushInterval, (_) => _flushIfDirty());
      dev.log('File logging active: $path', name: _tag);
    } catch (e) {
      dev.log('Failed to init file logging: $e', name: _tag);
    }
  }

  /// Turns [developerMode] on or off and opens or closes the file with it,
  /// unless [fileLoggingEnabled] keeps it open. Never throws.
  static Future<void> setDeveloperMode(bool enabled) async {
    if (developerMode.value == enabled) return;
    developerMode.value = enabled;
    if (enabled) {
      await initFileLogging();
      log('DEV: developer mode on');
    } else if (!fileLoggingEnabled) {
      log('DEV: developer mode off');
      await _serialized(_closeFileIfUnwanted);
    }
  }

  /// Flushes and closes the file unless the mode was switched back on
  /// meanwhile. The file stays on disk and is appended to later.
  static Future<void> _closeFileIfUnwanted() async {
    if (diagnosticsEnabled) return;
    _flushTimer?.cancel();
    _flushTimer = null;
    await flush();
    final sink = _sink;
    _sink = null;
    _filePath = null;
    // Logged after the last drain and not on disk: the next open writes them
    // from the ring buffer.
    _pending.clear();
    if (sink == null) return;
    try {
      await sink.flush();
      await sink.close();
    } catch (_) {
      // Never let a disk error propagate into the app.
    }
  }

  /// Android: app-specific external storage (visible via USB / file managers,
  /// no runtime permission needed). Other platforms: app documents directory.
  static Future<Directory> _resolveLogDir() async {
    if (Platform.isAndroid) {
      final ext = await getExternalStorageDirectory();
      if (ext != null) return ext;
    }
    return getApplicationDocumentsDirectory();
  }

  static void _writeHeader() {
    final now = DateTime.now();
    _queueLine('');
    _queueLine('==== OVMS session start ${now.toIso8601String()} ====');
    _queueLine('==== platform: ${Platform.operatingSystem} '
        '${Platform.operatingSystemVersion} ====');
    _flushIfDirty();
  }

  /// Writes the ring-buffer entries logged while the file was closed, so a
  /// shared log includes what led up to a fault.
  static void _writeBacklog() {
    final last = _lastFiled;
    final start = last == null
        ? 0
        : _entries.lastIndexWhere((e) => identical(e, last)) + 1;
    if (start >= _entries.length) return;
    final backlog = _entries.sublist(start);
    _queueLine('---- ${backlog.length} earlier entries from memory ----');
    backlog.forEach(_writeToFile);
    _queueLine('---- end of earlier entries ----');
  }

  static void _queueLine(String line, [MqttLogEntry? entry]) {
    if (_sink == null) return;
    _pending.add((line, entry));
  }

  static void _flushIfDirty() {
    if (_sink == null || _pending.isEmpty) return;
    unawaited(_drain());
  }

  static Future<void> _drain() =>
      _draining ??= _drainLoop().whenComplete(() => _draining = null);

  static Future<void> _drainLoop() async {
    while (true) {
      final sink = _sink;
      if (sink == null || _pending.isEmpty) return;
      final chunk = List.of(_pending);
      _pending.clear();
      try {
        sink.write(chunk.map((l) => '${l.$1}\n').join());
        await sink.flush();
      } catch (_) {
        // Never let a disk error propagate into the app; the chunk is lost.
        return;
      }
      for (final line in chunk.reversed) {
        if (line.$2 != null) {
          _lastFiled = line.$2;
          break;
        }
      }
    }
  }

  static void log(String message) {
    final ts = DateTime.now();
    dev.log(message, name: _tag, time: ts);

    if (_entries.length >= _maxEntries) {
      _entries.removeAt(0);
    }
    final entry = MqttLogEntry(ts, message);
    _entries.add(entry);
    version.value++;

    _writeToFile(entry);
  }

  /// Queues the line; the periodic timer writes it within [_flushInterval].
  static void _writeToFile(MqttLogEntry entry) =>
      _queueLine('[${entry.dateTimeLabel}] ${entry.message}', entry);

  /// Writes buffered lines to disk. Call before backgrounding or sharing: the
  /// flush timer is suspended while the app is paused. Never throws; bounded,
  /// so new lines arriving meanwhile cannot hold it up.
  static Future<void> flush() async {
    for (var i = 0; i < 5; i++) {
      if (_sink == null || (_draining == null && _pending.isEmpty)) return;
      await _drain();
    }
  }

  static List<MqttLogEntry> get entries => List.unmodifiable(_entries);

  /// Clears the in-memory buffer only; the on-disk log stays for analysis.
  static void clear() {
    _entries.clear();
    version.value++;
  }

  static String exportAsText() {
    return _entries.map((e) => '[${e.timeLabel}] ${e.message}').join('\n');
  }
}
