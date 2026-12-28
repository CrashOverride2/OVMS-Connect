import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/vehicle_map_icons.dart';

/// Color of the vehicle marker for the active map theme.
///
/// A color picked for [vehicle] wins over every theme. Otherwise the raster OSM
/// map uses the app's accent, and each vector theme a color readable against
/// its background.
Color vehicleMarkerColor(
  AppSettingsProvider settings, {
  required bool isOsm,
  required Brightness brightness,
  Vehicle? vehicle,
}) {
  final own = vehicleMapIconColorFromHex(vehicle?.mapIconColor);
  if (own != null) return own;
  if (isOsm) return AppColors.accentSecondary;
  return switch (settings.mapStyleFor(brightness)) {
    MapStyleType.karto => Colors.white,
    MapStyleType.blueprint => AppColors.accentPrimary,
    MapStyleType.eightBitNight => AppColors.accentHighlight,
    MapStyleType.darkMatter => AppColors.accentSecondary,
    MapStyleType.positron => AppColors.accentSecondary,
    MapStyleType.voyager => const Color(0xFF7B1FA2),
    MapStyleType.sepia => const Color(0xFF8E2222),
    // The boundary color is the custom map's slot meant to stand out against
    // the background.
    MapStyleType.custom =>
      settings.customMapThemeColorsFor(brightness).boundaries,
  };
}
