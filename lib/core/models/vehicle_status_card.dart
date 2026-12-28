import 'package:ovms_connect/core/models/custom_metric_style.dart';
import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';
import 'package:ovms_connect/core/utils/battery_card_icons.dart';

/// The editor's id for the bar. Never a field id: the config drops ids starting
/// with `#`.
const String batteryCardBarElement = '#bar';

/// What the dashboard's vehicle status card shows: its readings in order with place
/// and size (`BatteryCardPlacement`), visible states and custom metric styles, the
/// state-of-charge icon ([batteryCardSocField]) and the bar.
///
/// Per vehicle (`Vehicle.statusCard`), else the app-wide
/// `AppSettingsProvider.statusCardDefault`. Immutable and compared by value, so a
/// `select` rebuilds only on a change.
///
/// Every constructor normalises: at most [kDashboardFieldsMax] fields without
/// duplicates or editor ids (`#…`), an icon the picker offers, and conditions,
/// placements and styles only for listed fields. Only conditions and placements
/// that differ from [defaultBatteryCardStates] and [defaultBatteryCardPlacement]
/// are kept.
class VehicleStatusCardConfig {
  final List<String> fields;
  final String icon;
  final Map<String, Set<BatteryCardState>> _conditions;
  final Map<String, BatteryCardPlacement> _placements;

  /// What the bar shows: the state of charge or a chosen metric, between a minimum
  /// and a maximum.
  final BatteryCardBar bar;

  /// Custom metric path → how the user wants it shown.
  final Map<String, CustomMetricStyle> customMetrics;

  VehicleStatusCardConfig._(this.fields, this.icon, this._conditions, this._placements,
      this.bar, this.customMetrics);

  /// Null [placements] is a card stored without them, and the shipped default: the
  /// state of charge medium at the left end of the top line, the first other
  /// reading as headline at its right end ([legacyBatteryCardHeadline]).
  factory VehicleStatusCardConfig({
    Iterable<String> fields = defaultBatteryCardFields,
    String icon = batteryCardIconAuto,
    Map<String, Set<BatteryCardState>> conditions = const {},
    Map<String, BatteryCardPlacement>? placements,
    BatteryCardBar bar = defaultBatteryCardBar,
    Map<String, CustomMetricStyle> customMetrics = const {},
  }) {
    final kept = <String>[];
    for (final id in fields) {
      if (kept.length == kDashboardFieldsMax) break;
      if (id.isNotEmpty && !id.startsWith('#') && !kept.contains(id)) kept.add(id);
    }
    final keptConditions = <String, Set<BatteryCardState>>{};
    for (final id in kept) {
      final states = conditions[id];
      if (states == null || states.isEmpty || _isDefault(id, states)) continue;
      keptConditions[id] = Set.unmodifiable(states);
    }
    final headline = kept.where((id) => id != batteryCardSocField).firstOrNull;
    final givenPlacements = placements ??
        {
          if (kept.contains(batteryCardSocField)) batteryCardSocField: legacyBatteryCardSoc,
          if (headline != null) headline: legacyBatteryCardHeadline,
        };
    // The top line has fixed places. A reading keeps its place while it is free;
    // those without one fill the free places from the right end, and what does not
    // fit goes under the bar.
    final columns = <String, int>{};
    final taken = <int>{};
    BatteryCardPlacement raw(String id) => givenPlacements[id] ?? defaultBatteryCardPlacement;
    final tops = [for (final id in kept) if (raw(id).zone == BatteryCardZone.top) id];
    for (final id in tops) {
      final c = raw(id).column;
      if (c != null && taken.add(c)) columns[id] = c;
    }
    final unplaced = [for (final id in tops) if (!columns.containsKey(id)) id];
    final free = [for (var c = 0; c < kBatteryCardTopColumns; c++) if (!taken.contains(c)) c];
    final skip = free.length > unplaced.length ? free.length - unplaced.length : 0;
    for (var i = 0; i < unplaced.length && skip + i < free.length; i++) {
      columns[unplaced[i]] = free[skip + i];
    }
    BatteryCardPlacement given(String id) {
      final p = raw(id);
      if (p.zone == BatteryCardZone.top && !columns.containsKey(id)) {
        return BatteryCardPlacement(BatteryCardZone.bottom, p.size);
      }
      return p.zone == BatteryCardZone.top ? p : BatteryCardPlacement(p.zone, p.size, row: p.row);
    }
    // Assign and store the line of every reading under the bar here, so the lines
    // never depend on what the card currently shows.
    final rows = packBatteryCardRows(
        [for (final id in kept) if (given(id).zone == BatteryCardZone.bottom) id], given);
    final keptPlacements = <String, BatteryCardPlacement>{
      for (final id in kept)
        if (rows[id] case final row?)
          id: BatteryCardPlacement(BatteryCardZone.bottom, given(id).size, row: row)
        else if (columns[id] case final column?)
          id: BatteryCardPlacement(BatteryCardZone.top, given(id).size, column: column),
    };
    return VehicleStatusCardConfig._(
      List.unmodifiable(kept),
      batteryCardIconKeys.contains(icon) ? icon : batteryCardIconAuto,
      Map.unmodifiable(keptConditions),
      Map.unmodifiable(keptPlacements),
      bar,
      Map.unmodifiable(customMetricsForFields(customMetrics, kept)),
    );
  }

  /// A card as stored. With [socIsField] false it predates the state of charge as a
  /// field and always showed it, so it is put in front of the fields at [socSize] on
  /// the top line's first place, unless already listed.
  factory VehicleStatusCardConfig.stored({
    required bool socIsField,
    Iterable<String> fields = defaultBatteryCardFields,
    String icon = batteryCardIconAuto,
    Map<String, Set<BatteryCardState>> conditions = const {},
    Map<String, BatteryCardPlacement>? placements,
    BatteryCardSize? socSize,
    BatteryCardBar bar = defaultBatteryCardBar,
    Map<String, CustomMetricStyle> customMetrics = const {},
  }) {
    var list = fields.toList();
    var placed = placements;
    if (!socIsField && !list.contains(batteryCardSocField)) {
      final soc = BatteryCardPlacement(BatteryCardZone.top, socSize ?? BatteryCardSize.medium,
          column: 0);
      final headline = list.where((id) => !id.startsWith('#')).firstOrNull;
      placed = placed == null
          ? {if (headline != null) headline: legacyBatteryCardHeadline, batteryCardSocField: soc}
          : {...placed, batteryCardSocField: soc};
      list = [batteryCardSocField, ...list];
    }
    return VehicleStatusCardConfig(
      fields: list,
      icon: icon,
      conditions: conditions,
      placements: placed,
      bar: bar,
      customMetrics: customMetrics,
    );
  }

  static bool _isDefault(String id, Set<BatteryCardState> states) {
    final defaults = defaultBatteryCardStates(id);
    return states.length == defaults.length && states.containsAll(defaults);
  }

  VehicleStatusCardConfig _copy({
    Iterable<String>? fields,
    String? icon,
    Map<String, Set<BatteryCardState>>? conditions,
    Map<String, BatteryCardPlacement>? placements,
    BatteryCardBar? bar,
    Map<String, CustomMetricStyle>? customMetrics,
  }) =>
      VehicleStatusCardConfig(
        fields: fields ?? this.fields,
        icon: icon ?? this.icon,
        conditions: conditions ?? _conditions,
        placements: placements ?? _placements,
        bar: bar ?? this.bar,
        customMetrics: customMetrics ?? this.customMetrics,
      );

  /// The states [fieldId] is shown in.
  Set<BatteryCardState> statesFor(String fieldId) =>
      _conditions[fieldId] ?? defaultBatteryCardStates(fieldId);

  /// Place and size of [fieldId].
  BatteryCardPlacement placementFor(String fieldId) =>
      _placements[fieldId] ?? defaultBatteryCardPlacement;

  /// The fields in [zone], in their order.
  List<String> fieldsIn(BatteryCardZone zone) =>
      [for (final id in fields) if (placementFor(id).zone == zone) id];

  /// Number of lines under the bar.
  int get rowCount {
    var count = 0;
    for (final id in fields) {
      final row = placementFor(id).row;
      if (row != null && row >= count) count = row + 1;
    }
    return count;
  }

  /// The readings on line [row] under the bar, in their order.
  List<String> fieldsInRow(int row) =>
      [for (final id in fields) if (placementFor(id).row == row) id];

  /// The top line's places: a field id each, or null for an empty one.
  List<String?> get topColumns {
    final result = List<String?>.filled(kBatteryCardTopColumns, null);
    for (final id in fields) {
      if (placementFor(id).column case final c?) result[c] = id;
    }
    return result;
  }

  /// Whether the top line has a place left for a reading.
  bool get hasFreeTopColumn => topColumns.contains(null);

  /// The conditions that differ from their default, one
  /// `encodeBatteryCardCondition` entry per field, in field order.
  List<String> get encodedConditions => [
        for (final id in fields)
          if (_conditions[id] case final states?) encodeBatteryCardCondition(id, states),
      ];

  /// The placements that differ from the default, one `encodeBatteryCardPlacement`
  /// entry per field, in field order; every reading under the bar is among them,
  /// with its line. An empty list (a card without readings) must be stored as such:
  /// an absent key reads as a legacy card.
  List<String> get encodedPlacements => [
        for (final id in fields)
          if (_placements[id] case final p?) encodeBatteryCardPlacement(id, p),
      ];

  /// The custom metric styles as stored, in field order.
  List<Map<String, dynamic>> get encodedCustomMetrics =>
      encodeCustomMetrics(customMetrics, fields);

  /// A removed field loses its condition, placement and style; an added one starts
  /// small under the bar, on the last line if it has room.
  VehicleStatusCardConfig withFields(Iterable<String> next) => _copy(fields: next);

  /// An empty set is ignored: a field shown in no state belongs off the card.
  VehicleStatusCardConfig withStates(String fieldId, Set<BatteryCardState> states) =>
      states.isEmpty ? this : _copy(conditions: {..._conditions, fieldId: states});

  /// A key the picker does not offer is ignored.
  VehicleStatusCardConfig withIcon(String key) =>
      batteryCardIconKeys.contains(key) ? _copy(icon: key) : this;

  /// A field that is not on the card is ignored.
  VehicleStatusCardConfig withPlacement(String fieldId, BatteryCardPlacement placement) =>
      fields.contains(fieldId) ? _copy(placements: {..._placements, fieldId: placement}) : this;

  /// Moves [fieldId] into [zone], keeping its size. Under the bar: in front of
  /// [before], or to the end of line [row] (a new last line when [row] is null or
  /// past the last). In the top zone: onto place [column], [before]'s or the first
  /// free one, by [placeInTop].
  VehicleStatusCardConfig moveField(String fieldId, BatteryCardZone zone,
      {String? before, int? row, int? column}) {
    if (zone == BatteryCardZone.top) {
      final target = column ??
          (before == null ? null : topColumns.indexOf(before)) ??
          topColumns.indexOf(null);
      return target < 0 ? this : placeInTop(fieldId, target);
    }
    if (!fields.contains(fieldId) || fieldId == before) return this;
    final next = [...fields]..remove(fieldId);
    final at = before == null ? -1 : next.indexOf(before);
    final size = placementFor(fieldId).size;
    final beforeRow = at >= 0 ? placementFor(before!).row : null;
    final target = beforeRow ?? (row != null && row < rowCount ? row : rowCount);
    if (at >= 0 && beforeRow != null) {
      next.insert(at, fieldId);
    } else {
      var end = next.lastIndexWhere((f) => placementFor(f).row == target);
      if (end < 0) end = next.lastIndexWhere((f) => placementFor(f).zone == zone);
      next.insert(end + 1, fieldId);
    }
    return _copy(
      fields: next,
      placements: {..._placements, fieldId: BatteryCardPlacement(zone, size, row: target)},
    );
  }

  /// Puts [fieldId] on place [column] of the top line. The occupant takes the place
  /// [fieldId] came from, on the top line or under the bar.
  VehicleStatusCardConfig placeInTop(String fieldId, int column) {
    if (column < 0 || column >= kBatteryCardTopColumns) return this;
    if (!fields.contains(fieldId)) return this;
    final occupant = topColumns[column];
    if (occupant == fieldId) return this;
    final mine = placementFor(fieldId);
    final placements = {
      ..._placements,
      fieldId: BatteryCardPlacement(BatteryCardZone.top, mine.size, column: column),
    };
    var next = fields;
    if (occupant != null) {
      if (mine.column case final from?) {
        placements[occupant] = placementFor(occupant).copyWithColumn(from);
      } else {
        // The occupant goes down to the reading's line, in its spot there.
        placements[occupant] =
            BatteryCardPlacement(BatteryCardZone.bottom, placementFor(occupant).size, row: mine.row);
        next = [...fields];
        final a = next.indexOf(fieldId);
        final b = next.indexOf(occupant);
        next[a] = occupant;
        next[b] = fieldId;
      }
    }
    return _copy(fields: next, placements: placements);
  }

  /// Puts [fieldId] at the end of line [row] under the bar; a [row] past the last is
  /// a new line.
  VehicleStatusCardConfig withRow(String fieldId, int row) =>
      moveField(fieldId, BatteryCardZone.bottom, row: row);

  /// Moves [elementId] one step left (negative [delta]) or right, swapping with its
  /// neighbour: the adjacent place on the top line, the adjacent reading on a line
  /// under the bar. No-op at the end.
  VehicleStatusCardConfig shiftInZone(String elementId, int delta) {
    final step = delta < 0 ? -1 : 1;
    final column = placementFor(elementId).column;
    if (column != null) return placeInTop(elementId, column + step);
    final row = placementFor(elementId).row;
    if (row == null) return this;
    final line = fieldsInRow(row);
    final i = line.indexOf(elementId);
    final j = i + step;
    if (i < 0 || j < 0 || j >= line.length) return this;
    final next = [...fields];
    final a = next.indexOf(elementId);
    final b = next.indexOf(line[j]);
    next[a] = line[j];
    next[b] = elementId;
    return _copy(fields: next);
  }

  VehicleStatusCardConfig withBar(BatteryCardBar bar) => _copy(bar: bar);

  /// An empty style resets the metric to its defaults.
  VehicleStatusCardConfig withCustomMetric(String fieldId, CustomMetricStyle style) =>
      _copy(customMetrics: {...customMetrics, fieldId: style});

  /// The stored form. Conditions and placements are strings and styles carry the path
  /// as a value, never a key, for the reason given at [encodeBatteryCardCondition].
  Map<String, dynamic> toJson() => {
        'fields': fields,
        'icon': icon,
        'conditions': encodedConditions,
        'layout': encodedPlacements,
        // Marks that a card without the state of charge is the user's choice, not a
        // legacy card (see [stored]).
        'socField': true,
        'bar': bar.toJson(),
        'customMetrics': encodedCustomMetrics,
      };

  /// Null for anything that is not a map of the stored shape. Within it, entries of
  /// the wrong type are dropped, an unknown icon becomes [batteryCardIconAuto], a
  /// missing field list the default, a missing layout the legacy one.
  static VehicleStatusCardConfig? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final fields = json['fields'];
    final icon = json['icon'];
    final conditions = json['conditions'];
    final layout = json['layout'];
    final customMetrics = json['customMetrics'];
    return VehicleStatusCardConfig.stored(
      socIsField: json['socField'] == true,
      fields: fields is List ? fields.whereType<String>() : defaultBatteryCardFields,
      icon: icon is String ? icon : batteryCardIconAuto,
      conditions: conditions is List
          ? decodeBatteryCardConditions(conditions.whereType<String>())
          : const {},
      placements: layout is List ? decodeBatteryCardPlacements(layout.whereType<String>()) : null,
      socSize: decodeBatteryCardEnum(BatteryCardSize.values, json['socSize']),
      bar: BatteryCardBar.tryFromJson(json['bar']) ?? defaultBatteryCardBar,
      customMetrics: customMetrics is List ? decodeCustomMetrics(customMetrics) : const {},
    );
  }

  /// Why [json] cannot be taken from a backup, or null. The backup refuses what
  /// [tryFromJson] would silently repair.
  static DashboardConfigProblem? problemIn(Object? json) {
    if (json is! Map) return DashboardConfigProblem.wrongType;
    final fields = json['fields'];
    final icon = json['icon'];
    final conditions = json['conditions'];
    final layout = json['layout'];
    final socSize = json['socSize'];
    if (fields is! List || fields.any((f) => f is! String)) return DashboardConfigProblem.wrongType;
    if (icon != null && icon is! String) return DashboardConfigProblem.wrongType;
    if (conditions != null && (conditions is! List || conditions.any((c) => c is! String))) {
      return DashboardConfigProblem.wrongType;
    }
    if (layout != null && (layout is! List || layout.any((c) => c is! String))) {
      return DashboardConfigProblem.wrongType;
    }
    if (socSize != null && socSize is! String) return DashboardConfigProblem.wrongType;
    final socField = json['socField'];
    if (socField != null && socField is! bool) return DashboardConfigProblem.wrongType;
    final bar = json['bar'];
    if (bar != null && bar is! Map) return DashboardConfigProblem.wrongType;
    if (bar != null && BatteryCardBar.tryFromJson(bar) == null) {
      return DashboardConfigProblem.outOfRange;
    }
    final styles = customMetricsProblem(json['customMetrics'], kDashboardFieldsMax);
    if (styles == DashboardConfigProblem.wrongType) return styles;
    if (fields.length > kDashboardFieldsMax) return DashboardConfigProblem.outOfRange;
    if (conditions is List && conditions.length > kDashboardFieldsMax) {
      return DashboardConfigProblem.outOfRange;
    }
    if (layout is List && layout.length > kDashboardFieldsMax) {
      return DashboardConfigProblem.outOfRange;
    }
    if (socSize is String && decodeBatteryCardEnum(BatteryCardSize.values, socSize) == null) {
      return DashboardConfigProblem.outOfRange;
    }
    if (icon is String && !batteryCardIconKeys.contains(icon)) {
      return DashboardConfigProblem.outOfRange;
    }
    return styles;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! VehicleStatusCardConfig ||
        other.icon != icon ||
        other.bar != bar) {
      return false;
    }
    if (other.fields.length != fields.length) return false;
    for (var i = 0; i < fields.length; i++) {
      if (other.fields[i] != fields[i]) return false;
    }
    if (other._conditions.length != _conditions.length) return false;
    for (final entry in _conditions.entries) {
      final theirs = other._conditions[entry.key];
      if (theirs == null ||
          theirs.length != entry.value.length ||
          !theirs.containsAll(entry.value)) {
        return false;
      }
    }
    if (other._placements.length != _placements.length) return false;
    for (final entry in _placements.entries) {
      if (other._placements[entry.key] != entry.value) return false;
    }
    if (other.customMetrics.length != customMetrics.length) return false;
    for (final entry in customMetrics.entries) {
      if (other.customMetrics[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
      icon,
      bar,
      Object.hashAll(fields),
      Object.hashAll(encodedConditions),
      Object.hashAll(encodedPlacements),
      Object.hashAll(customMetrics.entries.map((e) => Object.hash(e.key, e.value))));
}
