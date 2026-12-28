import 'package:material_ui/material_ui.dart';

/// The semantic color roles every app theme fills in. Each [ThemeData] carries
/// its palette as a [ThemeExtension], and `AppColors` reads the one on screen.
///
/// Only the roles stored here are chosen per theme; everything else is derived
/// from them.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.surfaceBase,
    required this.surfaceElevated,
    required this.surfaceInput,
    required this.border,
    required this.accentPrimary,
    required this.accentSecondary,
    required this.accentHighlight,
    required this.onAccentPrimary,
    required this.onAccentSecondary,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
  });

  final Brightness brightness;

  /// Page background — the furthest-back surface.
  final Color surfaceBase;

  /// Cards, app bar, bottom navigation: one step above [surfaceBase].
  final Color surfaceElevated;

  /// Text fields and other input wells.
  final Color surfaceInput;

  /// Hairlines: card borders, dividers, outlines.
  final Color border;

  /// The theme's signature color. Interactive text, icons, titles.
  final Color accentPrimary;

  /// Counterpoint to [accentPrimary]: filled buttons, switches, secondary icons.
  final Color accentSecondary;

  /// Sparingly used third accent (console prompt, map boundaries, highlights).
  final Color accentHighlight;

  /// Legible on a solid [accentPrimary] fill.
  final Color onAccentPrimary;

  /// Legible on a solid [accentSecondary] fill.
  final Color onAccentSecondary;

  final Color success;
  final Color warning;
  final Color danger;
  final Color info;

  /// Body text at full emphasis.
  final Color textPrimary;

  /// Secondary text, default icon color.
  final Color textSecondary;

  /// Hints, disabled text, unselected items.
  final Color textTertiary;

  bool get isDark => brightness == Brightness.dark;

  // Roles derived from the stored ones, named so call sites read as intent.

  Color get cardBorder => border;
  Color get appBarTitle => accentPrimary;
  Color get appBarIcons => accentPrimary;
  Color get bottomNavSelected => accentPrimary;
  Color get bottomNavUnselected => textTertiary;

  // The rule for the two accents:
  //   accentSecondary: filled *actions* (elevated buttons, the FAB).
  //   accentPrimary:   *state or place* (titles, tabs, bottom nav, switches,
  //                    checkboxes, radios, sliders).
  Color get buttonPrimaryBg => accentSecondary;
  Color get buttonPrimaryText => onAccentSecondary;
  Color get buttonOutlinedBorder => accentPrimary;
  Color get buttonOutlinedText => accentPrimary;
  Color get buttonText => accentPrimary;

  Color get switchActive => accentPrimary;
  Color get switchInactiveTrack => textTertiary;

  Color get iconDefault => textSecondary;
  Color get iconInteractive => accentPrimary;
  Color get iconSecondary => accentSecondary;

  Color get socHigh => success;
  Color get socMedium => warning;
  Color get socLow => danger;

  Color get chargingIndicator => success;
  Color get dischargingIndicator => warning;
  Color get regenIndicator => info;

  Color get consolePrompt => accentHighlight;
  Color get consoleTextSent => accentPrimary;
  Color get consoleTextReceived => textPrimary;
  Color get consoleTextError => danger;
  Color get consoleIcon => textSecondary;
  Color get consoleIconDisabled => textTertiary;

  /// Wash over photos, map tiles and vehicle images that keeps overlay text
  /// readable: darkens in dark themes, brightens in light ones.
  Color get scrim =>
      (isDark ? Colors.black : Colors.white).withValues(alpha: 0.65);

  /// Drop shadow under floating cards and sheets, much softer in light themes.
  Color get shadow =>
      Colors.black.withValues(alpha: isDark ? 0.5 : 0.15);

  /// Chart gridlines and axis rules.
  Color get chartGridline => textTertiary.withValues(alpha: 0.25);

  /// Tint behind the vehicle photo. Slightly lifted from [surfaceBase], because
  /// a black car disappears into a dark theme and a white one into a light
  /// theme ([vehicleStage]).
  Color get vehicleStageTint => Color.alphaBlend(
        (isDark ? Colors.white : Colors.black)
            .withValues(alpha: isDark ? 0.075 : 0.05),
        surfaceBase,
      );

  /// Radial halo behind the vehicle image, centered slightly low so the
  /// brightest part is under the car body.
  RadialGradient get vehicleStage => RadialGradient(
        center: const Alignment(0, 0.18),
        radius: 0.78,
        colors: [
          vehicleStageTint,
          vehicleStageTint.withValues(alpha: 0),
        ],
      );

  /// Faint tint of [surfaceElevated] for zebra rows and inset panels.
  Color get surfaceSubtle => Color.alphaBlend(
        (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04),
        surfaceElevated,
      );

  /// Text color that stays legible on a filled [color] chip or badge.
  Color onFill(Color color) =>
      color.computeLuminance() > 0.5 ? Colors.black : Colors.white;

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? surfaceBase,
    Color? surfaceElevated,
    Color? surfaceInput,
    Color? border,
    Color? accentPrimary,
    Color? accentSecondary,
    Color? accentHighlight,
    Color? onAccentPrimary,
    Color? onAccentSecondary,
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      surfaceBase: surfaceBase ?? this.surfaceBase,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceInput: surfaceInput ?? this.surfaceInput,
      border: border ?? this.border,
      accentPrimary: accentPrimary ?? this.accentPrimary,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      accentHighlight: accentHighlight ?? this.accentHighlight,
      onAccentPrimary: onAccentPrimary ?? this.onAccentPrimary,
      onAccentSecondary: onAccentSecondary ?? this.onAccentSecondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      // Brightness has no midpoint, so it flips halfway.
      brightness: t < 0.5 ? brightness : other.brightness,
      surfaceBase: mix(surfaceBase, other.surfaceBase),
      surfaceElevated: mix(surfaceElevated, other.surfaceElevated),
      surfaceInput: mix(surfaceInput, other.surfaceInput),
      border: mix(border, other.border),
      accentPrimary: mix(accentPrimary, other.accentPrimary),
      accentSecondary: mix(accentSecondary, other.accentSecondary),
      accentHighlight: mix(accentHighlight, other.accentHighlight),
      onAccentPrimary: mix(onAccentPrimary, other.onAccentPrimary),
      onAccentSecondary: mix(onAccentSecondary, other.onAccentSecondary),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      info: mix(info, other.info),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      textTertiary: mix(textTertiary, other.textTertiary),
    );
  }
}
