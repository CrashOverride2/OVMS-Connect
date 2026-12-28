import 'package:material_ui/material_ui.dart';

/// The map-marker glyphs a user can pick for a vehicle.
///
/// Must be `const IconData`, listed here: the icon tree-shaker keeps only
/// codepoints it sees in const instances, and a glyph reached through the stored
/// [Vehicle.mapIconCodepoint] alone would be missing in a release build.
const List<IconData> vehicleMapIcons = [
  // Electric cars
  Icons.electric_car,
  Icons.directions_car_filled,
  Icons.directions_car,
  // Motorcycles & scooters
  Icons.two_wheeler,
  Icons.moped,
  Icons.electric_scooter,
  Icons.electric_moped,
  // Bicycles
  Icons.electric_bike,
  Icons.directions_bike,
  // Vans / light commercial
  Icons.local_shipping,
];

/// The marker shown for a vehicle that has never picked one.
const IconData defaultVehicleMapIcon = Icons.directions_car;

/// Hex form of [icon], as stored in `Vehicle.mapIconCodepoint`.
String vehicleMapIconToHex(IconData icon) => icon.codePoint.toRadixString(16);

/// A stored `Vehicle.mapIconCodepoint` as its catalog entry. Null when empty,
/// unparseable or no longer offered; the caller then uses its own default.
IconData? vehicleMapIconFromHex(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final codePoint = int.tryParse(hex, radix: 16);
  if (codePoint == null) return null;
  for (final icon in vehicleMapIcons) {
    if (icon.codePoint == codePoint) return icon;
  }
  return null;
}

/// Hex form of [color], as stored in `Vehicle.mapIconColor`: six lowercase digits,
/// `rrggbb`. No alpha, a marker is always opaque.
String vehicleMapIconColorToHex(Color color) =>
    (color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');

/// A stored `Vehicle.mapIconColor` as a [Color]. Null when unset or not six hex
/// digits; the caller then uses the map theme's marker color.
Color? vehicleMapIconColorFromHex(String? hex) {
  if (hex == null || !isVehicleMapIconColorHex(hex)) return null;
  return Color(0xFF000000 | int.parse(hex, radix: 16));
}

final RegExp _sixHexDigits = RegExp(r'^[0-9a-fA-F]{6}$');

/// Whether [value] is six hex digits, the form [vehicleMapIconColorToHex] writes.
/// The backup restore refuses anything else.
bool isVehicleMapIconColorHex(String value) => _sixHexDigits.hasMatch(value);
