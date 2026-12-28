/// How many fields one dashboard card holds; the setters cut a longer list.
const int kDashboardFieldsMax = 10;

/// The state of charge on the vehicle status card: a reading like any other
/// (placed, sized, conditioned, removable), drawn with the card's state icon
/// (`VehicleStatusCardConfig.icon`) in front.
const String batteryCardSocField = 'battery_soc';

/// The default vehicle status card: state of charge and range above the bar, the
/// rest under it.
const List<String> defaultBatteryCardFields = [
  batteryCardSocField, 'battery_range', 'battery_temp', 'battery_power',
  'battery_charge_loss', 'battery_charge_times',
];

/// The default detail cards.
const List<String> defaultChargingDashboardFields = [
  'charge_efficiency', 'charge_power', 'charge_kwh', 'charge_voltage',
  'charge_current', 'charge_limit', 'charge_temp', 'charge_type',
];
const List<String> defaultGeneratorDashboardFields = [
  'generator_efficiency', 'generator_power', 'generator_kwh', 'generator_voltage',
  'generator_current', 'generator_limit', 'generator_mode',
];
const List<String> defaultDrivingDashboardFields = [
  'driving_inverter_efficiency', 'driving_trip_distance', 'driving_energy_used',
  'driving_energy_regen', 'driving_avg_consumption',
];

/// Why a backup's per-vehicle dashboard configuration is refused
/// (`VehicleStatusCardConfig.problemIn`, `VehicleDashboardFields.problemIn`).
enum DashboardConfigProblem { wrongType, outOfRange }

/// Metric path behind each predefined dashboard field id. Shared by the dashboard
/// and the field-picker preview, which also derive their metric subscriptions
/// from it: a field missing here renders once and then goes stale.
const Map<String, String> dashboardFieldMetricPaths = <String, String>{
  'charge_efficiency': 'v/c/efficiency',
  'charge_power': 'v/c/power',
  'charge_kwh': 'v/c/kwh',
  'charge_voltage': 'v/c/voltage',
  'charge_current': 'v/c/current',
  'charge_limit': 'v/c/climit',
  'charge_temp': 'v/c/temp',
  'charge_type': 'v/c/type',
  'generator_efficiency': 'v/g/efficiency',
  'generator_power': 'v/g/power',
  'generator_kwh': 'v/g/kwh',
  'generator_voltage': 'v/g/voltage',
  'generator_current': 'v/g/current',
  'generator_limit': 'v/g/climit',
  'generator_mode': 'v/g/mode',
  'driving_inverter_efficiency': 'v/i/efficiency',
  'driving_trip_distance': 'v/p/trip',
  'driving_energy_used': 'v/b/energy/used',
  'driving_energy_regen': 'v/b/energy/recd',
  'driving_avg_consumption': 'v/b/consumption',
};

/// Metric path behind a dashboard field id, or null for a built-in field that
/// reads no metric. An id containing a slash is a raw OVMS path and stands for
/// itself.
String? metricPathForDashboardField(String id) =>
    dashboardFieldMetricPaths[id] ?? (id.contains('/') ? id : null);

/// The metric paths [fieldIds] read, in order and without duplicates: what a card
/// passes to `context.watchMetrics`.
List<String> metricPathsForDashboardFields(Iterable<String> fieldIds) {
  final paths = <String>{};
  for (final id in fieldIds) {
    final path = metricPathForDashboardField(id);
    if (path != null) paths.add(path);
  }
  return paths.toList(growable: false);
}

/// The battery card's own fields with every metric each one reads. A list per id,
/// unlike [dashboardFieldMetricPaths], because some read several (charging loss =
/// charger power less pack power; charge times = three limits and their
/// durations). A raw OVMS path (anything with a slash) stands for itself.
const Map<String, List<String>> batteryCardFieldMetricPaths = <String, List<String>>{
  batteryCardSocField: ['v/b/soc'],
  'battery_range': ['v/b/range/est'],
  'battery_temp': ['v/b/temp'],
  'battery_power': ['v/b/power'],
  'battery_charge_loss': ['v/b/power', 'v/c/power'],
  'battery_charge_times': [
    'v/c/duration/full',
    'v/c/limit/soc',
    'v/c/duration/soc',
    'v/c/limit/range',
    'v/c/duration/range',
  ],
};

/// The metric paths the battery card's [fieldIds] read, in order and without
/// duplicates: the card's subscription.
List<String> metricPathsForBatteryCardFields(Iterable<String> fieldIds) {
  final paths = <String>{};
  for (final id in fieldIds) {
    final known = batteryCardFieldMetricPaths[id];
    if (known != null) {
      paths.addAll(known);
    } else if (id.contains('/')) {
      paths.add(id);
    }
  }
  return paths.toList(growable: false);
}

/// The vehicle states a battery-card field can be shown in. Exclusive, in this
/// precedence: generating, charging, driving (`v/e/on`), parked.
///
/// Persisted by **name** (`encodeBatteryCardCondition`): never rename a value.
enum BatteryCardState { parked, driving, charging, generating }

/// When a field is shown by default: pack power while driving, charging or
/// generating, the charging loss and charge times while charging, everything else
/// always.
Set<BatteryCardState> defaultBatteryCardStates(String fieldId) => switch (fieldId) {
      'battery_power' => const {
          BatteryCardState.driving,
          BatteryCardState.charging,
          BatteryCardState.generating,
        },
      'battery_charge_loss' || 'battery_charge_times' => const {BatteryCardState.charging},
      _ => BatteryCardState.values.toSet(),
    };

/// One stored condition: `<fieldId>=<state>,<state>`. A string, not a JSON object:
/// PyOVMS refuses a backup with an object *key* that looks like a credential, and
/// a field id may be any metric path (one containing "token", say).
String encodeBatteryCardCondition(String fieldId, Set<BatteryCardState> states) =>
    '$fieldId=${BatteryCardState.values.where(states.contains).map((s) => s.name).join(',')}';

/// The conditions in [entries], leniently: an entry without `=`, field id or known
/// state is skipped, unknown state names are dropped.
Map<String, Set<BatteryCardState>> decodeBatteryCardConditions(Iterable<String> entries) {
  final result = <String, Set<BatteryCardState>>{};
  for (final entry in entries) {
    final sep = entry.lastIndexOf('=');
    if (sep <= 0) continue;
    final states = <BatteryCardState>{
      for (final name in entry.substring(sep + 1).split(','))
        for (final s in BatteryCardState.values)
          if (s.name == name.trim()) s,
    };
    if (states.isEmpty) continue;
    result[entry.substring(0, sep)] = states;
  }
  return result;
}

/// Where a reading stands on the vehicle status card: the top row or under the
/// bar. Persisted by **name**.
enum BatteryCardZone { top, bottom }

/// How large an element of the vehicle status card is drawn. Persisted by **name**.
enum BatteryCardSize { small, medium, large }

/// The persisted names of [BatteryCardSize] for the backup's `allowed` set
/// (`.name` is not a constant). Must list every value.
const Set<String> batteryCardSizeNames = {'small', 'medium', 'large'};

/// A reading's place and size on the vehicle status card. Its order within its row
/// is the order of the card's field list.
///
/// Rows under the bar are the user's and never wrap (a reading that does not fit
/// is cut short), so one that comes and goes does not move the dashboard. [row] is
/// null in the top zone and for a reading not yet on a line, which
/// `VehicleStatusCardConfig` packs with [packBatteryCardRows].
class BatteryCardPlacement {
  const BatteryCardPlacement(this.zone, this.size, {this.row, this.column});

  final BatteryCardZone zone;
  final BatteryCardSize size;

  /// Under the bar: the line the reading stands on.
  final int? row;

  /// In the top zone: which of the [kBatteryCardTopColumns] places it takes.
  final int? column;

  /// The same placement in [zone] / at [size]. A change of zone clears the line or
  /// place, which the card then assigns anew.
  BatteryCardPlacement copyWith({BatteryCardZone? zone, BatteryCardSize? size}) =>
      zone == null || zone == this.zone
          ? BatteryCardPlacement(this.zone, size ?? this.size, row: row, column: column)
          : BatteryCardPlacement(zone, size ?? this.size);

  /// The same size on place [column] of the top line.
  BatteryCardPlacement copyWithColumn(int column) =>
      BatteryCardPlacement(BatteryCardZone.top, size, column: column);

  /// The same placement without line or place; the card assigns one.
  BatteryCardPlacement get unplaced => BatteryCardPlacement(zone, size);

  @override
  bool operator ==(Object other) =>
      other is BatteryCardPlacement &&
      other.zone == zone &&
      other.size == size &&
      other.row == row &&
      other.column == column;

  @override
  int get hashCode => Object.hash(zone, size, row, column);

  @override
  String toString() => encodeBatteryCardPlacement('BatteryCardPlacement', this);
}

/// How many places the line above the bar has.
const int kBatteryCardTopColumns = 3;

/// A reading without a stored placement: small, under the bar, on the line packing
/// gives it.
const BatteryCardPlacement defaultBatteryCardPlacement =
    BatteryCardPlacement(BatteryCardZone.bottom, BatteryCardSize.small);

/// The state of charge on a card stored before it was a field: medium, on the top
/// line's first place.
const BatteryCardPlacement legacyBatteryCardSoc =
    BatteryCardPlacement(BatteryCardZone.top, BatteryCardSize.medium, column: 0);

/// The first reading on a card stored without placements, and the shipped default:
/// medium, on the top line's last place.
const BatteryCardPlacement legacyBatteryCardHeadline = BatteryCardPlacement(
    BatteryCardZone.top, BatteryCardSize.medium, column: kBatteryCardTopColumns - 1);

/// The width of a line, in the units of [batteryCardRowUnits].
const int kBatteryCardRowUnits = 6;

/// How much of a line a reading of [size] takes: three small, two medium or one
/// large fill it. Independent of the value's width, which changes.
int batteryCardRowUnits(BatteryCardSize size) => switch (size) {
      BatteryCardSize.small => 2,
      BatteryCardSize.medium => 3,
      BatteryCardSize.large => 6,
    };

/// The line of every reading under the bar, in [ids]' order. A reading with a line
/// keeps it; one without joins the last line while it has room
/// ([kBatteryCardRowUnits]), else starts a new one. Lines are renumbered from 0
/// without gaps. Depends on sizes alone, never on values or screen.
Map<String, int> packBatteryCardRows(
    List<String> ids, BatteryCardPlacement Function(String id) placementOf) {
  final rows = <String, int>{};
  final used = <int, int>{};
  for (final id in ids) {
    final p = placementOf(id);
    if (p.row case final row?) {
      rows[id] = row;
      used[row] = (used[row] ?? 0) + batteryCardRowUnits(p.size);
    }
  }
  for (final id in ids) {
    final p = placementOf(id);
    if (p.row != null) continue;
    final units = batteryCardRowUnits(p.size);
    final last = used.isEmpty ? -1 : used.keys.reduce((a, b) => a > b ? a : b);
    final row = last >= 0 && used[last]! + units <= kBatteryCardRowUnits ? last : last + 1;
    rows[id] = row;
    used[row] = (used[row] ?? 0) + units;
  }
  final order = rows.values.toSet().toList()..sort();
  return {for (final e in rows.entries) e.key: order.indexOf(e.value)};
}

/// One stored placement: `<fieldId>=<zone>,<size>[,<n>]`, where `n` is the line
/// under the bar or the place in the top zone. A string, not an object key, for
/// the reason given at [encodeBatteryCardCondition].
String encodeBatteryCardPlacement(String fieldId, BatteryCardPlacement placement) {
  final index = placement.zone == BatteryCardZone.top ? placement.column : placement.row;
  return '$fieldId=${placement.zone.name},${placement.size.name}'
      '${index == null ? '' : ',$index'}';
}

/// The placements in [entries], leniently: an entry without `=`, field id or a
/// known zone *and* size is skipped. A missing or implausible line/place is left
/// null for the card to assign.
Map<String, BatteryCardPlacement> decodeBatteryCardPlacements(Iterable<String> entries) {
  final result = <String, BatteryCardPlacement>{};
  for (final entry in entries) {
    final sep = entry.lastIndexOf('=');
    if (sep <= 0) continue;
    final parts = entry.substring(sep + 1).split(',');
    if (parts.length != 2 && parts.length != 3) continue;
    final zone = decodeBatteryCardEnum(BatteryCardZone.values, parts[0]);
    final size = decodeBatteryCardEnum(BatteryCardSize.values, parts[1]);
    if (zone == null || size == null) continue;
    final index = parts.length == 3 ? int.tryParse(parts[2].trim()) : null;
    final id = entry.substring(0, sep);
    if (zone == BatteryCardZone.top) {
      result[id] = BatteryCardPlacement(zone, size,
          column: index != null && index >= 0 && index < kBatteryCardTopColumns ? index : null);
    } else {
      result[id] = BatteryCardPlacement(zone, size,
          row: index != null && index >= 0 && index < kDashboardFieldsMax ? index : null);
    }
  }
  return result;
}

/// What the bar shows: [path]'s value between [min] and [max]. Default: state of
/// charge, 0–100.
class BatteryCardBar {
  const BatteryCardBar({this.path = 'v/b/soc', this.min = 0, this.max = 100});

  final String path;
  final double min;
  final double max;

  /// The longest metric path a bar takes.
  static const int maxPathLength = 128;

  bool get isDefault => this == defaultBatteryCardBar;

  /// [value]'s share of the range, 0–1.
  double fraction(double value) => ((value - min) / (max - min)).clamp(0.0, 1.0);

  /// Null unless [path] is a plain metric path and [min] < [max], both finite.
  static BatteryCardBar? tryCreate(String path, double min, double max) {
    final p = path.trim();
    if (p.isEmpty ||
        p.length > maxPathLength ||
        p.startsWith('/') ||
        p.contains(RegExp(r'[\x00-\x20\x7f#+]'))) {
      return null;
    }
    if (!min.isFinite || !max.isFinite || min >= max) return null;
    return BatteryCardBar(path: p, min: min, max: max);
  }

  Map<String, dynamic> toJson() => {'path': path, 'min': min, 'max': max};

  /// Null for anything that is not a map of the stored shape and valid.
  static BatteryCardBar? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final path = json['path'];
    final min = json['min'];
    final max = json['max'];
    if (path is! String || min is! num || max is! num) return null;
    return tryCreate(path, min.toDouble(), max.toDouble());
  }

  @override
  bool operator ==(Object other) =>
      other is BatteryCardBar && other.path == path && other.min == min && other.max == max;

  @override
  int get hashCode => Object.hash(path, min, max);
}

const BatteryCardBar defaultBatteryCardBar = BatteryCardBar();

/// The value of [values] named [name] (trimmed), or null.
T? decodeBatteryCardEnum<T extends Enum>(List<T> values, Object? name) {
  if (name is! String) return null;
  final trimmed = name.trim();
  for (final v in values) {
    if (v.name == trimmed) return v;
  }
  return null;
}
