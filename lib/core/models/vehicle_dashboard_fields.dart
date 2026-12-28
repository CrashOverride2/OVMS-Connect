import 'package:ovms_connect/core/models/custom_metric_style.dart';
import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';

/// The dashboard's three detail cards, one per state of the car.
enum DashboardDetailMode { charging, driving, generator }

/// The readings each detail card shows, in order, by field id
/// (`dashboardFieldMetricPaths`) or raw metric path, and the custom metrics'
/// styles, shared by the three cards.
///
/// Per vehicle (`Vehicle.dashboardFields`), else the app-wide
/// `AppSettingsProvider.dashboardFieldsDefault`. Immutable and compared by value,
/// so a `select` rebuilds only on a change. Lists are cut to
/// [kDashboardFieldsMax] entries without duplicates, styles to the custom metrics
/// on a card ([customMetricsForFields]).
class VehicleDashboardFields {
  final List<String> charging;
  final List<String> driving;
  final List<String> generator;

  /// Custom metric path → how the user wants it shown.
  final Map<String, CustomMetricStyle> customMetrics;

  /// The most styles the three cards can hold together.
  static const int maxCustomMetrics = kDashboardFieldsMax * 3;

  VehicleDashboardFields._(this.charging, this.driving, this.generator, this.customMetrics);

  factory VehicleDashboardFields({
    Iterable<String> charging = defaultChargingDashboardFields,
    Iterable<String> driving = defaultDrivingDashboardFields,
    Iterable<String> generator = defaultGeneratorDashboardFields,
    Map<String, CustomMetricStyle> customMetrics = const {},
  }) {
    final c = _normalized(charging);
    final d = _normalized(driving);
    final g = _normalized(generator);
    return VehicleDashboardFields._(
        c, d, g, Map.unmodifiable(customMetricsForFields(customMetrics, _allFields(c, d, g))));
  }

  static List<String> _normalized(Iterable<String> fields) {
    final kept = <String>[];
    for (final id in fields) {
      if (kept.length == kDashboardFieldsMax) break;
      if (id.isNotEmpty && !kept.contains(id)) kept.add(id);
    }
    return List.unmodifiable(kept);
  }

  /// Every field of the three cards once, in card order.
  static Iterable<String> _allFields(List<String> c, List<String> d, List<String> g) =>
      {...c, ...d, ...g};

  List<String> fieldsFor(DashboardDetailMode mode) => switch (mode) {
        DashboardDetailMode.charging => charging,
        DashboardDetailMode.driving => driving,
        DashboardDetailMode.generator => generator,
      };

  /// A custom metric no card shows any more loses its style.
  VehicleDashboardFields withFields(DashboardDetailMode mode, Iterable<String> fields) =>
      VehicleDashboardFields(
        charging: mode == DashboardDetailMode.charging ? fields : charging,
        driving: mode == DashboardDetailMode.driving ? fields : driving,
        generator: mode == DashboardDetailMode.generator ? fields : generator,
        customMetrics: customMetrics,
      );

  /// An empty style resets the metric to its defaults.
  VehicleDashboardFields withCustomMetric(String fieldId, CustomMetricStyle style) =>
      VehicleDashboardFields(
        charging: charging,
        driving: driving,
        generator: generator,
        customMetrics: {...customMetrics, fieldId: style},
      );

  /// The custom metric styles as stored, in card order.
  List<Map<String, dynamic>> get encodedCustomMetrics =>
      encodeCustomMetrics(customMetrics, _allFields(charging, driving, generator));

  /// Styles carry the path as a value, see `CustomMetricStyle.toJson`.
  Map<String, dynamic> toJson() => {
        for (final mode in DashboardDetailMode.values) mode.name: fieldsFor(mode),
        'customMetrics': encodedCustomMetrics,
      };

  /// Null for anything that is not a map. Within it, a missing or malformed list
  /// becomes that card's default and a non-string entry is dropped.
  static VehicleDashboardFields? tryFromJson(Object? json) {
    if (json is! Map) return null;
    Iterable<String> list(DashboardDetailMode mode, List<String> fallback) {
      final value = json[mode.name];
      return value is List ? value.whereType<String>() : fallback;
    }

    final customMetrics = json['customMetrics'];
    return VehicleDashboardFields(
      charging: list(DashboardDetailMode.charging, defaultChargingDashboardFields),
      driving: list(DashboardDetailMode.driving, defaultDrivingDashboardFields),
      generator: list(DashboardDetailMode.generator, defaultGeneratorDashboardFields),
      customMetrics: customMetrics is List ? decodeCustomMetrics(customMetrics) : const {},
    );
  }

  /// Why [json] cannot be taken from a backup, or null. The backup refuses what
  /// [tryFromJson] would silently repair.
  static DashboardConfigProblem? problemIn(Object? json) {
    if (json is! Map) return DashboardConfigProblem.wrongType;
    for (final mode in DashboardDetailMode.values) {
      final value = json[mode.name];
      if (value == null) continue;
      if (value is! List || value.any((f) => f is! String)) return DashboardConfigProblem.wrongType;
      if (value.length > kDashboardFieldsMax) return DashboardConfigProblem.outOfRange;
    }
    return customMetricsProblem(json['customMetrics'], maxCustomMetrics);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! VehicleDashboardFields ||
        !_sameList(other.charging, charging) ||
        !_sameList(other.driving, driving) ||
        !_sameList(other.generator, generator) ||
        other.customMetrics.length != customMetrics.length) {
      return false;
    }
    for (final entry in customMetrics.entries) {
      if (other.customMetrics[entry.key] != entry.value) return false;
    }
    return true;
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(Object.hashAll(charging), Object.hashAll(driving),
      Object.hashAll(generator), customMetrics.length);
}
