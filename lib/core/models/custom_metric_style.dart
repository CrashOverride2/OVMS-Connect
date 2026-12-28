import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';
import 'package:ovms_connect/core/utils/custom_metric_icons.dart';

/// The longest unit a user may give a custom metric.
const int kCustomMetricUnitMaxLength = 12;

/// The longest short name a user may give a custom metric.
const int kCustomMetricLabelMaxLength = 16;

/// How the user wants one custom metric (a raw path on a dashboard card) shown:
/// short name, unit, icon from [customMetricIcons]. Null keeps the default: the
/// catalog's icon, no unit, and the catalog's name on the detail cards but no
/// name on the vehicle status card.
///
/// Normalised on construction (text trimmed; blank or unstorable text and unknown
/// icon keys dropped). Immutable, compared by value.
class CustomMetricStyle {
  final String? label;
  final String? unit;
  final String? icon;

  const CustomMetricStyle._(this.label, this.unit, this.icon);

  factory CustomMetricStyle({String? label, String? unit, String? icon}) => CustomMetricStyle._(
        _storable(label, kCustomMetricLabelMaxLength),
        _storable(unit, kCustomMetricUnitMaxLength),
        customMetricIcons.containsKey(icon) ? icon : null,
      );

  static const CustomMetricStyle none = CustomMetricStyle._(null, null, null);

  /// [text] trimmed, or null when blank, longer than [max] or containing a control
  /// character.
  static String? _storable(String? text, int max) {
    final trimmed = text?.trim() ?? '';
    if (trimmed.isEmpty || trimmed.length > max) return null;
    if (trimmed.codeUnits.any((c) => c < 0x20 || c == 0x7f)) return null;
    return trimmed;
  }

  bool get isEmpty => label == null && unit == null && icon == null;

  /// One stored entry. The metric path is a value, never a key: the backup server
  /// inspects object *keys* for credentials, and a path may be anything.
  Map<String, dynamic> toJson(String path) => {
        'path': path,
        if (label != null) 'label': label,
        if (unit != null) 'unit': unit,
        if (icon != null) 'icon': icon,
      };

  @override
  bool operator ==(Object other) =>
      other is CustomMetricStyle && other.label == label && other.unit == unit && other.icon == icon;

  @override
  int get hashCode => Object.hash(label, unit, icon);
}

/// [styles] cut to the custom metrics among [fields] (a predefined field has its
/// own name, unit and icon) and to entries that set something.
Map<String, CustomMetricStyle> customMetricsForFields(
  Map<String, CustomMetricStyle> styles,
  Iterable<String> fields,
) =>
    {
      for (final id in fields)
        if (id.contains('/'))
          if (styles[id] case final style? when !style.isEmpty) id: style,
    };

/// The stored entries in [order], the fields' order, so equal configurations
/// store equally.
List<Map<String, dynamic>> encodeCustomMetrics(
  Map<String, CustomMetricStyle> styles,
  Iterable<String> order,
) =>
    [
      for (final id in order)
        if (styles[id] case final style?) style.toJson(id),
    ];

/// The styles in [entries], leniently: an entry that is not a map, has no metric
/// path or sets nothing storable is skipped; a wrongly typed value is ignored.
Map<String, CustomMetricStyle> decodeCustomMetrics(Iterable<Object?> entries) {
  final result = <String, CustomMetricStyle>{};
  for (final entry in entries) {
    if (entry is! Map) continue;
    final path = entry['path'];
    if (path is! String || !path.contains('/')) continue;
    String? text(String key) => entry[key] is String ? entry[key] as String : null;
    final style = CustomMetricStyle(label: text('label'), unit: text('unit'), icon: text('icon'));
    if (!style.isEmpty) result[path] = style;
  }
  return result;
}

/// Why [entries] cannot be taken from a backup, or null. Valid is a list of at
/// most [maxEntries] maps naming a path, every value a string the app would store
/// unchanged.
DashboardConfigProblem? customMetricsProblem(Object? entries, int maxEntries) {
  if (entries == null) return null;
  if (entries is! List) return DashboardConfigProblem.wrongType;
  for (final entry in entries) {
    if (entry is! Map || entry['path'] is! String) return DashboardConfigProblem.wrongType;
    for (final key in const ['label', 'unit', 'icon']) {
      final value = entry[key];
      if (value != null && value is! String) return DashboardConfigProblem.wrongType;
    }
  }
  if (entries.length > maxEntries) return DashboardConfigProblem.outOfRange;
  for (final entry in entries.cast<Map>()) {
    final label = entry['label'] as String?;
    final unit = entry['unit'] as String?;
    final icon = entry['icon'] as String?;
    final style = CustomMetricStyle(label: label, unit: unit, icon: icon);
    if (style.label != label?.trim() || style.unit != unit?.trim() || style.icon != icon) {
      return DashboardConfigProblem.outOfRange;
    }
  }
  return null;
}
