import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:ovms_connect/core/theme/app_themes.dart';
import 'package:ovms_connect/core/theme/map_themes.dart';
import 'package:ovms_connect/core/models/config_backup.dart';
import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';
import 'package:ovms_connect/core/models/custom_metric_style.dart';
import 'package:ovms_connect/core/models/vehicle_status_card.dart';
import 'package:ovms_connect/core/models/vehicle_dashboard_fields.dart';
import 'package:ovms_connect/core/models/custom_theme_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/services/widget_service.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'dart:io' show Platform;
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/auto_zoom.dart';
import 'package:ovms_connect/core/utils/battery_card_icons.dart';
import 'package:ovms_connect/core/utils/display_units.dart';
import 'package:ovms_connect/core/theme/app_palette.dart';
import 'package:ovms_connect/core/utils/color_utils.dart';

enum PressureUnit { bar, psi, kpa }

enum ConsumptionUnit { whPerKm, kwhPer100km }

enum MapProviderType { osm, protomaps }

/// How distances and speeds are shown.
///
/// **Persisted by index: append only, never reorder.** [imperial] is legacy
/// ("the module already converted"), which no transport delivers:
/// `_loadSettings` migrates it to [imperialConverted] and [setUnitSystem]
/// refuses it. Reading code may treat it as miles; nothing may write it. See
/// `lib/core/utils/display_units.dart`.
enum UnitSystem {
  /// Shown as received, which is metric on every transport.
  metric,

  /// Legacy: migrated away on load, never written.
  imperial,

  /// Miles, converted from the metric values that arrive.
  imperialConverted,
}

/// How temperatures are shown. Persisted by index. [fahrenheit] is legacy like
/// [UnitSystem.imperial] and migrated to [fahrenheitConverted].
enum TemperatureUnit {
  /// Shown as received, which is Celsius on every transport.
  celsius,

  /// Legacy: migrated away on load, never written.
  fahrenheit,

  /// Fahrenheit, converted from the Celsius values that arrive.
  fahrenheitConverted,
}

/// Persisted by index: append only, never reorder.
enum MapStyleType {
  karto,
  positron,
  blueprint,
  eightBitNight,
  custom,
  darkMatter,
  voyager,
  sepia,
}

/// Which theme the app follows. [system] follows the OS day/night setting and
/// uses the theme chosen for that mode.
enum AppThemeMode { system, light, dark }

enum MetricRefreshMethod { legacy, byRequestTopic }

enum MapButton { chargePoints, tripList, route, trackVehicle, trackPhone, recenter }

/// How the key figures on the trip and charge detail screens are laid out:
/// [tiles] is a grid of square cards, [list] one row per figure, which suits
/// long values and large system fonts.
enum MetricLayoutStyle { tiles, list }

const String prefsKeyPressureUnit = 'app_settings_pressure_unit';
const String prefsKeyConsumptionUnit = 'app_settings_consumption_unit';
const String prefsKeyUnitSystem = 'app_settings_unit_system';
const String prefsKeyTemperatureUnit = 'app_settings_temperature_unit';
const String prefsKeyPostCommandDelay = 'app_settings_post_command_delay';

/// The range [AppSettingsProvider.setPostCommandDelay] clamps to. Public so a
/// configuration restore can refuse a value outside it, on which the slider
/// asserts.
const int kPostCommandDelayMinSeconds = 0;
const int kPostCommandDelayMaxSeconds = 10;
/// The theme used in dark mode. Has no suffix because the key predates light
/// mode.
const String prefsKeyTheme = 'app_settings_theme';
const String prefsKeyThemeLight = 'app_settings_theme_light';
const String prefsKeyThemeMode = 'app_settings_theme_mode';
const String prefsKeyLocale = 'app_settings_locale';
const String prefsKeyFontFamily = 'app_settings_font_family';

/// The font picker's default "System" entry: the platform face (Roboto on
/// Android, SF on iOS). A sentinel, not an empty string, because it is
/// persisted and must differ from "no preference stored yet".
const String systemFontFamilyKey = 'system';

/// The only values that may stand under [prefsKeyFontFamily]. Anything else (a
/// dropped font, an edited backup) becomes [systemFontFamilyKey] on load, since
/// the picker's dropdown asserts on a value it has no item for.
const Set<String> availableFontFamilyKeys = {
  systemFontFamilyKey,
  'RobotoMono',
  'DroidSansMono',
};
const String prefsKeyMapProvider = 'app_settings_map_provider';
const String prefsKeyProtomapsUrl = 'app_settings_protomaps_url';
const String prefsKeyMapLabelFontSize = 'app_settings_map_label_font_size';

/// The range [AppSettingsProvider.setMapLabelFontSize] clamps to; public for
/// the same reason as [kPostCommandDelayMaxSeconds].
const double kMapLabelFontSizeMin = 0.5;
const double kMapLabelFontSizeMax = 2.0;
/// Map style for dark mode; see [prefsKeyTheme] for the naming.
const String prefsKeyMapStyle = 'app_settings_map_style';
const String prefsKeyMapStyleLight = 'app_settings_map_style_light';
const String prefsKeyChargePointMapLimit =
    'app_settings_charge_point_map_limit';

/// The choices for [prefsKeyChargePointMapLimit]. The dropdown asserts on a
/// stored value outside this list.
const List<int> chargePointMapLimitOptions = [1, 5, 10, 25, 50, 100];
const String prefsKeyMetricRefreshMethod = 'app_settings_metric_refresh_method';
const String prefsKeyDateCorrectStatisticsBars =
    'app_settings_date_correct_statistics_bars';
const String prefsKeyCustomAppThemeColors =
    'app_settings_custom_app_theme_colors';
const String prefsKeyCustomAppThemeColorsLight =
    'app_settings_custom_app_theme_colors_light';
const String prefsKeyCustomMapThemeColors =
    'app_settings_custom_map_theme_colors';
const String prefsKeyCustomMapThemeColorsLight =
    'app_settings_custom_map_theme_colors_light';
const String prefsKeyVisibleMapButtons = 'app_settings_visible_map_buttons';

/// The timeline's lists the user switched off, by `TimelineSource.name`.
const String prefsKeyTimelineHiddenSources = 'app_settings_timeline_hidden_sources';

/// The names [prefsKeyTimelineHiddenSources] may hold: `TimelineSource`'s,
/// repeated here so the settings need not import the timeline.
const Set<String> kTimelineSourceNames = {'trips', 'charges', 'events'};
const String prefsKeyMapAutoZoom = 'app_settings_map_auto_zoom';
const String prefsKeyMapAutoZoomCurve = 'app_settings_map_auto_zoom_curve';
/// The app-wide detail card readings (`dashboardFieldsDefault`), used for a
/// vehicle without its own lists (`Vehicle.dashboardFields`) and edited while
/// no vehicle is selected.
const String prefsKeyChargingDashboardFields = 'app_settings_charging_dashboard_fields';
const String prefsKeyGeneratorDashboardFields = 'app_settings_generator_dashboard_fields';
const String prefsKeyDrivingDashboardFields = 'app_settings_driving_dashboard_fields';

/// Custom metrics on the app-wide detail cards, one JSON string per metric
/// (`CustomMetricStyle.toJson`: path, label, unit, icon).
const String prefsKeyDashboardCustomMetrics = 'app_settings_dashboard_custom_metrics';

/// This key and the battery card keys below are the **app-wide** vehicle status
/// card (`statusCardDefault`), used for a vehicle without its own
/// (`Vehicle.statusCard`) and edited while no vehicle is selected.
///
/// This one: the readings, by field id or raw metric path
/// (`batteryCardFieldMetricPaths`).
const String prefsKeyBatteryCardFields = 'app_settings_battery_card_fields';

/// The icon in front of the state of charge, a key of `batteryCardIconKeys`.
const String prefsKeyBatteryCardIcon = 'app_settings_battery_card_icon';

/// When each field is shown: one `<fieldId>=<states>` entry per field that
/// differs from `defaultBatteryCardStates` (`encodeBatteryCardCondition`).
const String prefsKeyBatteryCardConditions = 'app_settings_battery_card_conditions';

/// Where each field stands and how large: one `<fieldId>=<zone>,<size>,<n>`
/// entry per placed field, `n` being its line under the bar or its place on the
/// top line (`encodeBatteryCardPlacement`). Always written, even empty: if
/// absent, the card predates placement and its first field goes on top.
const String prefsKeyBatteryCardLayout = 'app_settings_battery_card_layout';

/// Legacy size of the state of charge and its icon, a `BatteryCardSize` name.
/// Only read, to migrate an old card (`VehicleStatusCardConfig.stored`), and
/// removed on the next write.
const String prefsKeyBatteryCardSocSize = 'app_settings_battery_card_soc_size';

/// True once the app-wide card keeps the state of charge among its fields
/// (`batteryCardSocField`). If absent, the SOC is put in front.
const String prefsKeyBatteryCardSocField = 'app_settings_battery_card_soc_field';

/// What the bar shows, `BatteryCardBar.toJson` as a JSON string (path, min,
/// max). Absent means the state of charge, 0–100.
const String prefsKeyBatteryCardBar = 'app_settings_battery_card_bar';

/// Custom metrics on the card, one JSON string per metric
/// (`CustomMetricStyle.toJson`: path, label, unit, icon).
const String prefsKeyBatteryCardCustomMetrics = 'app_settings_battery_card_custom_metrics';

const String prefsKeyPushNotificationsEnabled = 'app_settings_push_notifications_enabled';
/// Whether `ovmsconnect://execute` links may run a command without asking. Off
/// by default: the intent filter is BROWSABLE, so any web page can open such a
/// link, and the raw-command form bypasses the PIN check.
const String prefsKeyAllowUnattendedDeepLinks = 'app_settings_allow_unattended_deep_links';
const String prefsKeyKeepScreenOn = 'app_settings_keep_screen_on';
const String prefsKeyMetricLayoutStyle = 'app_settings_metric_layout_style';
/// Whether the layout editor snaps a dropped overlay to its grid.
const String prefsKeyLayoutEditorSnapToGrid = 'app_settings_layout_editor_snap_to_grid';
const String prefsKeyDashboardSpreadButtons =
    'app_settings_dashboard_spread_buttons';
/// Whether the app uploads a configuration snapshot to the PyOVMS server when
/// it goes to the background. Opt-in, and excluded from the backup because it
/// is per device.
const String prefsKeyAutoBackupEnabled = 'app_settings_auto_backup_enabled';

/// This device's name in the backup lists; empty means the platform's model
/// name. Excluded from the backup because it is per device.
const String prefsKeyBackupDeviceName = 'app_settings_backup_device_name';

class AppSettingsProvider extends ChangeNotifier {
  final SharedPreferences _prefs;
  final WidgetService? _widgetService;

  PressureUnit _pressureUnit = PressureUnit.bar;
  ConsumptionUnit _consumptionUnit = ConsumptionUnit.whPerKm;
  UnitSystem _storedUnitSystem = UnitSystem.metric;
  UnitSystem? _unitSystemOverride;
  TemperatureUnit _temperatureUnit = TemperatureUnit.celsius;
  int _postCommandDelaySeconds = 2;
  AppThemeMode _appThemeMode = AppThemeMode.system;
  String _darkThemeKey = AppThemes.defaultDarkKey;
  String _lightThemeKey = AppThemes.defaultLightKey;
  String _localeCode = 'en';
  String _fontFamily = systemFontFamilyKey;
  MapProviderType _mapProviderType = MapProviderType.osm;
  String _protomapsUrl = '';
  double _mapLabelFontSize = 1.0;
  MapStyleType _darkMapStyle = MapThemes.defaultDarkStyle;
  MapStyleType _lightMapStyle = MapThemes.defaultLightStyle;
  int _chargePointMapLimit = 10;
  MetricRefreshMethod _metricRefreshMethod = MetricRefreshMethod.legacy;
  bool _useDateCorrectStatisticsBars = false;
  CustomAppThemeColors _customAppThemeColorsDark =
      CustomAppThemeColors.darkDefaults;
  CustomAppThemeColors _customAppThemeColorsLight =
      CustomAppThemeColors.lightDefaults;
  CustomMapThemeColors _customMapThemeColorsDark =
      CustomMapThemeColors.darkDefaults;
  CustomMapThemeColors _customMapThemeColorsLight =
      CustomMapThemeColors.lightDefaults;
  Set<MapButton> _visibleMapButtons = MapButton.values.toSet();
  Set<String> _timelineHiddenSources = const {};
  VehicleDashboardFields _dashboardFieldsDefault = VehicleDashboardFields();
  VehicleStatusCardConfig _statusCardDefault = VehicleStatusCardConfig();
  bool _pushNotificationsEnabled = true;
  bool _allowUnattendedDeepLinks = false;
  bool _mapAutoZoom = true;
  AutoZoomCurve _autoZoomCurve = AutoZoomCurve.defaults;
  bool _keepScreenOn = false;
  bool _layoutEditorSnapToGrid = false;
  bool _dashboardSpreadButtons = false;
  MetricLayoutStyle _metricLayoutStyle = MetricLayoutStyle.tiles;
  bool _autoBackupEnabled = false;
  String _backupDeviceName = '';
  final Completer<void> _loaded = Completer<void>();
  // Not persisted: keeps the screen on during navigation even when
  // _keepScreenOn is off.
  bool _navigationWakelockActive = false;

  PressureUnit get pressureUnit => _pressureUnit;
  ConsumptionUnit get consumptionUnit => _consumptionUnit;
  /// The distance system in force; use this, not the stored one, for
  /// formatting.
  ///
  /// A V2 session states the unit of its numbers (`K`/`M` in `S` field 2),
  /// which overrides the stored preference while connected. It is never
  /// written, so the user's own choice returns when V2 mode ends.
  UnitSystem get unitSystem => _unitSystemOverride ?? _storedUnitSystem;

  /// What the user picked, ignoring any transport override. For the settings
  /// screen only.
  UnitSystem get storedUnitSystem => _storedUnitSystem;

  /// Whether the connected module dictates the unit. The settings screen then
  /// hides the radios, which could not change it.
  bool get unitSystemComesFromModule => _unitSystemOverride != null;
  TemperatureUnit get temperatureUnit => _temperatureUnit;
  int get postCommandDelaySeconds => _postCommandDelaySeconds;
  AppThemeMode get appThemeMode => _appThemeMode;

  /// For the `MaterialApp`: in [AppThemeMode.system] Flutter picks between
  /// [lightThemeData] and [darkThemeData].
  ThemeMode get themeMode => switch (_appThemeMode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      };

  String get darkThemeKey => _darkThemeKey;
  String get lightThemeKey => _lightThemeKey;

  String themeKeyFor(Brightness brightness) =>
      brightness == Brightness.dark ? _darkThemeKey : _lightThemeKey;

  ThemeData get darkThemeData => _themeDataFor(Brightness.dark);
  ThemeData get lightThemeData => _themeDataFor(Brightness.light);

  ThemeData _themeDataFor(Brightness brightness) {
    final key = themeKeyFor(brightness);
    if (key == AppThemes.customKey) {
      return AppThemes.generateCustomTheme(
        customAppThemeColorsFor(brightness),
        brightness,
        fontFamily: _userFontFamily,
      );
    }

    final spec = AppThemes.specFor(key, brightness) ??
        AppThemes.specsFor(brightness).first;
    // A theme with its own face (Matrix) keeps it over the font picker's.
    if (spec.fontFamily != null || _userFontFamily == null) {
      return AppThemes.themesFor(brightness)[spec.key]!;
    }
    return _userFontThemes.putIfAbsent(
      '${brightness.name}/${spec.key}/$_userFontFamily',
      () => AppThemes.build(spec.withFontFamily(_userFontFamily)),
    );
  }

  /// The user's font family, or null for the platform face
  /// ([systemFontFamilyKey]).
  String? get _userFontFamily =>
      _fontFamily == systemFontFamilyKey ? null : _fontFamily;

  /// Built-in themes in the user's font, per brightness, theme and family.
  /// *Built* in the font rather than patched, since Material uses several
  /// component styles whole and a patch misses them ([AppThemes.build]).
  /// Memoized because the getters run on every app rebuild.
  final Map<String, ThemeData> _userFontThemes = {};

  Locale get locale => Locale(_localeCode);

  /// The app's strings for the user's locale, for text produced on the *ingest*
  /// path, where there is no widget. Wherever a context exists, pass
  /// [AppLocalizations] as a parameter instead.
  ///
  /// The lookup throws on an unknown locale, which here would be an unhandled
  /// async error in a stream listener, so [setLocale] and [_loadSettings] must
  /// keep validating [_localeCode].
  AppLocalizations get l10n => lookupAppLocalizations(locale);
  String get localeCode => _localeCode;
  String get fontFamily => _fontFamily;
  MapProviderType get mapProviderType => _mapProviderType;
  String get protomapsUrl => _protomapsUrl;
  double get mapLabelFontSize => _mapLabelFontSize;
  int get chargePointMapLimit => _chargePointMapLimit;
  MetricRefreshMethod get metricRefreshMethod => _metricRefreshMethod;
  bool get useDateCorrectStatisticsBars => _useDateCorrectStatisticsBars;

  /// The map style for [brightness]. Pass `Theme.of(context).brightness`, where
  /// [AppThemeMode.system] is already resolved.
  MapStyleType mapStyleFor(Brightness brightness) =>
      brightness == Brightness.dark ? _darkMapStyle : _lightMapStyle;

  CustomAppThemeColors customAppThemeColorsFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? _customAppThemeColorsDark
          : _customAppThemeColorsLight;

  CustomMapThemeColors customMapThemeColorsFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? _customMapThemeColorsDark
          : _customMapThemeColorsLight;

  /// The custom map colors for [brightness], or null when that mode does not
  /// use the custom style, as [MapThemes.getThemeJson] expects.
  CustomMapThemeColors? activeCustomMapColorsFor(Brightness brightness) =>
      mapStyleFor(brightness) == MapStyleType.custom
          ? customMapThemeColorsFor(brightness)
          : null;
  Set<MapButton> get visibleMapButtons => _visibleMapButtons;

  /// The timeline's hidden lists, by `TimelineSource.name`.
  Set<String> get timelineHiddenSources => _timelineHiddenSources;
  /// See [prefsKeyChargingDashboardFields].
  VehicleDashboardFields get dashboardFieldsDefault => _dashboardFieldsDefault;
  /// See [prefsKeyBatteryCardFields].
  VehicleStatusCardConfig get statusCardDefault => _statusCardDefault;
  bool get pushNotificationsEnabled => _pushNotificationsEnabled;

  /// See [prefsKeyAllowUnattendedDeepLinks]. When false, the user confirms a
  /// deep-linked command before it is sent.
  bool get allowUnattendedDeepLinks => _allowUnattendedDeepLinks;
  /// See [prefsKeyMapAutoZoom]. Whether the follow camera picks its zoom from
  /// the speed of what it follows (vehicle or phone).
  bool get mapAutoZoom => _mapAutoZoom;

  /// The speed/zoom breakpoints for [mapAutoZoom], always normalized.
  AutoZoomCurve get autoZoomCurve => _autoZoomCurve;
  bool get keepScreenOn => _keepScreenOn;
  bool get layoutEditorSnapToGrid => _layoutEditorSnapToGrid;

  /// Whether the dashboard's buttons share each row's width instead of keeping
  /// the grid's empty cells ([DashboardSlotGrid.spreadOccupied]).
  bool get dashboardSpreadButtons => _dashboardSpreadButtons;
  MetricLayoutStyle get metricLayoutStyle => _metricLayoutStyle;

  /// See [prefsKeyAutoBackupEnabled].
  bool get autoBackupEnabled => _autoBackupEnabled;

  /// See [prefsKeyBackupDeviceName].
  String get backupDeviceName => _backupDeviceName;

  /// Completes once the constructor's asynchronous load has published its
  /// values. The auto-backup scheduler attaches its listener only then, so the
  /// load's own `notifyListeners()` does not count as a user change.
  Future<void> get initializationComplete => _loaded.future;

  // The number format follows the unit system: decimal comma for metric,
  // decimal point for imperial.
  String get _numberFormattingLocale {
    if (unitSystem == UnitSystem.imperial ||
        unitSystem == UnitSystem.imperialConverted) {
      return 'en_US'; // Period as decimal separator
    } else {
      return 'de_DE'; // Comma as decimal separator
    }
  }

  String get _temperatureFormattingLocale {
    if (_temperatureUnit == TemperatureUnit.fahrenheit ||
        _temperatureUnit == TemperatureUnit.fahrenheitConverted) {
      return 'en_US'; // Period as decimal separator
    } else {
      return 'de_DE'; // Comma as decimal separator
    }
  }

  /// [value] as a localized number with at most [maxFractionDigits] decimals
  /// and no trailing zeros: `75`, `12,5`, `3,14`.
  ///
  /// The module sends no trailing zeros, and padding `75` to `75,00` would
  /// claim a precision nobody reported. Every `precision` argument below is
  /// this cap, not a width. A value that rounds to nothing is `0`, not `-0`
  /// (intl keeps the sign).
  String _formatDecimal(num value, int maxFractionDigits, {String? locale}) {
    final text =
        _decimalFormat(locale ?? _numberFormattingLocale, maxFractionDigits)
            .format(value);
    final negativeZero = text.startsWith('-') && !text.contains(RegExp('[1-9]'));
    return negativeZero ? text.substring(1) : text;
  }

  /// One formatter per locale and cap: `decimalPattern` parses its pattern on
  /// every call, and a detail screen formats many readings per rebuild.
  final Map<(String, int), NumberFormat> _decimalFormats = {};

  NumberFormat _decimalFormat(String locale, int maxFractionDigits) =>
      _decimalFormats.putIfAbsent(
          (locale, maxFractionDigits),
          () => NumberFormat.decimalPattern(locale)
            ..minimumFractionDigits = 0
            ..maximumFractionDigits = maxFractionDigits);

  AppSettingsProvider({
    required SharedPreferences prefs,
    WidgetService? widgetService,
  })  : _prefs = prefs,
        _widgetService = widgetService {
    // Every theme setter, and the load, ends in notifyListeners, so listening
    // reaches them all. The service drops a call that changes no color.
    addListener(_exportWidgetTheme);
    _loadSettings();
  }

  /// Hands the theme to the home screen widgets set to "App": the palette's
  /// colors for both brightnesses and the mode, since widgets cannot run
  /// Flutter.
  void _exportWidgetTheme() {
    final service = _widgetService;
    if (service == null) return;
    Map<String, String> roles(ThemeData theme) {
      final p = theme.extension<AppPalette>();
      if (p == null) return const {};
      String hex(Color c) =>
          colorToHex(c, leadingHash: false, includeAlpha: false);
      return {
        'background': hex(p.surfaceElevated),
        'text': hex(p.textPrimary),
        'textSecondary': hex(p.textSecondary),
        'textTertiary': hex(p.textTertiary),
        'accent': hex(p.accentPrimary),
        'success': hex(p.success),
        'warning': hex(p.warning),
        'danger': hex(p.danger),
      };
    }

    unawaited(service.saveAppTheme(
      mode: _appThemeMode.name,
      darkPalette: roles(darkThemeData),
      lightPalette: roles(lightThemeData),
    ));
  }

  Future<void> _loadSettings() async {
    String? savedLocaleCode = _prefs.getString(prefsKeyLocale);
    final supportedCodes =
        AppLocalizations.supportedLocales.map((l) => l.languageCode).toList();
    if (savedLocaleCode == null) {
      final String systemLocaleName = Platform.localeName;
      final String systemLangCode = systemLocaleName.split('_').first;

      if (supportedCodes.contains(systemLangCode)) {
        _localeCode = systemLangCode;
      } else {
        _localeCode = 'en';
      }
      await _prefs.setString(prefsKeyLocale, _localeCode);
    } else if (supportedCodes.contains(savedLocaleCode)) {
      _localeCode = savedLocaleCode;
    } else {
      // Reachable only if the preferences outlived a removed language, but
      // [l10n] would throw on it from the message ingest path.
      appLog('AppSettingsProvider: stored locale "$savedLocaleCode" is no '
          'longer supported — falling back to English.');
      _localeCode = 'en';
      await _prefs.setString(prefsKeyLocale, _localeCode);
    }

    final pressureUnitIndex =
        _prefs.getInt(prefsKeyPressureUnit) ?? PressureUnit.bar.index;
    _pressureUnit = PressureUnit.values[pressureUnitIndex];

    final consumptionUnitIndex =
        _prefs.getInt(prefsKeyConsumptionUnit) ?? ConsumptionUnit.whPerKm.index;
    _consumptionUnit = ConsumptionUnit.values[consumptionUnitIndex];

    // Migrate the legacy "as received" modes, which label kilometres as miles
    // (no transport delivers converted values). Written back, so it happens
    // once.
    final storedUnitSystem = UnitSystem
        .values[_prefs.getInt(prefsKeyUnitSystem) ?? UnitSystem.metric.index];
    _storedUnitSystem =
        unitSystemFor(wantsImperial: showsImperial(storedUnitSystem));
    if (_storedUnitSystem != storedUnitSystem) {
      appLog('AppSettingsProvider: migrating unit system '
          '${storedUnitSystem.name} -> ${_storedUnitSystem.name} — no '
          'transport '
          'delivers pre-converted units.');
      await _prefs.setInt(prefsKeyUnitSystem, _storedUnitSystem.index);
    }

    final temperatureUnitIndex =
        _prefs.getInt(prefsKeyTemperatureUnit) ?? TemperatureUnit.celsius.index;
    final storedTemperatureUnit = TemperatureUnit.values[temperatureUnitIndex];
    _temperatureUnit = temperatureUnitFor(
        wantsFahrenheit: showsFahrenheit(storedTemperatureUnit));
    if (_temperatureUnit != storedTemperatureUnit) {
      appLog('AppSettingsProvider: migrating temperature unit '
          '${storedTemperatureUnit.name} -> ${_temperatureUnit.name}.');
      await _prefs.setInt(prefsKeyTemperatureUnit, _temperatureUnit.index);
    }

    _postCommandDelaySeconds = _prefs.getInt(prefsKeyPostCommandDelay) ?? 2;
    _loadThemeSettings();
    // An unknown family falls back to the system face, including the dropped
    // 'ComicCodeLigatures' (commercial licence); see [availableFontFamilyKeys].
    final storedFont = _prefs.getString(prefsKeyFontFamily);
    _fontFamily = (storedFont == null || !availableFontFamilyKeys.contains(storedFont))
        ? systemFontFamilyKey
        : storedFont;

    _mapProviderType = MapProviderType.values[
        _prefs.getInt(prefsKeyMapProvider) ?? MapProviderType.osm.index];
    _protomapsUrl = _prefs.getString(prefsKeyProtomapsUrl) ?? '';
    _mapLabelFontSize = _prefs.getDouble(prefsKeyMapLabelFontSize) ?? 1.0;
    _loadMapStyleSettings();
    _chargePointMapLimit = _prefs.getInt(prefsKeyChargePointMapLimit) ?? 10;
    _metricRefreshMethod = MetricRefreshMethod.values[
        _prefs.getInt(prefsKeyMetricRefreshMethod) ??
            MetricRefreshMethod.legacy.index];
    _useDateCorrectStatisticsBars =
        _prefs.getBool(prefsKeyDateCorrectStatisticsBars) ?? false;

    final savedButtons = _prefs.getStringList(prefsKeyVisibleMapButtons);
    if (savedButtons != null) {
      _visibleMapButtons = savedButtons
          .map((s) => MapButton.values.where((b) => b.name == s).firstOrNull)
          .whereType<MapButton>()
          .toSet();
    } else {
      _visibleMapButtons = MapButton.values.toSet();
    }

    // Drop names this version does not know (a backup from a newer one): the
    // user could not switch such a filter off.
    _timelineHiddenSources = (_prefs.getStringList(prefsKeyTimelineHiddenSources) ??
            const <String>[])
        .where(kTimelineSourceNames.contains)
        .toSet();
    // With every list hidden (only possible via an edited backup) the timeline
    // would read every page looking for a row.
    if (_timelineHiddenSources.length >= kTimelineSourceNames.length) {
      _timelineHiddenSources = const {};
    }

    _loadCustomThemeColors();

    _dashboardFieldsDefault = VehicleDashboardFields(
      charging: _prefs.getStringList(prefsKeyChargingDashboardFields) ?? defaultChargingDashboardFields,
      driving: _prefs.getStringList(prefsKeyDrivingDashboardFields) ?? defaultDrivingDashboardFields,
      generator: _prefs.getStringList(prefsKeyGeneratorDashboardFields) ?? defaultGeneratorDashboardFields,
      customMetrics: _readCustomMetrics(prefsKeyDashboardCustomMetrics),
    );
    final batteryCardLayout = _prefs.getStringList(prefsKeyBatteryCardLayout);
    _statusCardDefault = VehicleStatusCardConfig.stored(
      socIsField: _prefs.getBool(prefsKeyBatteryCardSocField) == true &&
          !_prefs.containsKey(prefsKeyBatteryCardSocSize),
      fields: _prefs.getStringList(prefsKeyBatteryCardFields) ?? defaultBatteryCardFields,
      icon: _prefs.getString(prefsKeyBatteryCardIcon) ?? batteryCardIconAuto,
      conditions: decodeBatteryCardConditions(
          _prefs.getStringList(prefsKeyBatteryCardConditions) ?? const []),
      placements:
          batteryCardLayout == null ? null : decodeBatteryCardPlacements(batteryCardLayout),
      socSize: decodeBatteryCardEnum(
          BatteryCardSize.values, _prefs.getString(prefsKeyBatteryCardSocSize)),
      bar: _readBatteryCardBar(),
      customMetrics: _readCustomMetrics(prefsKeyBatteryCardCustomMetrics),
    );
    _pushNotificationsEnabled = _prefs.getBool(prefsKeyPushNotificationsEnabled) ?? true;
    _allowUnattendedDeepLinks = _prefs.getBool(prefsKeyAllowUnattendedDeepLinks) ?? false;
    _mapAutoZoom = _prefs.getBool(prefsKeyMapAutoZoom) ?? true;
    _autoZoomCurve =
        AutoZoomCurve.decode(_prefs.getString(prefsKeyMapAutoZoomCurve));
    _keepScreenOn = _prefs.getBool(prefsKeyKeepScreenOn) ?? false;
    _layoutEditorSnapToGrid =
        _prefs.getBool(prefsKeyLayoutEditorSnapToGrid) ?? false;
    _dashboardSpreadButtons =
        _prefs.getBool(prefsKeyDashboardSpreadButtons) ?? false;
    _metricLayoutStyle = MetricLayoutStyle.values[
        _prefs.getInt(prefsKeyMetricLayoutStyle) ??
            MetricLayoutStyle.tiles.index];
    _autoBackupEnabled = _prefs.getBool(prefsKeyAutoBackupEnabled) ?? false;
    _backupDeviceName = _prefs.getString(prefsKeyBackupDeviceName) ?? '';
    _applyWakelock();

    // The widgets have one imperial display for both imperial modes.
    if (_widgetService != null && _widgetService!.isInitialized) {
      // Not awaited: both log their own failures and must not hold up the
      // settings load.
      unawaited(_widgetService!.saveUnitSystemPreference(
        useImperial: unitSystem == UnitSystem.imperial ||
            unitSystem == UnitSystem.imperialConverted,
      ));
      unawaited(_widgetService!.saveTemperatureUnitPreference(
        useFahrenheit: _temperatureUnit == TemperatureUnit.fahrenheit ||
            _temperatureUnit == TemperatureUnit.fahrenheitConverted,
      ));
    }

    notifyListeners();
    if (!_loaded.isCompleted) _loaded.complete();
  }

  /// Re-reads every preference into the fields, e.g. after a configuration
  /// restore has written them directly. Also applies the wakelock and pushes
  /// the units to the widgets.
  Future<void> reloadFromPrefs() => _loadSettings();

  /// Reads the theme mode and the theme per mode, migrating installs that only
  /// had one (dark) theme.
  void _loadThemeSettings() {
    final storedMode = _prefs.getInt(prefsKeyThemeMode);
    if (storedMode != null &&
        storedMode >= 0 &&
        storedMode < AppThemeMode.values.length) {
      _appThemeMode = AppThemeMode.values[storedMode];
    } else {
      // An install that already picked a theme ran the dark-only app: keep it
      // dark rather than turning white by day. Fresh installs follow the
      // system.
      _appThemeMode = _prefs.containsKey(prefsKeyTheme)
          ? AppThemeMode.dark
          : AppThemeMode.system;
      unawaited(_prefs.setInt(prefsKeyThemeMode, _appThemeMode.index));
    }

    _darkThemeKey = _validThemeKey(
        _prefs.getString(prefsKeyTheme), Brightness.dark, AppThemes.defaultDarkKey);
    _lightThemeKey = _validThemeKey(_prefs.getString(prefsKeyThemeLight),
        Brightness.light, AppThemes.defaultLightKey);
  }

  String _validThemeKey(String? stored, Brightness brightness, String fallback) {
    if (stored == null) return fallback;
    if (stored == AppThemes.customKey) return stored;
    return AppThemes.specFor(stored, brightness) != null ? stored : fallback;
  }

  /// Reads the map style per mode. The legacy single style goes into the mode
  /// it visually belongs to.
  void _loadMapStyleSettings() {
    final legacy = _mapStyleFromIndex(_prefs.getInt(prefsKeyMapStyle));
    final storedLight = _mapStyleFromIndex(_prefs.getInt(prefsKeyMapStyleLight));

    _darkMapStyle = legacy != null && MapThemes.darkStyles.contains(legacy)
        ? legacy
        : MapThemes.defaultDarkStyle;

    if (storedLight != null && MapThemes.lightStyles.contains(storedLight)) {
      _lightMapStyle = storedLight;
    } else if (legacy != null && MapThemes.lightStyles.contains(legacy)) {
      _lightMapStyle = legacy;
    } else {
      _lightMapStyle = MapThemes.defaultLightStyle;
    }
  }

  MapStyleType? _mapStyleFromIndex(int? index) {
    if (index == null || index < 0 || index >= MapStyleType.values.length) {
      return null;
    }
    return MapStyleType.values[index];
  }

  void _loadCustomThemeColors() {
    _customAppThemeColorsDark = _readCustomAppColors(
        prefsKeyCustomAppThemeColors, CustomAppThemeColors.darkDefaults);
    _customAppThemeColorsLight = _readCustomAppColors(
        prefsKeyCustomAppThemeColorsLight, CustomAppThemeColors.lightDefaults);
    _customMapThemeColorsDark = _readCustomMapColors(
        prefsKeyCustomMapThemeColors, CustomMapThemeColors.darkDefaults);
    _customMapThemeColorsLight = _readCustomMapColors(
        prefsKeyCustomMapThemeColorsLight, CustomMapThemeColors.lightDefaults);
  }

  CustomAppThemeColors _readCustomAppColors(
      String key, CustomAppThemeColors defaults) {
    final json = _prefs.getString(key);
    if (json == null) return defaults;
    try {
      return CustomAppThemeColors.fromJsonString(json, fallback: defaults);
    } catch (_) {
      return defaults;
    }
  }

  CustomMapThemeColors _readCustomMapColors(
      String key, CustomMapThemeColors defaults) {
    final json = _prefs.getString(key);
    if (json == null) return defaults;
    try {
      return CustomMapThemeColors.fromJsonString(json, fallback: defaults);
    } catch (_) {
      return defaults;
    }
  }

  Future<void> setLocale(String localeCode) async {
    if (AppLocalizations.supportedLocales
        .any((l) => l.languageCode == localeCode)) {
      _localeCode = localeCode;
      await _prefs.setString(prefsKeyLocale, localeCode);
      notifyListeners();
    }
  }

  Future<void> setFontFamily(String fontFamily) async {
    _fontFamily = fontFamily;
    await _prefs.setString(prefsKeyFontFamily, fontFamily);
    notifyListeners();
  }

  Future<void> setPressureUnit(PressureUnit unit) async {
    _pressureUnit = unit;
    await _prefs.setInt(prefsKeyPressureUnit, unit.index);
    notifyListeners();
  }

  Future<void> setConsumptionUnit(ConsumptionUnit unit) async {
    _consumptionUnit = unit;
    await _prefs.setInt(prefsKeyConsumptionUnit, unit.index);
    notifyListeners();
  }

  /// Stores the temperature display preference. The legacy
  /// [TemperatureUnit.fahrenheit] is stored as
  /// [TemperatureUnit.fahrenheitConverted]; this is the only setter, so the
  /// legacy value is never written.
  Future<void> setTemperatureUnit(TemperatureUnit requested) async {
    final unit = temperatureUnitFor(wantsFahrenheit: showsFahrenheit(requested));
    _temperatureUnit = unit;
    await _prefs.setInt(prefsKeyTemperatureUnit, unit.index);

    if (_widgetService != null && _widgetService!.isInitialized) {
      await _widgetService!.saveTemperatureUnitPreference(
        useFahrenheit: showsFahrenheit(unit),
      );
    }

    notifyListeners();
  }

  /// Puts the connected module's distance unit in force until the connection
  /// ends; nothing is persisted.
  ///
  /// [wireUnit] is the `K`/`M` of a V2 `S` record. Anything else, including
  /// null (no `S` received yet), clears the override, so one module's unit
  /// never carries over to the next.
  Future<void> setUnitSystemFromModule(String? wireUnit) async {
    final override = switch (wireUnit) {
      'M' => UnitSystem.imperialConverted,
      'K' => UnitSystem.metric,
      _ => null,
    };
    if (override == _unitSystemOverride) return;
    _unitSystemOverride = override;
    // The home screen widgets draw natively from a stored flag and must follow.
    if (_widgetService != null && _widgetService!.isInitialized) {
      await _widgetService!.saveUnitSystemPreference(
        useImperial: showsImperial(unitSystem),
      );
    }
    notifyListeners();
  }

  /// Stores the distance display preference. The legacy [UnitSystem.imperial]
  /// is stored as [UnitSystem.imperialConverted] (see [setTemperatureUnit]).
  Future<void> setUnitSystem(UnitSystem requested) async {
    final system = unitSystemFor(wantsImperial: showsImperial(requested));
    _storedUnitSystem = system;
    await _prefs.setInt(prefsKeyUnitSystem, system.index);

    if (_widgetService != null && _widgetService!.isInitialized) {
      await _widgetService!.saveUnitSystemPreference(
        useImperial: showsImperial(system),
      );
    }

    notifyListeners();
  }

  Future<void> setPostCommandDelay(int seconds) async {
    _postCommandDelaySeconds =
        seconds.clamp(kPostCommandDelayMinSeconds, kPostCommandDelayMaxSeconds);
    await _prefs.setInt(prefsKeyPostCommandDelay, _postCommandDelaySeconds);
    notifyListeners();
  }

  Future<void> setAppThemeMode(AppThemeMode mode) async {
    _appThemeMode = mode;
    await _prefs.setInt(prefsKeyThemeMode, mode.index);
    notifyListeners();
  }

  /// Sets the theme used for [brightness]. Unknown keys are ignored, so a stale
  /// one cannot break the picker.
  Future<void> setTheme(String themeKey, Brightness brightness) async {
    final isKnown = themeKey == AppThemes.customKey ||
        AppThemes.specFor(themeKey, brightness) != null;
    if (!isKnown) return;

    if (brightness == Brightness.dark) {
      _darkThemeKey = themeKey;
      await _prefs.setString(prefsKeyTheme, themeKey);
    } else {
      _lightThemeKey = themeKey;
      await _prefs.setString(prefsKeyThemeLight, themeKey);
    }
    notifyListeners();
  }

  Future<void> setMapProviderType(MapProviderType type) async {
    _mapProviderType = type;
    await _prefs.setInt(prefsKeyMapProvider, type.index);
    notifyListeners();
  }

  Future<void> setProtomapsUrl(String url) async {
    _protomapsUrl = url;
    await _prefs.setString(prefsKeyProtomapsUrl, url);
    notifyListeners();
  }

  Future<void> setMapLabelFontSize(double size) async {
    _mapLabelFontSize = size.clamp(kMapLabelFontSizeMin, kMapLabelFontSizeMax);
    await _prefs.setDouble(prefsKeyMapLabelFontSize, _mapLabelFontSize);
    notifyListeners();
  }

  Future<void> setMapStyle(MapStyleType style, Brightness brightness) async {
    if (brightness == Brightness.dark) {
      _darkMapStyle = style;
      await _prefs.setInt(prefsKeyMapStyle, style.index);
    } else {
      _lightMapStyle = style;
      await _prefs.setInt(prefsKeyMapStyleLight, style.index);
    }
    notifyListeners();
  }

  Future<void> setChargePointMapLimit(int limit) async {
    _chargePointMapLimit = limit;
    await _prefs.setInt(prefsKeyChargePointMapLimit, limit);
    notifyListeners();
  }

  Future<void> setMetricRefreshMethod(MetricRefreshMethod method) async {
    _metricRefreshMethod = method;
    await _prefs.setInt(prefsKeyMetricRefreshMethod, method.index);
    notifyListeners();
  }

  Future<void> setUseDateCorrectStatisticsBars(bool enabled) async {
    _useDateCorrectStatisticsBars = enabled;
    await _prefs.setBool(prefsKeyDateCorrectStatisticsBars, enabled);
    notifyListeners();
  }

  Future<void> setCustomAppThemeColors(
      CustomAppThemeColors colors, Brightness brightness) async {
    if (brightness == Brightness.dark) {
      _customAppThemeColorsDark = colors;
      await _prefs.setString(
          prefsKeyCustomAppThemeColors, colors.toJsonString());
    } else {
      _customAppThemeColorsLight = colors;
      await _prefs.setString(
          prefsKeyCustomAppThemeColorsLight, colors.toJsonString());
    }
    notifyListeners();
  }

  Future<void> setCustomMapThemeColors(
      CustomMapThemeColors colors, Brightness brightness) async {
    if (brightness == Brightness.dark) {
      _customMapThemeColorsDark = colors;
      await _prefs.setString(
          prefsKeyCustomMapThemeColors, colors.toJsonString());
    } else {
      _customMapThemeColorsLight = colors;
      await _prefs.setString(
          prefsKeyCustomMapThemeColorsLight, colors.toJsonString());
    }
    notifyListeners();
  }

  Future<void> setVisibleMapButtons(Set<MapButton> buttons) async {
    _visibleMapButtons = buttons;
    await _prefs.setStringList(
        prefsKeyVisibleMapButtons, buttons.map((b) => b.name).toList());
    notifyListeners();
  }

  Future<void> setTimelineSourceHidden(String source, bool hidden) async {
    if (!kTimelineSourceNames.contains(source)) return;
    final next = {..._timelineHiddenSources};
    hidden ? next.add(source) : next.remove(source);
    // At least one list stays shown.
    if (next.length >= kTimelineSourceNames.length) return;
    _timelineHiddenSources = next;
    await _prefs.setStringList(prefsKeyTimelineHiddenSources, next.toList()..sort());
    notifyListeners();
  }

  /// Notifies before it writes, as [setStatusCardDefault] does.
  Future<void> setDashboardFieldsDefault(VehicleDashboardFields config) async {
    if (config == _dashboardFieldsDefault) return;
    _dashboardFieldsDefault = config;
    notifyListeners();
    await _prefs.setStringList(prefsKeyChargingDashboardFields, config.charging);
    await _prefs.setStringList(prefsKeyDrivingDashboardFields, config.driving);
    await _prefs.setStringList(prefsKeyGeneratorDashboardFields, config.generator);
    await _setOrRemove(prefsKeyDashboardCustomMetrics,
        [for (final entry in config.encodedCustomMetrics) jsonEncode(entry)]);
  }

  /// Notifies before it writes, so a screen reading the card right after the
  /// call sees the new one.
  Future<void> setStatusCardDefault(VehicleStatusCardConfig config) async {
    if (config == _statusCardDefault) return;
    _statusCardDefault = config;
    notifyListeners();
    await _prefs.setStringList(prefsKeyBatteryCardFields, config.fields);
    await _prefs.setString(prefsKeyBatteryCardIcon, config.icon);
    await _setOrRemove(prefsKeyBatteryCardConditions, config.encodedConditions);
    // Always stored, even empty: see [prefsKeyBatteryCardLayout].
    await _prefs.setStringList(prefsKeyBatteryCardLayout, config.encodedPlacements);
    await _prefs.setBool(prefsKeyBatteryCardSocField, true);
    await _prefs.remove(prefsKeyBatteryCardSocSize);
    if (config.bar.isDefault) {
      await _prefs.remove(prefsKeyBatteryCardBar);
    } else {
      await _prefs.setString(prefsKeyBatteryCardBar, jsonEncode(config.bar.toJson()));
    }
    await _setOrRemove(prefsKeyBatteryCardCustomMetrics,
        [for (final entry in config.encodedCustomMetrics) jsonEncode(entry)]);
  }

  /// The app-wide bar; the default when absent or unreadable.
  BatteryCardBar _readBatteryCardBar() {
    final raw = _prefs.getString(prefsKeyBatteryCardBar);
    if (raw == null) return defaultBatteryCardBar;
    try {
      return BatteryCardBar.tryFromJson(jsonDecode(raw)) ?? defaultBatteryCardBar;
    } on FormatException {
      appLog('AppSettingsProvider: skipping unreadable battery card bar');
      return defaultBatteryCardBar;
    }
  }

  /// The styles stored under [key], skipping entries that do not parse.
  Map<String, CustomMetricStyle> _readCustomMetrics(String key) {
    final entries = <Object?>[];
    for (final raw in _prefs.getStringList(key) ?? const <String>[]) {
      try {
        entries.add(jsonDecode(raw));
      } on FormatException {
        appLog('AppSettingsProvider: skipping unreadable custom metric entry under $key');
      }
    }
    return decodeCustomMetrics(entries);
  }

  /// Stores [values], or removes the entry when empty.
  Future<void> _setOrRemove(String key, List<String> values) async {
    if (values.isEmpty) {
      await _prefs.remove(key);
    } else {
      await _prefs.setStringList(key, values);
    }
  }

  Future<void> setPushNotificationsEnabled(bool enabled) async {
    _pushNotificationsEnabled = enabled;
    await _prefs.setBool(prefsKeyPushNotificationsEnabled, enabled);
    notifyListeners();
  }

  Future<void> setAllowUnattendedDeepLinks(bool enabled) async {
    _allowUnattendedDeepLinks = enabled;
    await _prefs.setBool(prefsKeyAllowUnattendedDeepLinks, enabled);
    notifyListeners();
  }

  Future<void> setMapAutoZoom(bool enabled) async {
    if (_mapAutoZoom == enabled) return;
    _mapAutoZoom = enabled;
    await _prefs.setBool(prefsKeyMapAutoZoom, enabled);
    notifyListeners();
  }

  /// Stores an edited auto-zoom curve, normalized because the editor changes
  /// one stop at a time.
  Future<void> setAutoZoomCurve(AutoZoomCurve curve) async {
    final normalized = curve.normalized();
    if (_autoZoomCurve == normalized) return;
    _autoZoomCurve = normalized;
    await _prefs.setString(prefsKeyMapAutoZoomCurve, normalized.encode());
    notifyListeners();
  }

  /// Back to the shipped breakpoints.
  Future<void> resetAutoZoomCurve() async {
    if (_autoZoomCurve == AutoZoomCurve.defaults) return;
    _autoZoomCurve = AutoZoomCurve.defaults;
    await _prefs.remove(prefsKeyMapAutoZoomCurve);
    notifyListeners();
  }

  Future<void> setKeepScreenOn(bool enabled) async {
    _keepScreenOn = enabled;
    await _prefs.setBool(prefsKeyKeepScreenOn, enabled);
    _applyWakelock();
    notifyListeners();
  }

  Future<void> setLayoutEditorSnapToGrid(bool enabled) async {
    _layoutEditorSnapToGrid = enabled;
    await _prefs.setBool(prefsKeyLayoutEditorSnapToGrid, enabled);
    notifyListeners();
  }

  Future<void> setDashboardSpreadButtons(bool enabled) async {
    _dashboardSpreadButtons = enabled;
    await _prefs.setBool(prefsKeyDashboardSpreadButtons, enabled);
    notifyListeners();
  }

  Future<void> setMetricLayoutStyle(MetricLayoutStyle style) async {
    _metricLayoutStyle = style;
    await _prefs.setInt(prefsKeyMetricLayoutStyle, style.index);
    notifyListeners();
  }

  Future<void> setAutoBackupEnabled(bool enabled) async {
    _autoBackupEnabled = enabled;
    await _prefs.setBool(prefsKeyAutoBackupEnabled, enabled);
    notifyListeners();
  }

  /// Stores [name] as the server accepts it (`sanitizeBackupDeviceName`). Empty
  /// restores the model name.
  Future<void> setBackupDeviceName(String name) async {
    final cleaned = sanitizeBackupDeviceName(name);
    _backupDeviceName = cleaned;
    if (cleaned.isEmpty) {
      await _prefs.remove(prefsKeyBackupDeviceName);
    } else {
      await _prefs.setString(prefsKeyBackupDeviceName, cleaned);
    }
    notifyListeners();
  }

  /// Keeps the screen on while turn-by-turn navigation runs.
  void setNavigationWakelock(bool active) {
    if (_navigationWakelockActive == active) return;
    _navigationWakelockActive = active;
    _applyWakelock();
  }

  void _applyWakelock() {
    // Errors are swallowed: without the platform channel (a device or test
    // binding) an unhandled rejection would take down the caller, including the
    // initial settings load.
    unawaited(
      WakelockPlus.toggle(enable: _keepScreenOn || _navigationWakelockActive)
          .catchError((Object e) {
        appLog('AppSettingsProvider: wakelock toggle failed: $e');
      }),
    );
  }

  String formatPressure(AppLocalizations l10n, dynamic kpaValue) {
    if (kpaValue == null || kpaValue is! num) return l10n.valueNotAvailable;

    double val = kpaValue.toDouble();

    switch (_pressureUnit) {
      case PressureUnit.bar:
        return l10n.pressureValueInBar(_formatDecimal(val / 100.0, 2));
      case PressureUnit.psi:
        return l10n.pressureValueInPsi(_formatDecimal(val * 0.145038, 1));
      case PressureUnit.kpa:
        return l10n.pressureValueInKpa(_formatDecimal(val, 0));
    }
  }

  String formatConsumption(AppLocalizations l10n, dynamic value) {
    if (value == null || value is! num) return l10n.valueNotAvailable;

    double val = value.toDouble();
    if (val < 0) return l10n.valueNotAvailable;

    // imperialConverted: the value is metric (Wh/km). imperial: already
    // imperial.
    if (unitSystem == UnitSystem.imperial ||
        unitSystem == UnitSystem.imperialConverted) {
      // Wh/km to Wh/mi
      double convertedVal =
          unitSystem == UnitSystem.imperialConverted ? val * 1.60934 : val;

      switch (_consumptionUnit) {
        case ConsumptionUnit.kwhPer100km:
          return l10n.consumptionValueInKwhPer100mi(
              _formatDecimal(convertedVal / 10, 1));
        case ConsumptionUnit.whPerKm:
          return l10n.consumptionValueInWhPerMi(_formatDecimal(convertedVal, 0));
      }
    } else {
      switch (_consumptionUnit) {
        case ConsumptionUnit.kwhPer100km:
          return l10n.consumptionValueInKwhPer100km(_formatDecimal(val / 10, 1));
        case ConsumptionUnit.whPerKm:
          return l10n.consumptionValueInWhPerKm(_formatDecimal(val, 0));
      }
    }
  }

  String formatDistance(AppLocalizations l10n, dynamic value,
      {int precision = 1}) {
    if (value == null || value is! num) return l10n.valueNotAvailable;
    double val = value.toDouble();
    if (val < 0) return l10n.valueNotAvailable;

    final formattedValue = _formatDecimal(distanceInDisplayUnit(val), precision);

    if (unitSystem == UnitSystem.imperial ||
        unitSystem == UnitSystem.imperialConverted) {
      return l10n.trip_mi(formattedValue);
    }
    return l10n.trip_km(formattedValue);
  }

  /// A distance in kilometres in the display unit, unformatted, for charts.
  /// Same rule as [formatDistance]: only [UnitSystem.imperialConverted]
  /// converts.
  double distanceInDisplayUnit(double km) =>
      unitSystem == UnitSystem.imperialConverted ? km * 0.621371 : km;

  /// The unit of [distanceInDisplayUnit].
  String get distanceUnitSymbol =>
      unitSystem == UnitSystem.imperial ||
              unitSystem == UnitSystem.imperialConverted
          ? 'mi'
          : 'km';

  /// A trip's distance: the server's own miles when the user reads miles and it
  /// sent them, else the kilometres converted; null with neither.
  String? formatTripDistance(AppLocalizations l10n,
      {double? km, double? miles}) {
    if (showsImperial(unitSystem) && miles != null) {
      return l10n.trip_mi(miles.toStringAsFixed(1));
    }
    if (km != null) return formatDistance(l10n, km);
    return null;
  }

  String formatSmallDistance(AppLocalizations l10n, dynamic value,
      {int precision = 0}) {
    if (value == null || value is! num) return l10n.valueNotAvailable;
    double val = value.toDouble();
    if (val < 0) return l10n.valueNotAvailable;

    if (unitSystem == UnitSystem.imperialConverted) {
      val = val * 3.28084; // meters to feet
    }

    final formattedValue = _formatDecimal(val, precision);

    if (unitSystem == UnitSystem.imperial ||
        unitSystem == UnitSystem.imperialConverted) {
      return l10n.distance_ft(formattedValue);
    }
    return l10n.distance_m(formattedValue);
  }

  /// Formats a navigation distance given in meters. Unlike
  /// [formatSmallDistance] the source is always metric (phone GPS, route
  /// geometry), so BOTH imperial modes convert.
  String formatNavDistance(AppLocalizations l10n, double meters) {
    final imperial = unitSystem == UnitSystem.imperial ||
        unitSystem == UnitSystem.imperialConverted;
    if (imperial) {
      final feet = meters * 3.28084;
      if (feet < 1000) {
        return l10n.distance_ft('${(feet / 10).round() * 10}');
      }
      final miles = meters / 1609.344;
      return l10n.trip_mi(_formatDecimal(miles, 1));
    }
    if (meters < 100) return l10n.distance_m('${meters.round()}');
    if (meters < 1000) return l10n.distance_m('${(meters / 10).round() * 10}');
    return l10n.trip_km(_formatDecimal(meters / 1000.0, 1));
  }

  String formatSpeed(AppLocalizations l10n, dynamic value,
      {int precision = 0}) {
    if (value == null || value is! num) return l10n.valueNotAvailable;
    double val = value.toDouble();
    if (val < 0) return l10n.valueNotAvailable;

    if (unitSystem == UnitSystem.imperialConverted) {
      val = val * 0.621371; // km/h to mph
    }

    final formattedValue = _formatDecimal(val, precision);

    if (unitSystem == UnitSystem.imperial ||
        unitSystem == UnitSystem.imperialConverted) {
      return l10n.trip_mph(formattedValue);
    }
    return l10n.trip_kph(formattedValue);
  }

  /// A bare localized number with at most [precision] decimals (a cap, not a
  /// width: [_formatDecimal]).
  String formatNumber(dynamic value, {int precision = 2}) {
    if (value == null || value is! num) return 'N/A';
    if (value.isNaN || value.isInfinite) return 'N/A';
    return _formatDecimal(value, precision);
  }

  String get temperatureUnitSymbol {
    if (_temperatureUnit == TemperatureUnit.fahrenheit ||
        _temperatureUnit == TemperatureUnit.fahrenheitConverted) {
      return '°F';
    }
    return '°C';
  }

  /// [value] in the display unit, unformatted, for charts. Same rule as
  /// [formatTemperature]: only [TemperatureUnit.fahrenheitConverted] converts.
  double temperatureInDisplayUnit(double value) =>
      _temperatureUnit == TemperatureUnit.fahrenheitConverted
          ? (value * 9.0 / 5.0) + 32.0
          : value;

  String formatTemperature(AppLocalizations l10n, dynamic value,
      {int precision = 1}) {
    if (value == null || value is! num) return l10n.valueNotAvailable;
    return _temperatureText(
        l10n, temperatureInDisplayUnit(value.toDouble()), precision);
  }

  /// A difference between temperatures, such as a standard deviation: scaled to
  /// the display unit without the 32° offset of [formatTemperature].
  String formatTemperatureDifference(AppLocalizations l10n, dynamic value,
      {int precision = 1}) {
    if (value == null || value is! num) return l10n.valueNotAvailable;
    final val = _temperatureUnit == TemperatureUnit.fahrenheitConverted
        ? value * 9.0 / 5.0
        : value.toDouble();
    return _temperatureText(l10n, val, precision);
  }

  String _temperatureText(AppLocalizations l10n, double val, int precision) {
    final formattedValue =
        _formatDecimal(val, precision, locale: _temperatureFormattingLocale);

    if (_temperatureUnit == TemperatureUnit.fahrenheit ||
        _temperatureUnit == TemperatureUnit.fahrenheitConverted) {
      return l10n.temperatureValueInFahrenheit(formattedValue);
    }
    return l10n.temperatureValueInCelsius(formattedValue);
  }
}
