import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:ovms_connect/core/models/custom_theme_colors.dart';
import 'package:ovms_connect/core/theme/app_palette.dart';

/// One selectable theme: a name, a palette and a few shape decisions.
/// Everything else is derived in [AppThemes.build].
@immutable
class AppThemeSpec {
  const AppThemeSpec({
    required this.key,
    required this.name,
    required this.palette,
    this.cornerRadius = 12,
    this.borderWidth = 0.8,
    this.fontFamily,
  });

  final String key;

  /// Shown in the theme picker. Not localized: these are proper names.
  final String name;

  final AppPalette palette;

  /// Corner radius for cards, buttons, inputs and dialogs.
  final double cornerRadius;

  /// Hairline width for card and dialog borders.
  final double borderWidth;

  /// The face the theme is built in; null is the platform face. Only Matrix
  /// sets its own, the others get the user's choice through [withFontFamily].
  final String? fontFamily;

  Brightness get brightness => palette.brightness;

  /// The same theme in [fontFamily], for building it in the user's font.
  AppThemeSpec withFontFamily(String? fontFamily) => AppThemeSpec(
        key: key,
        name: name,
        palette: palette,
        cornerRadius: cornerRadius,
        borderWidth: borderWidth,
        fontFamily: fontFamily,
      );
}

class AppThemes {
  const AppThemes._();

  static const String defaultDarkKey = 'cyberpunk';
  static const String defaultLightKey = 'daylight';

  /// Sentinel key for "use the colors from the custom theme editor".
  static const String customKey = 'custom';

  // Rules for a palette:
  //
  // 1. `border` outlines every card, input, dialog and menu, so an accent
  //    there tints the entire chrome. Only Matrix and High Contrast do that.
  // 2. `accentPrimary` and `accentSecondary` are a *pair* of comparable
  //    chroma: they often meet (a filled button under an app-bar title).
  // 3. The status colors stay distinct from both accents, so a warning chip
  //    never reads as a button.
  // 4. `surfaceBase` stays low-chroma: it is the backdrop of the vehicle photo
  //    (`AppPalette.vehicleStage`).

  static const AppPalette _cyberpunk = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF0F172A),
    surfaceElevated: Color(0xFF1E293B),
    surfaceInput: Color(0xFF334155),
    border: Color(0xFF33506B),
    accentPrimary: Color(0xFF22D3EE),
    // Fuchsia reaches the cyan through violet, so button and title belong
    // together.
    accentSecondary: Color(0xFFE879F9),
    accentHighlight: Color(0xFFA78BFA),
    onAccentPrimary: Color(0xFF062632),
    onAccentSecondary: Color(0xFF2E0B36),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFFB7185),
    info: Color(0xFF60A5FA),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFCBD5E1),
    textTertiary: Color(0xFF94A3B8),
  );

  static const AppPalette _classicDark = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF121212),
    surfaceElevated: Color(0xFF1E1E1E),
    surfaceInput: Color(0xFF2A2A2A),
    border: Color(0xFF3D3D3D),
    accentPrimary: Color(0xFF64B5F6),
    // Muted, so it does not outshine the soft blue next to it.
    accentSecondary: Color(0xFF4DB6AC),
    accentHighlight: Color(0xFF4DD0E1),
    onAccentPrimary: Color(0xFF05243D),
    onAccentSecondary: Color(0xFF00211D),
    success: Color(0xFF66BB6A),
    warning: Color(0xFFFFA726),
    danger: Color(0xFFEF5350),
    info: Color(0xFF64B5F6),
    textPrimary: Color(0xFFE0E0E0),
    textSecondary: Color(0xFFBDBDBD),
    textTertiary: Color(0xFF8A8A8A),
  );

  static const AppPalette _oceanic = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF0A192F),
    surfaceElevated: Color(0xFF152941),
    surfaceInput: Color(0xFF1F3A5F),
    border: Color(0xFF2C4A6E),
    accentPrimary: Color(0xFF4DD0E1),
    accentSecondary: Color(0xFF34D399),
    accentHighlight: Color(0xFF64FFDA),
    onAccentPrimary: Color(0xFF03252D),
    onAccentSecondary: Color(0xFF032A20),
    success: Color(0xFF6EE7B7),
    warning: Color(0xFFFFB74D),
    danger: Color(0xFFF87171),
    info: Color(0xFF60A5FA),
    textPrimary: Color(0xFFE0F7FA),
    textSecondary: Color(0xFFA8C0D8),
    textTertiary: Color(0xFF7A93AE),
  );

  static const AppPalette _sunset = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF291B2B),
    surfaceElevated: Color(0xFF3B2A3E),
    surfaceInput: Color(0xFF4D3752),
    border: Color(0xFF593F5D),
    // Coral, to stay distinct from the amber `warning`.
    accentPrimary: Color(0xFFFF9E6B),
    accentSecondary: Color(0xFFF472B6),
    accentHighlight: Color(0xFFFFD54F),
    onAccentPrimary: Color(0xFF3A1608),
    onAccentSecondary: Color(0xFF3B0A22),
    success: Color(0xFF7BCFA0),
    warning: Color(0xFFF5A524),
    danger: Color(0xFFF43F5E),
    info: Color(0xFF7DD3FC),
    textPrimary: Color(0xFFFDEFF4),
    textSecondary: Color(0xFFE3C8D6),
    textTertiary: Color(0xFFB392A6),
  );

  static const AppPalette _monochrome = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF111111),
    surfaceElevated: Color(0xFF222222),
    surfaceInput: Color(0xFF333333),
    border: Color(0xFF555555),
    accentPrimary: Color(0xFFFFFFFF),
    accentSecondary: Color(0xFFBDBDBD),
    accentHighlight: Color(0xFFE0E0E0),
    onAccentPrimary: Color(0xFF000000),
    onAccentSecondary: Color(0xFF000000),
    // Muted rather than grey: state colors carry meaning (SoC, charging,
    // alerts).
    success: Color(0xFF7FB77E),
    warning: Color(0xFFD8B96A),
    danger: Color(0xFFD96C6C),
    info: Color(0xFF7FA6C9),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFCCCCCC),
    textTertiary: Color(0xFF888888),
  );

  static const AppPalette _forest = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF1A2421),
    surfaceElevated: Color(0xFF27332F),
    surfaceInput: Color(0xFF35463F),
    border: Color(0xFF3E5249),
    accentPrimary: Color(0xFF9CCC65),
    // Copper, to stay distinct from `warning`.
    accentSecondary: Color(0xFFC98A4B),
    accentHighlight: Color(0xFF6DC5A0),
    onAccentPrimary: Color(0xFF16210C),
    onAccentSecondary: Color(0xFF2A1A0A),
    success: Color(0xFF7FC97F),
    warning: Color(0xFFE3B341),
    danger: Color(0xFFDE5C5C),
    info: Color(0xFF6FA8C9),
    textPrimary: Color(0xFFF2F7F2),
    textSecondary: Color(0xFFCBD9CC),
    textTertiary: Color(0xFF92A697),
  );

  static const AppPalette _matrix = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF0D0208),
    surfaceElevated: Color(0xFF0A0A0A),
    surfaceInput: Color(0xFF141414),
    // Green frames on purpose, but a step below the text green so the borders
    // do not outshine the readouts.
    border: Color(0xFF00A82C),
    accentPrimary: Color(0xFF00FF41),
    accentSecondary: Color(0xFF00FF41),
    accentHighlight: Color(0xFF39FF14),
    onAccentPrimary: Color(0xFF000000),
    onAccentSecondary: Color(0xFF000000),
    success: Color(0xFF00FF41),
    warning: Color(0xFFB7FF00),
    danger: Color(0xFFFF3B3B),
    info: Color(0xFF00E5A0),
    textPrimary: Color(0xFF00FF41),
    textSecondary: Color(0xFF19D93F),
    textTertiary: Color(0xFF12B02F),
  );

  static const AppPalette _highContrastDark = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF000000),
    surfaceElevated: Color(0xFF000000),
    surfaceInput: Color(0xFF000000),
    border: Color(0xFFFFFFFF),
    accentPrimary: Color(0xFFFFFF00),
    accentSecondary: Color(0xFF00FFFF),
    accentHighlight: Color(0xFFFFFF00),
    onAccentPrimary: Color(0xFF000000),
    onAccentSecondary: Color(0xFF000000),
    success: Color(0xFF00FF00),
    warning: Color(0xFFFFA500),
    danger: Color(0xFFFF6666),
    info: Color(0xFF00FFFF),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFFFFFFF),
    textTertiary: Color(0xFFD0D0D0),
  );

  static const AppPalette _nord = AppPalette(
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF2E3440),
    surfaceElevated: Color(0xFF3B4252),
    surfaceInput: Color(0xFF434C5E),
    border: Color(0xFF4C566A),
    accentPrimary: Color(0xFF88C0D0),
    accentSecondary: Color(0xFFB48EAD),
    accentHighlight: Color(0xFFA3BE8C),
    onAccentPrimary: Color(0xFF2E3440),
    onAccentSecondary: Color(0xFF2E3440),
    success: Color(0xFFA3BE8C),
    warning: Color(0xFFEBCB8B),
    danger: Color(0xFFBF616A),
    info: Color(0xFF81A1C1),
    textPrimary: Color(0xFFECEFF4),
    textSecondary: Color(0xFFD8DEE9),
    textTertiary: Color(0xFF9AA5B4),
  );

  static const AppPalette _daylight = AppPalette(
    brightness: Brightness.light,
    surfaceBase: Color(0xFFF5F7FA),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceInput: Color(0xFFEDF1F6),
    border: Color(0xFFD3DCE6),
    // Cyberpunk's cyan, violet and fuchsia, darkened until each carries white
    // text.
    accentPrimary: Color(0xFF0E7490),
    accentSecondary: Color(0xFF9333EA),
    accentHighlight: Color(0xFFA21CAF),
    onAccentPrimary: Color(0xFFFFFFFF),
    onAccentSecondary: Color(0xFFFFFFFF),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFBE123C),
    info: Color(0xFF1D4ED8),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textTertiary: Color(0xFF64748B),
  );

  static const AppPalette _classicLight = AppPalette(
    brightness: Brightness.light,
    surfaceBase: Color(0xFFFAFAFA),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceInput: Color(0xFFF0F0F0),
    border: Color(0xFFDADADA),
    accentPrimary: Color(0xFF1565C0),
    accentSecondary: Color(0xFF00796B),
    accentHighlight: Color(0xFF00838F),
    onAccentPrimary: Color(0xFFFFFFFF),
    onAccentSecondary: Color(0xFFFFFFFF),
    success: Color(0xFF2E7D32),
    warning: Color(0xFFEF6C00),
    danger: Color(0xFFC62828),
    info: Color(0xFF1565C0),
    textPrimary: Color(0xFF212121),
    textSecondary: Color(0xFF424242),
    textTertiary: Color(0xFF757575),
  );

  static const AppPalette _oceanicLight = AppPalette(
    brightness: Brightness.light,
    surfaceBase: Color(0xFFEEF6FA),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceInput: Color(0xFFE2EFF5),
    border: Color(0xFFC3DCE8),
    accentPrimary: Color(0xFF00695C),
    accentSecondary: Color(0xFF0B6E99),
    accentHighlight: Color(0xFF00838F),
    onAccentPrimary: Color(0xFFFFFFFF),
    onAccentSecondary: Color(0xFFFFFFFF),
    success: Color(0xFF2E7D32),
    warning: Color(0xFFB45309),
    danger: Color(0xFFC62828),
    info: Color(0xFF1D4ED8),
    textPrimary: Color(0xFF0A2A33),
    textSecondary: Color(0xFF2F5561),
    textTertiary: Color(0xFF5D818C),
  );

  static const AppPalette _sunsetLight = AppPalette(
    brightness: Brightness.light,
    surfaceBase: Color(0xFFFFF6F0),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceInput: Color(0xFFFCEBE1),
    border: Color(0xFFF3D5C4),
    accentPrimary: Color(0xFFC2410C),
    accentSecondary: Color(0xFFA21C58),
    // Must differ from `warning`: the console prompt uses it.
    accentHighlight: Color(0xFFA16207),
    onAccentPrimary: Color(0xFFFFFFFF),
    onAccentSecondary: Color(0xFFFFFFFF),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFB91C1C),
    info: Color(0xFF0369A1),
    textPrimary: Color(0xFF3B1F1A),
    textSecondary: Color(0xFF6B4438),
    textTertiary: Color(0xFF9A6E60),
  );

  static const AppPalette _monochromeLight = AppPalette(
    brightness: Brightness.light,
    surfaceBase: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF7F7F7),
    surfaceInput: Color(0xFFEFEFEF),
    border: Color(0xFFCFCFCF),
    accentPrimary: Color(0xFF111111),
    accentSecondary: Color(0xFF4A4A4A),
    accentHighlight: Color(0xFF2E2E2E),
    onAccentPrimary: Color(0xFFFFFFFF),
    onAccentSecondary: Color(0xFFFFFFFF),
    success: Color(0xFF3F6B3F),
    warning: Color(0xFF8A6A18),
    danger: Color(0xFF8E2222),
    info: Color(0xFF2B4E7A),
    textPrimary: Color(0xFF111111),
    textSecondary: Color(0xFF3D3D3D),
    textTertiary: Color(0xFF6E6E6E),
  );

  static const AppPalette _forestLight = AppPalette(
    brightness: Brightness.light,
    surfaceBase: Color(0xFFF3F7F1),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceInput: Color(0xFFE9F0E5),
    border: Color(0xFFCBDCC2),
    accentPrimary: Color(0xFF3F6B34),
    // Must stay distinct from `warning`, as in dark Forest.
    accentSecondary: Color(0xFF9A5B22),
    accentHighlight: Color(0xFF2F7A63),
    onAccentPrimary: Color(0xFFFFFFFF),
    onAccentSecondary: Color(0xFFFFFFFF),
    success: Color(0xFF2F7D46),
    warning: Color(0xFFB07A12),
    danger: Color(0xFFA32E30),
    info: Color(0xFF2B6079),
    textPrimary: Color(0xFF16241C),
    textSecondary: Color(0xFF3A4C40),
    textTertiary: Color(0xFF6B7C70),
  );

  static const AppPalette _nordLight = AppPalette(
    brightness: Brightness.light,
    surfaceBase: Color(0xFFECEFF4),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceInput: Color(0xFFE5E9F0),
    border: Color(0xFFD8DEE9),
    accentPrimary: Color(0xFF3B6EA5),
    accentSecondary: Color(0xFF8A5D83),
    accentHighlight: Color(0xFF4F7A3F),
    onAccentPrimary: Color(0xFFFFFFFF),
    onAccentSecondary: Color(0xFFFFFFFF),
    success: Color(0xFF4F7A3F),
    warning: Color(0xFF9A7523),
    danger: Color(0xFFA3454E),
    info: Color(0xFF3B6EA5),
    textPrimary: Color(0xFF2E3440),
    textSecondary: Color(0xFF434C5E),
    textTertiary: Color(0xFF6B7688),
  );

  static const AppPalette _highContrastLight = AppPalette(
    brightness: Brightness.light,
    surfaceBase: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceInput: Color(0xFFFFFFFF),
    border: Color(0xFF000000),
    accentPrimary: Color(0xFF0B00A5),
    accentSecondary: Color(0xFFA40000),
    accentHighlight: Color(0xFF005A00),
    onAccentPrimary: Color(0xFFFFFFFF),
    onAccentSecondary: Color(0xFFFFFFFF),
    success: Color(0xFF005A00),
    warning: Color(0xFF7A4B00),
    danger: Color(0xFFA40000),
    info: Color(0xFF0B00A5),
    textPrimary: Color(0xFF000000),
    textSecondary: Color(0xFF000000),
    textTertiary: Color(0xFF333333),
  );

  /// The `AppColors` fallback until the first frame has set the theme's
  /// palette.
  static AppPalette get defaultDarkPalette => _cyberpunk;

  static const List<AppThemeSpec> darkSpecs = [
    AppThemeSpec(
        key: 'cyberpunk', name: 'Cyberpunk (Default)', palette: _cyberpunk),
    AppThemeSpec(
        key: 'classic_dark', name: 'Classic Dark', palette: _classicDark),
    AppThemeSpec(key: 'oceanic', name: 'Oceanic', palette: _oceanic),
    AppThemeSpec(key: 'sunset', name: 'Sunset', palette: _sunset),
    AppThemeSpec(key: 'monochrome', name: 'Monochrome', palette: _monochrome),
    AppThemeSpec(key: 'forest', name: 'Forest', palette: _forest),
    AppThemeSpec(key: 'nord', name: 'Nord', palette: _nord),
    AppThemeSpec(
      key: 'matrix',
      name: 'Matrix',
      palette: _matrix,
      cornerRadius: 0,
      borderWidth: 1,
      fontFamily: 'monospace',
    ),
    AppThemeSpec(
      key: 'high_contrast_dark',
      name: 'High Contrast',
      palette: _highContrastDark,
      cornerRadius: 8,
      borderWidth: 2,
    ),
  ];

  static const List<AppThemeSpec> lightSpecs = [
    AppThemeSpec(
        key: 'daylight', name: 'Daylight (Default)', palette: _daylight),
    AppThemeSpec(
        key: 'classic_light', name: 'Classic Light', palette: _classicLight),
    AppThemeSpec(
        key: 'oceanic_light', name: 'Oceanic Light', palette: _oceanicLight),
    AppThemeSpec(
        key: 'sunset_light', name: 'Sunset Light', palette: _sunsetLight),
    AppThemeSpec(
        key: 'monochrome_light',
        name: 'Monochrome Light',
        palette: _monochromeLight),
    AppThemeSpec(
        key: 'forest_light', name: 'Forest Light', palette: _forestLight),
    AppThemeSpec(key: 'nord_light', name: 'Nord Light', palette: _nordLight),
    AppThemeSpec(
      key: 'high_contrast_light',
      name: 'High Contrast Light',
      palette: _highContrastLight,
      cornerRadius: 8,
      borderWidth: 2,
    ),
  ];

  static List<AppThemeSpec> specsFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkSpecs : lightSpecs;

  static AppThemeSpec? specFor(String key, Brightness brightness) {
    for (final spec in specsFor(brightness)) {
      if (spec.key == key) return spec;
    }
    return null;
  }

  /// Display names of the selectable themes for [brightness], including the
  /// editor's `custom` entry.
  static Map<String, String> themeNamesFor(Brightness brightness) => {
        for (final spec in specsFor(brightness)) spec.key: spec.name,
        customKey: 'Custom',
      };

  static final Map<String, ThemeData> darkThemes = {
    for (final spec in darkSpecs) spec.key: build(spec),
  };

  static final Map<String, ThemeData> lightThemes = {
    for (final spec in lightSpecs) spec.key: build(spec),
  };

  static Map<String, ThemeData> themesFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkThemes : lightThemes;

  /// The dimming behind dialogs and modal sheets. `material_ui` defaults to 32 %,
  /// too little to set a dark dialog off from a dark page.
  static const Color _barrierColor = Colors.black54;

  /// Turns an [AppThemeSpec] into the full `ThemeData`, for every theme and
  /// both brightnesses.
  ///
  /// `ThemeData.fontFamily` reaches only the text theme. Component styles that
  /// Material uses *whole* (list tile subtitle, snack bar content, popup menu
  /// items, app bar and dialog titles) must name `spec.fontFamily` themselves,
  /// or they render in the platform face.
  static ThemeData build(AppThemeSpec spec) {
    final p = spec.palette;
    final radius = BorderRadius.circular(spec.cornerRadius);
    final font = spec.fontFamily;

    OutlineInputBorder inputBorder(Color color, double width) =>
        OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: color, width: width),
        );

    final textTheme = TextTheme(
      bodyLarge: TextStyle(color: p.textPrimary),
      bodyMedium: TextStyle(color: p.textSecondary),
      bodySmall: TextStyle(color: p.textTertiary),
      titleLarge:
          TextStyle(color: p.accentPrimary, fontWeight: FontWeight.bold),
      titleMedium: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
      titleSmall: TextStyle(color: p.textSecondary),
      labelLarge: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(color: p.textTertiary),
      labelSmall: TextStyle(color: p.textTertiary, fontSize: 10),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      // Lets `AppColors` and any widget read the role colors from the theme.
      extensions: <ThemeExtension<dynamic>>[p],
      fontFamily: spec.fontFamily,
      scaffoldBackgroundColor: p.surfaceBase,
      canvasColor: p.surfaceElevated,
      primaryColor: p.accentPrimary,
      dividerColor: p.border.withValues(alpha: p.isDark ? 0.6 : 0.9),
      colorScheme: ColorScheme(
        brightness: p.brightness,
        primary: p.accentPrimary,
        onPrimary: p.onAccentPrimary,
        secondary: p.accentSecondary,
        onSecondary: p.onAccentSecondary,
        tertiary: p.accentHighlight,
        onTertiary: p.onFill(p.accentHighlight),
        surface: p.surfaceElevated,
        onSurface: p.textPrimary,
        surfaceContainerHighest: p.surfaceInput,
        onSurfaceVariant: p.textSecondary,
        outline: p.border,
        outlineVariant: p.border.withValues(alpha: 0.5),
        error: p.danger,
        onError: p.onFill(p.danger),
      ),
      appBarTheme: AppBarTheme(
        elevation: 0,
        backgroundColor: p.surfaceElevated,
        foregroundColor: p.appBarTitle,
        // Without this the status bar icons keep the previous mode's contrast
        // and vanish against a light app bar.
        systemOverlayStyle: p.isDark
            ? SystemUiOverlayStyle.light
                .copyWith(statusBarColor: Colors.transparent)
            : SystemUiOverlayStyle.dark
                .copyWith(statusBarColor: Colors.transparent),
        titleTextStyle: TextStyle(
          color: p.appBarTitle,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          fontFamily: spec.fontFamily,
        ),
        iconTheme: IconThemeData(color: p.appBarIcons),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: p.border.withValues(alpha: p.isDark ? 0.7 : 1.0),
            width: spec.borderWidth,
          ),
          borderRadius: radius,
        ),
        color: p.surfaceElevated,
      ),
      iconTheme: IconThemeData(color: p.iconDefault),
      primaryIconTheme: IconThemeData(color: p.accentPrimary),
      textTheme: textTheme,
      listTileTheme: ListTileThemeData(
        iconColor: p.iconDefault,
        textColor: p.textPrimary,
        subtitleTextStyle:
            TextStyle(color: p.textSecondary, fontSize: 13, fontFamily: font),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.accentPrimary,
        linearTrackColor: p.surfaceInput,
        linearMinHeight: 3,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: p.surfaceElevated,
        selectedItemColor: p.bottomNavSelected,
        unselectedItemColor: p.bottomNavUnselected,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle:
            const TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
        unselectedLabelStyle: const TextStyle(fontSize: 10),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.surfaceElevated,
        modalBarrierColor: _barrierColor,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.accentPrimary,
        unselectedLabelColor: p.textTertiary,
        indicatorColor: p.accentPrimary,
        dividerColor: Colors.transparent,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.accentSecondary,
        foregroundColor: p.onAccentSecondary,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: radius),
          backgroundColor: p.buttonPrimaryBg,
          foregroundColor: p.buttonPrimaryText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: radius),
          foregroundColor: p.buttonOutlinedText,
          side: BorderSide(
            color: p.buttonOutlinedBorder.withValues(alpha: 0.8),
            width: spec.borderWidth < 1.5 ? 1.5 : spec.borderWidth,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: p.buttonText),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? p.switchActive
                : p.textSecondary),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? p.switchActive.withValues(alpha: 0.5)
                : p.switchInactiveTrack.withValues(alpha: 0.3)),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? p.switchActive.withValues(alpha: 0.2)
                : p.switchInactiveTrack.withValues(alpha: 0.4)),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? p.accentPrimary
                : Colors.transparent),
        checkColor: WidgetStateProperty.all(p.onAccentPrimary),
        side: BorderSide(color: p.textTertiary, width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? p.accentPrimary
                : p.textTertiary),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.accentPrimary,
        inactiveTrackColor: p.surfaceInput,
        thumbColor: p.accentPrimary,
        overlayColor: p.accentPrimary.withValues(alpha: 0.15),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor:
            p.isDark ? p.surfaceInput.withValues(alpha: 0.5) : p.surfaceInput,
        labelStyle: TextStyle(color: p.textTertiary),
        hintStyle: TextStyle(color: p.textTertiary),
        prefixStyle: TextStyle(color: p.accentPrimary),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: inputBorder(p.border, spec.borderWidth),
        // The same hairline as cards and menus.
        enabledBorder: inputBorder(p.border, spec.borderWidth),
        focusedBorder: inputBorder(p.accentPrimary, 1.5),
        errorBorder: inputBorder(p.danger, 1.5),
        focusedErrorBorder: inputBorder(p.danger, 1.5),
      ),
      // Dialogs, popup menus and tooltips are outlined in `border`, not
      // `accentPrimary`; Matrix and High Contrast get their bright frame
      // through `border` itself.
      dialogTheme: DialogThemeData(
        backgroundColor: p.surfaceElevated,
        barrierColor: _barrierColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: p.border.withValues(alpha: p.isDark ? 0.8 : 1.0),
            width: spec.borderWidth < 1 ? 1 : spec.borderWidth,
          ),
          borderRadius: radius,
        ),
        titleTextStyle: TextStyle(
          color: p.accentPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          fontFamily: spec.fontFamily,
        ),
        contentTextStyle:
            TextStyle(color: p.textSecondary, fontFamily: spec.fontFamily),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surfaceElevated,
        elevation: 4,
        shape: RoundedRectangleBorder(
          side: BorderSide(
              color: p.border.withValues(alpha: p.isDark ? 0.8 : 1.0),
              width: spec.borderWidth),
          borderRadius: radius,
        ),
        textStyle: TextStyle(color: p.textPrimary, fontFamily: font),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: TextStyle(color: p.textPrimary, fontFamily: font),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStateProperty.all(p.surfaceElevated),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.surfaceInput,
        contentTextStyle: TextStyle(color: p.textPrimary, fontFamily: font),
        actionTextColor: p.accentPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.surfaceInput.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(
              spec.cornerRadius == 0 ? 0 : spec.cornerRadius / 2),
          border: Border.all(color: p.border, width: 0.5),
        ),
        textStyle:
            TextStyle(color: p.textPrimary, fontSize: 11, fontFamily: font),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    );
  }

  /// Builds the theme for the user's own colors, for one brightness. The model
  /// stores a dozen colors and the rest is derived. Text tiers are blended
  /// against the background, so they stay opaque on cards and vehicle images.
  static ThemeData generateCustomTheme(
    CustomAppThemeColors colors,
    Brightness brightness, {
    String? fontFamily,
  }) {
    Color fade(double amount) => Color.alphaBlend(
        colors.onSurface.withValues(alpha: amount), colors.scaffoldBackground);

    final theme = build(AppThemeSpec(
      key: customKey,
      name: 'Custom',
      fontFamily: fontFamily,
      palette: AppPalette(
        brightness: brightness,
        surfaceBase: colors.scaffoldBackground,
        surfaceElevated: colors.cardBackground,
        surfaceInput: colors.surface,
        // The editor has no border field. A hairline blended from the text
        // color stays neutral, where the primary accent would tint every card
        // and menu.
        border: Color.alphaBlend(
            colors.onSurface.withValues(alpha: 0.22), colors.cardBackground),
        accentPrimary: colors.primary,
        accentSecondary: colors.secondary,
        accentHighlight: colors.accentHighlight,
        onAccentPrimary: colors.onPrimary,
        onAccentSecondary: colors.onSecondary,
        success: colors.success,
        warning: colors.warning,
        danger: colors.error,
        info: colors.info,
        textPrimary: colors.onSurface,
        textSecondary: fade(0.75),
        textTertiary: fade(0.55),
      ),
    ));

    // Derived elsewhere, but the editor lets the user set these two directly.
    return theme.copyWith(
      bottomNavigationBarTheme: theme.bottomNavigationBarTheme.copyWith(
        selectedItemColor: colors.bottomNavSelected,
        unselectedItemColor: colors.bottomNavUnselected,
      ),
    );
  }
}
