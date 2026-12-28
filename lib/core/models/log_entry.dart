class LogEntry {
  final DateTime timestamp;
  final String message;
  final String? topic;

  LogEntry({required this.message, this.topic}) : timestamp = DateTime.now();
}