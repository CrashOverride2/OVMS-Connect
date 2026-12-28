import 'package:ovms_connect/core/utils/app_log.dart';

num _parseDynamicNum(dynamic value, {num defaultValue = 0}) {
  if (value == null) return defaultValue;
  if (value is num) return value;
  if (value is String) return num.tryParse(value) ?? defaultValue;
  return defaultValue;
}

class PaginationInfo {
  final int totalItems;
  final int totalPages;
  final int currentPage;
  final int limit;

  PaginationInfo({
    required this.totalItems,
    required this.totalPages,
    required this.currentPage,
    required this.limit,
  });

  factory PaginationInfo.fromJson(Map<String, dynamic> json) {
    return PaginationInfo(
      totalItems: _parseDynamicNum(json['total_items']).toInt(),
      totalPages: _parseDynamicNum(json['total_pages']).toInt(),
      currentPage: _parseDynamicNum(json['current_page']).toInt(),
      limit: _parseDynamicNum(json['limit']).toInt(),
    );
  }
}

/// The [rows] that [parse] can read, in order. An unreadable row is skipped with a
/// log line naming [what] and its id, so it does not fail the whole page. When
/// every row fails, the error is thrown: that is a response of another shape, and
/// an empty page would mean the end of the list.
List<T> parsePageRows<T>(
  Object? rows,
  T Function(Map<String, dynamic> json) parse, {
  required String what,
}) {
  if (rows is! List) throw FormatException('$what is not a list');
  final parsed = <T>[];
  for (final row in rows) {
    try {
      parsed.add(parse(row as Map<String, dynamic>));
    } catch (e) {
      final id = row is Map ? row['id'] : null;
      appLog('$what: skipped unreadable row (id $id): $e');
    }
  }
  if (parsed.isEmpty && rows.isNotEmpty) {
    throw FormatException('none of ${rows.length} $what rows readable');
  }
  return parsed;
}
