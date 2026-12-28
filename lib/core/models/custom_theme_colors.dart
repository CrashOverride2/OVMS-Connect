import 'dart:convert';
import 'package:material_ui/material_ui.dart';

/// The user's custom app theme colors, one instance per brightness. The
/// constructor defaults are the dark set, [lightDefaults] the light one.
class CustomAppThemeColors {
  final Color primary;
  final Color secondary;
  final Color accentHighlight;
  final Color scaffoldBackground;
  final Color surface;
  final Color onPrimary;
  final Color onSecondary;
  final Color onSurface;
  final Color error;
  final Color success;
  final Color warning;
  final Color info;
  final Color appBarBackground;
  final Color cardBackground;
  final Color bottomNavSelected;
  final Color bottomNavUnselected;

  const CustomAppThemeColors({
    this.primary = const Color(0xFF00D9FF),
    this.secondary = const Color(0xFFFF00FF),
    this.accentHighlight = const Color(0xFFBEF264),
    this.scaffoldBackground = const Color(0xFF0D0D0D),
    this.surface = const Color(0xFF1A1A2E),
    this.onPrimary = const Color(0xFF0D0D0D),
    this.onSecondary = const Color(0xFF0D0D0D),
    this.onSurface = const Color(0xFFFFFFFF),
    this.error = const Color(0xFFFF4757),
    this.success = const Color(0xFF4ADE80),
    this.warning = const Color(0xFFFBBF24),
    this.info = const Color(0xFF60A5FA),
    this.appBarBackground = const Color(0xFF1A1A2E),
    this.cardBackground = const Color(0xFF1A1A2E),
    this.bottomNavSelected = const Color(0xFF00D9FF),
    this.bottomNavUnselected = const Color(0xFF6B7280),
  });

  /// Its own palette: inverting the dark set gives muddy, low-contrast colors.
  static const CustomAppThemeColors lightDefaults = CustomAppThemeColors(
    primary: Color(0xFF0E7490),
    secondary: Color(0xFFBE185D),
    accentHighlight: Color(0xFF4D7C0F),
    scaffoldBackground: Color(0xFFF5F7FA),
    surface: Color(0xFFEDF1F6),
    onPrimary: Color(0xFFFFFFFF),
    onSecondary: Color(0xFFFFFFFF),
    onSurface: Color(0xFF0F172A),
    error: Color(0xFFB91C1C),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    info: Color(0xFF1D4ED8),
    appBarBackground: Color(0xFFFFFFFF),
    cardBackground: Color(0xFFFFFFFF),
    bottomNavSelected: Color(0xFF0E7490),
    bottomNavUnselected: Color(0xFF64748B),
  );

  static const CustomAppThemeColors darkDefaults = CustomAppThemeColors();

  static CustomAppThemeColors defaultsFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkDefaults : lightDefaults;

  CustomAppThemeColors copyWith({
    Color? primary,
    Color? secondary,
    Color? accentHighlight,
    Color? scaffoldBackground,
    Color? surface,
    Color? onPrimary,
    Color? onSecondary,
    Color? onSurface,
    Color? error,
    Color? success,
    Color? warning,
    Color? info,
    Color? appBarBackground,
    Color? cardBackground,
    Color? bottomNavSelected,
    Color? bottomNavUnselected,
  }) {
    return CustomAppThemeColors(
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      accentHighlight: accentHighlight ?? this.accentHighlight,
      scaffoldBackground: scaffoldBackground ?? this.scaffoldBackground,
      surface: surface ?? this.surface,
      onPrimary: onPrimary ?? this.onPrimary,
      onSecondary: onSecondary ?? this.onSecondary,
      onSurface: onSurface ?? this.onSurface,
      error: error ?? this.error,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      info: info ?? this.info,
      appBarBackground: appBarBackground ?? this.appBarBackground,
      cardBackground: cardBackground ?? this.cardBackground,
      bottomNavSelected: bottomNavSelected ?? this.bottomNavSelected,
      bottomNavUnselected: bottomNavUnselected ?? this.bottomNavUnselected,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'primary': primary.toARGB32(),
      'secondary': secondary.toARGB32(),
      'accentHighlight': accentHighlight.toARGB32(),
      'scaffoldBackground': scaffoldBackground.toARGB32(),
      'surface': surface.toARGB32(),
      'onPrimary': onPrimary.toARGB32(),
      'onSecondary': onSecondary.toARGB32(),
      'onSurface': onSurface.toARGB32(),
      'error': error.toARGB32(),
      'success': success.toARGB32(),
      'warning': warning.toARGB32(),
      'info': info.toARGB32(),
      'appBarBackground': appBarBackground.toARGB32(),
      'cardBackground': cardBackground.toARGB32(),
      'bottomNavSelected': bottomNavSelected.toARGB32(),
      'bottomNavUnselected': bottomNavUnselected.toARGB32(),
    };
  }

  /// Reads a stored set. Every key is optional and falls back to [fallback], so
  /// older or half-written files keep the rest of the theme.
  factory CustomAppThemeColors.fromJson(
    Map<String, dynamic> json, {
    CustomAppThemeColors fallback = darkDefaults,
  }) {
    Color pick(String key, Color fallbackColor) {
      final value = json[key];
      return value is int ? Color(value) : fallbackColor;
    }

    return CustomAppThemeColors(
      primary: pick('primary', fallback.primary),
      secondary: pick('secondary', fallback.secondary),
      accentHighlight: pick('accentHighlight', fallback.accentHighlight),
      scaffoldBackground:
          pick('scaffoldBackground', fallback.scaffoldBackground),
      surface: pick('surface', fallback.surface),
      onPrimary: pick('onPrimary', fallback.onPrimary),
      onSecondary: pick('onSecondary', fallback.onSecondary),
      onSurface: pick('onSurface', fallback.onSurface),
      error: pick('error', fallback.error),
      success: pick('success', fallback.success),
      warning: pick('warning', fallback.warning),
      info: pick('info', fallback.info),
      appBarBackground: pick('appBarBackground', fallback.appBarBackground),
      cardBackground: pick('cardBackground', fallback.cardBackground),
      bottomNavSelected: pick('bottomNavSelected', fallback.bottomNavSelected),
      bottomNavUnselected:
          pick('bottomNavUnselected', fallback.bottomNavUnselected),
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory CustomAppThemeColors.fromJsonString(
    String jsonString, {
    CustomAppThemeColors fallback = darkDefaults,
  }) {
    return CustomAppThemeColors.fromJson(
      jsonDecode(jsonString) as Map<String, dynamic>,
      fallback: fallback,
    );
  }
}

/// The user's custom map theme colors.
class CustomMapThemeColors {
  final Color background;
  final Color water;
  final Color landuse;
  final Color natural;
  final Color minorRoads;
  final Color majorRoads;
  final Color buildings;
  final Color boundaries;
  final Color roadLabels;
  final Color placeLabels;
  final Color countryLabels;

  const CustomMapThemeColors({
    this.background = const Color(0xFF0d1117),
    this.water = const Color(0xFF1e3a8a),
    this.landuse = const Color(0xFF161b22),
    this.natural = const Color(0xFF161b22),
    this.minorRoads = const Color(0xFF4b5563),
    this.majorRoads = const Color(0xFF6b7280),
    this.buildings = const Color(0xFF22282f),
    this.boundaries = const Color(0xFF39FF14),
    this.roadLabels = const Color(0xFF8b949e),
    this.placeLabels = const Color(0xFFc9d1d9),
    this.countryLabels = const Color(0xFFFFF01F),
  });

  static const CustomMapThemeColors darkDefaults = CustomMapThemeColors();

  /// Positron-like: pale land, no neon. The dark set inverted would render roads
  /// darker than buildings.
  static const CustomMapThemeColors lightDefaults = CustomMapThemeColors(
    background: Color(0xFFFAFAF8),
    water: Color(0xFFBFDCEA),
    landuse: Color(0xFFF0F1EC),
    natural: Color(0xFFE3EEDC),
    minorRoads: Color(0xFFCFCFCF),
    majorRoads: Color(0xFFA8A8A8),
    buildings: Color(0xFFE4E2DD),
    boundaries: Color(0xFF9A9A9A),
    roadLabels: Color(0xFF555555),
    placeLabels: Color(0xFF333333),
    countryLabels: Color(0xFF7A5C00),
  );

  static CustomMapThemeColors defaultsFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkDefaults : lightDefaults;

  CustomMapThemeColors copyWith({
    Color? background,
    Color? water,
    Color? landuse,
    Color? natural,
    Color? minorRoads,
    Color? majorRoads,
    Color? buildings,
    Color? boundaries,
    Color? roadLabels,
    Color? placeLabels,
    Color? countryLabels,
  }) {
    return CustomMapThemeColors(
      background: background ?? this.background,
      water: water ?? this.water,
      landuse: landuse ?? this.landuse,
      natural: natural ?? this.natural,
      minorRoads: minorRoads ?? this.minorRoads,
      majorRoads: majorRoads ?? this.majorRoads,
      buildings: buildings ?? this.buildings,
      boundaries: boundaries ?? this.boundaries,
      roadLabels: roadLabels ?? this.roadLabels,
      placeLabels: placeLabels ?? this.placeLabels,
      countryLabels: countryLabels ?? this.countryLabels,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'background': background.toARGB32(),
      'water': water.toARGB32(),
      'landuse': landuse.toARGB32(),
      'natural': natural.toARGB32(),
      'minorRoads': minorRoads.toARGB32(),
      'majorRoads': majorRoads.toARGB32(),
      'buildings': buildings.toARGB32(),
      'boundaries': boundaries.toARGB32(),
      'roadLabels': roadLabels.toARGB32(),
      'placeLabels': placeLabels.toARGB32(),
      'countryLabels': countryLabels.toARGB32(),
    };
  }

  factory CustomMapThemeColors.fromJson(
    Map<String, dynamic> json, {
    CustomMapThemeColors fallback = darkDefaults,
  }) {
    Color pick(String key, Color fallbackColor) {
      final value = json[key];
      return value is int ? Color(value) : fallbackColor;
    }

    return CustomMapThemeColors(
      background: pick('background', fallback.background),
      water: pick('water', fallback.water),
      landuse: pick('landuse', fallback.landuse),
      natural: pick('natural', fallback.natural),
      minorRoads: pick('minorRoads', fallback.minorRoads),
      majorRoads: pick('majorRoads', fallback.majorRoads),
      buildings: pick('buildings', fallback.buildings),
      boundaries: pick('boundaries', fallback.boundaries),
      roadLabels: pick('roadLabels', fallback.roadLabels),
      placeLabels: pick('placeLabels', fallback.placeLabels),
      countryLabels: pick('countryLabels', fallback.countryLabels),
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory CustomMapThemeColors.fromJsonString(
    String jsonString, {
    CustomMapThemeColors fallback = darkDefaults,
  }) {
    return CustomMapThemeColors.fromJson(
      jsonDecode(jsonString) as Map<String, dynamic>,
      fallback: fallback,
    );
  }

  /// `#rrggbb` for the map theme JSON; alpha is dropped.
  static String colorToHex(Color color) {
    final rgb = color.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0')}';
  }
}

extension ColorToARGB on Color {
  int toARGB32() {
    return (a * 255).toInt() << 24 |
           (r * 255).toInt() << 16 |
           (g * 255).toInt() << 8 |
           (b * 255).toInt();
  }
}
