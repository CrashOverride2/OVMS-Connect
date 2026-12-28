import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/theme/app_palette.dart';
import 'package:ovms_connect/core/theme/app_themes.dart';

/// Role-named access to the palette of the theme on screen.
///
/// **Prefer [of] in widget code.** The static getters are for code without a
/// `BuildContext` (formatters, marker builders, chart painters). They are
/// correct while [current] is in sync, which `AppPaletteScope` ensures for
/// everything below it.
class AppColors {
  const AppColors._();

  static AppPalette _current = AppThemes.defaultDarkPalette;

  /// The palette of the theme currently rendered.
  static AppPalette get current => _current;

  /// Points the static getters at [palette]. Must run before any descendant
  /// builds, on every theme or brightness change; `AppPaletteScope` does it.
  static void applyGlobal(AppPalette palette) => _current = palette;

  /// The enclosing theme's palette, or [current] for a `ThemeData` built
  /// outside the app (tests, a bare `Theme`).
  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>() ?? _current;

  // Surfaces
  static Color get surfaceBase => _current.surfaceBase;
  static Color get surfaceElevated => _current.surfaceElevated;
  static Color get surfaceInput => _current.surfaceInput;
  static Color get surfaceSubtle => _current.surfaceSubtle;
  static Color get scrim => _current.scrim;
  static Color get shadow => _current.shadow;
  static Color get chartGridline => _current.chartGridline;

  // Accents
  static Color get accentPrimary => _current.accentPrimary;
  static Color get accentSecondary => _current.accentSecondary;
  static Color get accentHighlight => _current.accentHighlight;
  static Color get onAccentPrimary => _current.onAccentPrimary;
  static Color get onAccentSecondary => _current.onAccentSecondary;

  // Semantic accents
  static Color get success => _current.success;
  static Color get warning => _current.warning;
  static Color get danger => _current.danger;
  static Color get info => _current.info;

  // Text
  static Color get textPrimary => _current.textPrimary;
  static Color get textSecondary => _current.textSecondary;
  static Color get textTertiary => _current.textTertiary;
  static Color get textOnAccent => _current.onAccentPrimary;

  // Console
  static Color get consolePrompt => _current.consolePrompt;
  static Color get consoleTextSent => _current.consoleTextSent;
  static Color get consoleTextReceived => _current.consoleTextReceived;
  static Color get consoleTextError => _current.consoleTextError;
  static Color get consoleIcon => _current.consoleIcon;
  static Color get consoleIconDisabled => _current.consoleIconDisabled;

  // Specific UI elements
  static Color get appBarTitle => _current.appBarTitle;
  static Color get appBarIcons => _current.appBarIcons;
  static Color get bottomNavSelected => _current.bottomNavSelected;
  static Color get bottomNavUnselected => _current.bottomNavUnselected;
  static Color get cardBorder => _current.cardBorder;
  static Color get buttonPrimaryBg => _current.buttonPrimaryBg;
  static Color get buttonPrimaryText => _current.buttonPrimaryText;
  static Color get buttonOutlinedBorder => _current.buttonOutlinedBorder;
  static Color get buttonOutlinedText => _current.buttonOutlinedText;
  static Color get buttonText => _current.buttonText;
  static Color get switchActive => _current.switchActive;
  static Color get switchInactiveTrack => _current.switchInactiveTrack;

  // Vehicle state
  static Color get socHigh => _current.socHigh;
  static Color get socMedium => _current.socMedium;
  static Color get socLow => _current.socLow;
  static Color get chargingIndicator => _current.chargingIndicator;
  static Color get dischargingIndicator => _current.dischargingIndicator;
  static Color get regenIndicator => _current.regenIndicator;

  /// Text/icon color that stays legible on a filled [color] chip or badge.
  static Color onFill(Color color) => _current.onFill(color);

  // Icons
  static Color get iconDefault => _current.iconDefault;
  static Color get iconInteractive => _current.iconInteractive;
  static Color get iconSecondary => _current.iconSecondary;
}
