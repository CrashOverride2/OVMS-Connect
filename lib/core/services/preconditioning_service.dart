import 'package:flutter/foundation.dart';

import '../models/preconditioning_models.dart';
import '../providers/ovms_data_provider.dart';
import 'module_shell.dart' show looksLikeShellError;
import 'ovms_command_channel.dart';

/// Drives the module's climate preconditioning scheduler.
class PreconditioningService {
  final OvmsDataProvider provider;

  /// [channel] lets tests feed the parsing of the firmware's free-form text
  /// without a live connection.
  PreconditioningService(this.provider, {@visibleForTesting OvmsCommandChannel? channel})
      : _overrideChannel = channel;

  final OvmsCommandChannel? _overrideChannel;

  static const Duration _timeout = Duration(seconds: 10);

  late final OvmsCommandChannel _channel = _overrideChannel ??
      OvmsCommandChannel(
        responses: provider.consoleResponses,
        send: provider.sendCommand,
        activeVehicleId: () => provider.activeVehicle?.id,
        bound: true,
        logLabel: 'PreconditioningService',
      );

  Future<String?> _run(String command) =>
      _channel.send(command, timeout: _timeout);

  /// The module's answer when the firmware predates the scheduler.
  static bool _isUnrecognised(String response) =>
      response.contains('Unrecognised command') ||
      response.contains('Unknown command');

  /// Commands that only report failure, never success.
  static bool _isPlainSuccess(String response) =>
      !response.contains('Error') &&
      !response.contains('Failed') &&
      !response.contains('Unrecognised');

  /// Whether the firmware has the climate control scheduler.
  Future<bool> checkSupport() async {
    final response = await _run('climatecontrol schedule status');
    if (response == null) return false;
    return !_isUnrecognised(response);
  }

  /// The schedule state: `schedule status` plus the entries of
  /// [listSchedules].
  Future<ScheduleStatus?> getStatus() async {
    final response = await _run('climatecontrol schedule status');
    if (response == null || _isUnrecognised(response)) return null;

    final enabled = response.contains('ENABLED');

    String? nextScheduled;
    for (final line in response.split('\n')) {
      if (line.trim().startsWith('Next scheduled:')) {
        nextScheduled = line.substring(line.indexOf(':') + 1).trim();
        break;
      }
    }

    // If the list fails, the status is still shown, without schedules.
    final schedules = await listSchedules();

    return ScheduleStatus(
      enabled: enabled,
      schedules: schedules ?? [],
      schedulesKnown: schedules != null,
      nextScheduled: nextScheduled,
    );
  }

  /// Lists all configured schedules.
  Future<List<ScheduleEntry>?> listSchedules() async {
    final response = await _run('climatecontrol schedule list');
    if (response == null ||
        _isUnrecognised(response) ||
        looksLikeShellError(response)) {
      return null;
    }
    return _parseScheduleListResponse(response);
  }

  /// Sets the schedule of one [day], e.g.
  /// `setSchedule('mon', [TimeSlot(time: '07:30', duration: 10)])`.
  Future<bool> setSchedule(String day, List<TimeSlot> timeSlots) async {
    // Format: climatecontrol schedule set mon 07:30;10,08:00;5
    final timesString = timeSlots.map((ts) => ts.toCommandFormat()).join(',');
    final response = await _run('climatecontrol schedule set $day $timesString');
    if (response == null) return false;

    return response.contains('Climate control schedule set') ||
        response.contains('schedule set for');
  }

  /// Clears the schedule of one day, or of all days.
  Future<bool> clearSchedule(String dayOrAll) async {
    final response = await _run('climatecontrol schedule clear $dayOrAll');
    if (response == null) return false;
    return _isPlainSuccess(response);
  }

  /// Copies a day's schedule, e.g. `copySchedule('mon', 'tue,wed,thu')`.
  Future<bool> copySchedule(String sourceDay, String targetDays) async {
    final response =
        await _run('climatecontrol schedule copy $sourceDay $targetDays');
    if (response == null) return false;
    return _isPlainSuccess(response);
  }

  Future<bool> enable() async {
    final response = await _run('climatecontrol schedule enable');
    if (response == null) return false;
    return response.contains('enabled') || response.contains('ENABLED');
  }

  Future<bool> disable() async {
    final response = await _run('climatecontrol schedule disable');
    if (response == null) return false;
    return response.contains('disabled') || response.contains('DISABLED');
  }

  /// Parses the list response, e.g.:
  /// Climate control schedules:
  /// ==========================
  /// Sunday    : 13:40/15
  /// Monday    : 07:15/10,08:30/25
  /// Next scheduled: Monday at 07:15 (10 min)
  List<ScheduleEntry> _parseScheduleListResponse(String response) {
    final schedules = <ScheduleEntry>[];
    final lines = response.split('\n');
    bool inScheduleSection = false;

    for (var line in lines) {
      line = line.trim();

      if (line.contains('Climate control schedules:') ||
          line.contains('=====')) {
        inScheduleSection = true;
        continue;
      }

      if (line.startsWith('Next scheduled:')) {
        break;
      }

      if (inScheduleSection && line.contains(':')) {
        final parts = line.split(':');
        if (parts.length >= 2) {
          final day = parts[0].trim();
          final timesStr = parts.sublist(1).join(':').trim();

          if (timesStr.isNotEmpty && day.isNotEmpty) {
            // `HH:MM/duration`, e.g. "07:15/10,08:30/25"
            final timeSlots = timesStr
                .split(',')
                .map((t) => TimeSlot.fromString(t.trim()))
                .toList();
            schedules.add(ScheduleEntry(day: day, timeSlots: timeSlots));
          }
        }
      }
    }

    return schedules;
  }
}
