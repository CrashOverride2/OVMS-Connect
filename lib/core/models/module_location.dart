/// One entry of the module's `locations` parameter: a named circle and what the
/// module does on entering or leaving it.
///
/// Stored form, as `OvmsLocation::Store` writes it:
/// `lat,lon,radius[;enter|leave:action:params]…`, radius in metres. Written whole
/// through `config set locations`, because the shell's `location set` overwrites
/// the value *without* its actions.
class ModuleLocation {
  const ModuleLocation({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.radius = defaultRadius,
    this.actions = const [],
  });

  /// The firmware's `LOCATION_DEFRADIUS`, in metres.
  static const int defaultRadius = 100;

  final String name;
  final double latitude;
  final double longitude;

  /// Metres.
  final int radius;
  final List<LocationAction> actions;

  ModuleLocation copyWith({
    String? name,
    double? latitude,
    double? longitude,
    int? radius,
    List<LocationAction>? actions,
  }) =>
      ModuleLocation(
        name: name ?? this.name,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        radius: radius ?? this.radius,
        actions: actions ?? this.actions,
      );

  /// The value for `config set locations <name> …`, with six decimals as the
  /// firmware writes them.
  String encode() {
    final buffer = StringBuffer(
        '${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)},$radius');
    for (final action in actions) {
      buffer.write(';${action.encode()}');
    }
    return buffer.toString();
  }

  /// Reads one stored value; null when invalid. The firmware lists such entries as
  /// invalid rather than dropping them, and so does the app.
  static ModuleLocation? decode(String name, String value) {
    final parts = value.split(';');
    final head = parts.first.split(',');
    if (head.length < 2) return null;
    final lat = double.tryParse(head[0].trim());
    final lon = double.tryParse(head[1].trim());
    if (lat == null || lon == null) return null;
    final radius =
        head.length > 2 ? int.tryParse(head[2].trim()) ?? defaultRadius : defaultRadius;
    final actions = <LocationAction>[];
    for (final raw in parts.skip(1)) {
      final action = LocationAction.decode(raw.trim());
      if (action == null) return null;
      actions.add(action);
    }
    return ModuleLocation(
      name: name,
      latitude: lat,
      longitude: lon,
      radius: radius,
      actions: actions,
    );
  }
}

enum LocationActionKind { homelink, notify, acc }

/// `enter:homelink:1`, `leave:notify:Left home`, `enter:acc:profile`.
class LocationAction {
  const LocationAction({
    required this.enter,
    required this.kind,
    required this.params,
  });

  /// True on entering the circle, false on leaving it.
  final bool enter;
  final LocationActionKind kind;

  /// The homelink button (`1`–`3`, optionally `,<ms>`), the notification text or
  /// the ACC profile.
  final String params;

  String encode() =>
      '${enter ? 'enter' : 'leave'}:${kind.name}:$params';

  static LocationAction? decode(String raw) {
    final match = RegExp(r'^(enter|leave):([a-z]+):(.*)$', caseSensitive: false)
        .firstMatch(raw);
    if (match == null) return null;
    final kind = switch (match.group(2)!.toLowerCase()) {
      'homelink' => LocationActionKind.homelink,
      'notify' => LocationActionKind.notify,
      'acc' => LocationActionKind.acc,
      _ => null,
    };
    if (kind == null) return null;
    return LocationAction(
      enter: match.group(1)!.toLowerCase() == 'enter',
      kind: kind,
      params: match.group(3)!,
    );
  }
}

/// Every stored location, valid or not, from `config list locations`.
({List<ModuleLocation> valid, List<String> invalid}) decodeLocations(
    Map<String, String> instances) {
  final valid = <ModuleLocation>[];
  final invalid = <String>[];
  for (final entry in instances.entries) {
    final location = ModuleLocation.decode(entry.key, entry.value);
    if (location == null) {
      invalid.add(entry.key);
    } else {
      valid.add(location);
    }
  }
  valid.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return (valid: valid, invalid: invalid);
}

/// The answer of `location status`: the module's position and the locations it is
/// inside.
class ModuleLocationStatus {
  const ModuleLocationStatus({
    this.latitude,
    this.longitude,
    required this.gpsLock,
    required this.active,
    required this.raw,
  });

  final double? latitude;
  final double? longitude;
  final bool gpsLock;
  final List<String> active;
  final String raw;
}

ModuleLocationStatus parseLocationStatus(String output) {
  final at = RegExp(r'Currently at (-?[\d.]+),(-?[\d.]+)').firstMatch(output);
  final active = <String>[];
  final activeLine = RegExp(r'Active locations:(.*)').firstMatch(output);
  if (activeLine != null) {
    active.addAll(activeLine.group(1)!.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty));
  }
  return ModuleLocationStatus(
    latitude: at == null ? null : double.tryParse(at.group(1)!),
    longitude: at == null ? null : double.tryParse(at.group(2)!),
    gpsLock: !output.contains('without GPS lock'),
    active: active,
    raw: output.trim(),
  );
}
