import 'package:material_ui/material_ui.dart';

/// The icon in front of the state of charge on the dashboard's battery card.
///
/// Persisted by key, never by codepoint: the tree-shaker drops glyphs it cannot
/// see, so every one is a `const` in [batteryCardIconFor].

/// Follows the car's state: a pulsing bolt while charging, arrows while generating,
/// a car while driving, a battery otherwise.
const String batteryCardIconAuto = 'auto';

/// Every key the picker offers, [batteryCardIconAuto] first. Also the backup's
/// `allowed` set, so a restored key can always be drawn.
const List<String> batteryCardIconKeys = [
  batteryCardIconAuto,
  'battery_charging',
  'battery_full',
  'battery_std',
  'battery_5_bar',
  'battery_3_bar',
  'battery_saver',
  'bolt',
  'electric_bolt',
  'power',
  'ev_station',
  'electric_car',
  'car',
  'electric_moped',
  'electric_scooter',
  'electric_bike',
  'eco',
  'energy_leaf',
  'speed',
];

/// The glyph behind [key]; null for [batteryCardIconAuto] and unknown keys, when
/// the card follows the car's state.
IconData? batteryCardIconFor(String key) => switch (key) {
      'battery_charging' => Icons.battery_charging_full_outlined,
      'battery_full' => Icons.battery_full_outlined,
      'battery_std' => Icons.battery_std_outlined,
      'battery_5_bar' => Icons.battery_5_bar_outlined,
      'battery_3_bar' => Icons.battery_3_bar_outlined,
      'battery_saver' => Icons.battery_saver_outlined,
      'bolt' => Icons.bolt_rounded,
      'electric_bolt' => Icons.electric_bolt_outlined,
      'power' => Icons.power_outlined,
      'ev_station' => Icons.ev_station_outlined,
      'electric_car' => Icons.electric_car_outlined,
      'car' => Icons.directions_car_filled_outlined,
      'electric_moped' => Icons.electric_moped_outlined,
      'electric_scooter' => Icons.electric_scooter_outlined,
      'electric_bike' => Icons.electric_bike_outlined,
      'eco' => Icons.eco_outlined,
      'energy_leaf' => Icons.energy_savings_leaf_outlined,
      'speed' => Icons.speed_outlined,
      _ => null,
    };
