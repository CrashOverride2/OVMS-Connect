/// The preconditioning times of one day.
class ScheduleEntry {
  final String day;
  final List<TimeSlot> timeSlots;

  ScheduleEntry({
    required this.day,
    required this.timeSlots,
  });

  ScheduleEntry copyWith({
    String? day,
    List<TimeSlot>? timeSlots,
  }) {
    return ScheduleEntry(
      day: day ?? this.day,
      timeSlots: timeSlots ?? this.timeSlots,
    );
  }

  @override
  String toString() => 'ScheduleEntry(day: $day, timeSlots: $timeSlots)';
}

class ScheduleStatus {
  final bool enabled;
  final List<ScheduleEntry> schedules;
  final String? nextScheduled; // e.g., "Monday at 07:30"

  /// False when the module did not answer. An empty [schedules] then means
  /// unknown, and writing a day over it would replace times nobody has seen.
  final bool schedulesKnown;

  ScheduleStatus({
    required this.enabled,
    required this.schedules,
    this.schedulesKnown = true,
    this.nextScheduled,
  });

  ScheduleStatus copyWith({
    bool? enabled,
    List<ScheduleEntry>? schedules,
    String? nextScheduled,
  }) {
    return ScheduleStatus(
      enabled: enabled ?? this.enabled,
      schedules: schedules ?? this.schedules,
      schedulesKnown: schedulesKnown,
      nextScheduled: nextScheduled ?? this.nextScheduled,
    );
  }

  ScheduleEntry? getScheduleForDay(String day) {
    try {
      return schedules.firstWhere(
        (s) => s.day.toLowerCase() == day.toLowerCase(),
      );
    } catch (e) {
      return null;
    }
  }

  @override
  String toString() =>
      'ScheduleStatus(enabled: $enabled, schedules: $schedules, nextScheduled: $nextScheduled)';
}

class TimeSlot {
  final String time; // HH:MM
  final int? duration; // minutes

  TimeSlot({
    required this.time,
    this.duration,
  });

  TimeSlot copyWith({
    String? time,
    int? duration,
  }) {
    return TimeSlot(
      time: time ?? this.time,
      duration: duration ?? this.duration,
    );
  }

  /// Format for the OVMS command, e.g. "07:30/10".
  String toCommandFormat() {
    if (duration != null) {
      return '$time/$duration';
    }
    return time;
  }

  /// Parses an OVMS response, e.g. "07:30/10" or "07:30".
  static TimeSlot fromString(String str) {
    final parts = str.split('/');
    final time = parts[0].trim();
    final duration = parts.length > 1 ? int.tryParse(parts[1].trim()) : null;
    return TimeSlot(time: time, duration: duration);
  }

  @override
  String toString() => 'TimeSlot(time: $time, duration: $duration)';
}
