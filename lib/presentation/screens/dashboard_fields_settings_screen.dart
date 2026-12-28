import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';
import 'package:ovms_connect/core/models/ovms_metric_catalog.dart';
import 'package:ovms_connect/core/models/vehicle_status_card.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/models/vehicle_dashboard_fields.dart';
import 'package:ovms_connect/core/providers/vehicle_dashboard_access.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/battery_card_icons.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/battery_status_card.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/dashboard_common.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:ovms_connect/presentation/widgets/dashboard_config_dialogs.dart'
    show DashboardButtonsEditor;
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/models/custom_metric_style.dart';
import 'package:ovms_connect/core/utils/custom_metric_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PredefSpec {
  final String id;
  final String Function(AppLocalizations) labelFn;
  final IconData icon;
  const _PredefSpec({required this.id, required this.labelFn, required this.icon});
}

// Top-level functions, so the specs can be `const`.
String _lnChargeEff(AppLocalizations l) => l.dashboard_chargerEfficiency;
String _lnChargePower(AppLocalizations l) => l.dashboard_chargerPower;
String _lnChargeKwh(AppLocalizations l) => l.dashboard_chargedEnergy;
String _lnVoltage(AppLocalizations l) => l.dashboard_voltage;
String _lnCurrent(AppLocalizations l) => l.dashboard_current;
String _lnLimit(AppLocalizations l) => l.dashboard_limit;
String _lnChargeTemp(AppLocalizations l) => l.dashboard_chargerTemp;
String _lnChargeType(AppLocalizations l) => l.dashboard_chargerType;
String _lnGenEff(AppLocalizations l) => l.dashboard_generatorEfficiency;
String _lnGenPower(AppLocalizations l) => l.dashboard_generatorPower;
String _lnGenKwh(AppLocalizations l) => l.dashboard_generatedEnergy;
String _lnGenMode(AppLocalizations l) => l.dashboard_generatorMode;
String _lnInvEff(AppLocalizations l) => l.dashboard_inverterEfficiency;
String _lnTripDist(AppLocalizations l) => l.dashboard_tripDistance;
String _lnEnergyUsed(AppLocalizations l) => l.dashboard_energyUsed;
String _lnEnergyRegen(AppLocalizations l) => l.dashboard_energyRegen;
String _lnAvgConsumption(AppLocalizations l) => l.dashboard_avgConsumption;
String _lnRange(AppLocalizations l) => l.topicDisplayName_v_b_range_est;
String _lnSoc(AppLocalizations l) => l.topicDisplayName_v_b_soc;
String _lnBatteryTemp(AppLocalizations l) => l.topicDisplayName_v_b_temp;
String _lnBatteryPower(AppLocalizations l) => l.dashboardFields_batteryPower;
String _lnChargingLoss(AppLocalizations l) => l.dashboardFields_chargingLoss;
String _lnChargeTimes(AppLocalizations l) => l.dashboardFields_chargeTimes;

/// The battery card's fields; see `batteryCardFieldMetricPaths`.
const _batteryPredef = <_PredefSpec>[
  _PredefSpec(id: batteryCardSocField, labelFn: _lnSoc, icon: Icons.battery_charging_full_outlined),
  _PredefSpec(id: 'battery_range', labelFn: _lnRange, icon: Icons.route_outlined),
  _PredefSpec(id: 'battery_temp', labelFn: _lnBatteryTemp, icon: Icons.thermostat_outlined),
  _PredefSpec(id: 'battery_power', labelFn: _lnBatteryPower, icon: Icons.electric_bolt_outlined),
  _PredefSpec(id: 'battery_charge_loss', labelFn: _lnChargingLoss, icon: Icons.south_west_rounded),
  _PredefSpec(id: 'battery_charge_times', labelFn: _lnChargeTimes, icon: Icons.timer_outlined),
];

const _chargingPredef = <_PredefSpec>[
  _PredefSpec(id: 'charge_efficiency', labelFn: _lnChargeEff, icon: Icons.insights_outlined),
  _PredefSpec(id: 'charge_power', labelFn: _lnChargePower, icon: Icons.offline_bolt_outlined),
  _PredefSpec(id: 'charge_kwh', labelFn: _lnChargeKwh, icon: Icons.local_gas_station_outlined),
  _PredefSpec(id: 'charge_voltage', labelFn: _lnVoltage, icon: Icons.electrical_services_outlined),
  _PredefSpec(id: 'charge_current', labelFn: _lnCurrent, icon: Icons.waves_outlined),
  _PredefSpec(id: 'charge_limit', labelFn: _lnLimit, icon: Icons.speed_outlined),
  _PredefSpec(id: 'charge_temp', labelFn: _lnChargeTemp, icon: Icons.thermostat_outlined),
  _PredefSpec(id: 'charge_type', labelFn: _lnChargeType, icon: Icons.settings_input_component_outlined),
];

const _drivingPredef = <_PredefSpec>[
  _PredefSpec(id: 'driving_inverter_efficiency', labelFn: _lnInvEff, icon: Icons.insights_outlined),
  _PredefSpec(id: 'driving_trip_distance', labelFn: _lnTripDist, icon: Icons.social_distance_outlined),
  _PredefSpec(id: 'driving_energy_used', labelFn: _lnEnergyUsed, icon: Icons.battery_charging_full_outlined),
  _PredefSpec(id: 'driving_energy_regen', labelFn: _lnEnergyRegen, icon: Icons.replay_circle_filled_outlined),
  _PredefSpec(id: 'driving_avg_consumption', labelFn: _lnAvgConsumption, icon: Icons.trending_up_outlined),
];

const _generatorPredef = <_PredefSpec>[
  _PredefSpec(id: 'generator_efficiency', labelFn: _lnGenEff, icon: Icons.insights_outlined),
  _PredefSpec(id: 'generator_power', labelFn: _lnGenPower, icon: Icons.offline_bolt_outlined),
  _PredefSpec(id: 'generator_kwh', labelFn: _lnGenKwh, icon: Icons.local_gas_station_outlined),
  _PredefSpec(id: 'generator_voltage', labelFn: _lnVoltage, icon: Icons.electrical_services_outlined),
  _PredefSpec(id: 'generator_current', labelFn: _lnCurrent, icon: Icons.waves_outlined),
  _PredefSpec(id: 'generator_limit', labelFn: _lnLimit, icon: Icons.speed_outlined),
  _PredefSpec(id: 'generator_mode', labelFn: _lnGenMode, icon: Icons.settings_input_component_outlined),
];

const _allPredef = <_PredefSpec>[
  ..._chargingPredef,
  ..._drivingPredef,
  ..._generatorPredef,
  ..._batteryPredef,
];

/// The label of a field id (predefined or raw metric path).
String _labelForId(String id, AppLocalizations l10n) {
  for (final spec in _allPredef) {
    if (spec.id == id) return spec.labelFn(l10n).replaceAll(':', '').trim();
  }
  return labelForMetricPath(id);
}

/// The icon of a field id (predefined or raw metric path).
IconData _iconForId(String id) {
  for (final spec in _allPredef) {
    if (spec.id == id) return spec.icon;
  }
  return iconForMetricPath(id);
}

/// Whether [id] is a raw metric path rather than a predefined field id.
bool _isRawPath(String id) => id.contains('/');

String _translateCategory(String name, AppLocalizations l10n) => switch (name) {
  'Battery' => l10n.dashboardFields_categoryBattery,
  'Charging' => l10n.dashboardFields_categoryCharging,
  'Generator' => l10n.dashboardFields_categoryGenerator,
  'Motor / Inverter' => l10n.dashboardFields_categoryMotorInverter,
  'Environment' => l10n.dashboardFields_categoryEnvironment,
  'Position' => l10n.dashboardFields_categoryPosition,
  'Doors' => l10n.dashboardFields_categoryDoors,
  'Tires' => l10n.dashboardFields_categoryTires,
  'Vehicle' => l10n.dashboardFields_categoryVehicle,
  'Module' => l10n.dashboardFields_categoryModule,
  'Network' => l10n.dashboardFields_categoryNetwork,
  'Server' => l10n.dashboardFields_categoryServer,
  _ => name,
};

enum _DashboardTabMode { charging, driving, generator }

/// Metric path behind a field id. The only source for the preview, its
/// subscription and the dashboard: a field missing from the subscription
/// would render stale.
String? _pathForFieldId(String id) => metricPathForDashboardField(id);

String _previewValueForField(
  String id,
  OvmsDataProvider provider,
  AppSettingsProvider settings,
  AppLocalizations l10n,
  Map<String, CustomMetricStyle> customMetrics,
) {
  final path = _pathForFieldId(id);
  if (path == null) return '—';
  final raw = provider.getMetric(path);
  if (raw == null) return '—';

  if (dashboardFieldMetricPaths.containsKey(id)) {
    return _formatPredefValue(id, raw, settings, l10n);
  }

  // Raw metric path, formatted exactly as on the dashboard.
  return formatRawDashboardValue(
        raw,
        settings,
        yes: l10n.widget_metricCard_yes,
        no: l10n.widget_metricCard_no,
        unit: customMetrics[id]?.unit,
      ) ??
      '—';
}

String _formatPredefValue(
  String id,
  dynamic raw,
  AppSettingsProvider settings,
  AppLocalizations l10n,
) {
  num? n;
  if (raw is num) {
    n = raw;
  } else if (raw is String) {
    n = num.tryParse(raw);
  }

  switch (id) {
    case 'charge_efficiency':
    case 'generator_efficiency':
    case 'driving_inverter_efficiency':
      return n != null ? '${settings.formatNumber(n, precision: 1)} %' : '—';
    case 'charge_power':
    case 'generator_power':
      return n != null ? '${settings.formatNumber(n, precision: 1)} kW' : '—';
    case 'charge_kwh':
    case 'generator_kwh':
    case 'driving_energy_used':
    case 'driving_energy_regen':
      return n != null ? '${settings.formatNumber(n, precision: 2)} kWh' : '—';
    case 'charge_voltage':
    case 'generator_voltage':
      return n != null ? '${settings.formatNumber(n, precision: 1)} V' : '—';
    case 'charge_current':
    case 'generator_current':
      return n != null ? '${settings.formatNumber(n, precision: 1)} A' : '—';
    case 'charge_limit':
    case 'generator_limit':
      return n != null ? '${settings.formatNumber(n, precision: 0)} A' : '—';
    case 'charge_temp':
      return settings.formatTemperature(l10n, raw);
    case 'driving_trip_distance':
      return settings.formatDistance(l10n, raw);
    case 'driving_avg_consumption':
      return settings.formatConsumption(l10n, raw);
    default:
      if (raw is String && raw.isNotEmpty) return raw;
      return raw.toString();
  }
}

class DashboardFieldsSettingsScreen extends StatefulWidget {
  /// [buttonsSection] opens the *Buttons* tab, anything else the first one.
  final String? initialSection;

  const DashboardFieldsSettingsScreen({super.key, this.initialSection});

  /// The settings search's id for the *Buttons* tab.
  static const String buttonsSection = 'dashboard_buttons';

  @override
  State<DashboardFieldsSettingsScreen> createState() =>
      _DashboardFieldsSettingsScreenState();
}

class _DashboardFieldsSettingsScreenState
    extends State<DashboardFieldsSettingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  /// The one-off hint up, if any. [_ScreenHint.fields] points at the tabs and
  /// at the first tab's drag handle and preview; that tab is the only one built
  /// on open, so only it gets those keys. The other two hints belong to the
  /// vehicle status card: its tab, and its editor on the first visit.
  _ScreenHint? _activeHint;
  final GlobalKey _tabsKey = GlobalKey();
  final GlobalKey _handleKey = GlobalKey();
  final GlobalKey _previewKey = GlobalKey();
  final GlobalKey _statusTabKey = GlobalKey();
  final GlobalKey _statusCanvasKey = GlobalKey();
  final GlobalKey _statusDragKey = GlobalKey();
  static const int _statusTabIndex = 3;
  static const int _buttonsTabIndex = 4;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialSection ==
              DashboardFieldsSettingsScreen.buttonsSection
          ? _buttonsTabIndex
          : 0,
    )
      ..addListener(_onTabChanged);
    _maybeShowHint();
  }

  /// Marked as seen when shown, not when dismissed, so a killed app does not
  /// show it again.
  ///
  /// The tabs step already names the vehicle status tab, so it also marks
  /// [FeatureHint.vehicleStatusTab] as seen.
  Future<void> _maybeShowHint() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (!FeatureHintStore.wasSeen(prefs, FeatureHint.dashboardFields)) {
      setState(() => _activeHint = _ScreenHint.fields);
      await FeatureHintStore.markSeen(prefs, FeatureHint.dashboardFields);
      await FeatureHintStore.markSeen(prefs, FeatureHint.vehicleStatusTab);
      return;
    }
    if (!FeatureHintStore.wasSeen(prefs, FeatureHint.vehicleStatusTab)) {
      setState(() => _activeHint = _ScreenHint.statusTab);
      await FeatureHintStore.markSeen(prefs, FeatureHint.vehicleStatusTab);
    }
  }

  /// Shows the vehicle status tab's hint on its first visit: a frame after the
  /// switch, once the card exists, and never over another hint.
  void _onTabChanged() {
    if (_tabController.indexIsChanging || _tabController.index != _statusTabIndex) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _activeHint != null) return;
      if (_tabController.index != _statusTabIndex) return;
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _activeHint != null) return;
      if (FeatureHintStore.wasSeen(prefs, FeatureHint.vehicleStatusEditor)) return;
      setState(() => _activeHint = _ScreenHint.statusEditor);
      await FeatureHintStore.markSeen(prefs, FeatureHint.vehicleStatusEditor);
    });
  }

  /// Row steps (handle, drag) are only offered while there is a row or reading;
  /// otherwise the key has no target and the text would float unanchored.
  List<FeatureHintStep> _hintSteps(_ScreenHint hint, AppLocalizations l10n) => switch (hint) {
        _ScreenHint.fields => [
            FeatureHintStep(
              target: _tabsKey,
              title: l10n.settings_dashboardFields,
              text: l10n.dashboardFieldsHint_tabs,
            ),
            if (_handleKey.currentContext != null)
              FeatureHintStep(
                target: _handleKey,
                title: l10n.settings_dashboardFields,
                text: l10n.dashboardFieldsHint_handle,
              ),
            // Absent when the screen was opened on the buttons tab.
            if (_previewKey.currentContext != null)
              FeatureHintStep(
                target: _previewKey,
                title: l10n.dashboardFields_previewTooltip,
                text: l10n.dashboardFieldsHint_preview,
              ),
          ],
        _ScreenHint.statusTab => [
            FeatureHintStep(
              target: _statusTabKey,
              title: l10n.dashboardFields_batteryTab,
              text: l10n.vehicleStatusHint_tab,
            ),
          ],
        _ScreenHint.statusEditor => [
            FeatureHintStep(
              target: _statusCanvasKey,
              title: l10n.dashboardFields_batteryTab,
              text: l10n.vehicleStatusHint_canvas,
            ),
            if (_statusDragKey.currentContext != null)
              FeatureHintStep(
                target: _statusDragKey,
                title: l10n.dashboardFields_position,
                text: l10n.vehicleStatusHint_drag,
              ),
          ],
      };

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // A vehicle switch with the screen open (tablet pane) rebuilds the tabs for
    // the new vehicle.
    final vehicleId = context.select<OvmsDataProvider, String?>((p) => p.activeVehicle?.id);
    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings_dashboardFields),
        bottom: TabBar(
          key: _tabsKey,
          controller: _tabController,
          // Five tabs with long localized titles do not fit a 360 dp phone.
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: l10n.dashboardFields_chargingTab),
            Tab(text: l10n.dashboardFields_drivingTab),
            Tab(text: l10n.dashboardFields_generatorTab),
            Tab(key: _statusTabKey, text: l10n.dashboardFields_batteryTab),
            Tab(text: l10n.dashboardFields_buttonsTab),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _FieldsTab(
            predefinedSpecs: _chargingPredef,
            previewBuilder: (f) =>
                _DashboardPreviewSheet(mode: _DashboardTabMode.charging, fields: f),
            key: ValueKey('charging:$vehicleId'),
            getFields: (c) => c.readDashboardFields().charging,
            setFields: (c, f) => c.updateDashboardFields(
                (d) => d.withFields(DashboardDetailMode.charging, f)),
            watchCustomMetrics: (c) => c.watchDashboardFields().customMetrics,
            setCustomMetric: (c, id, style) =>
                c.updateDashboardFields((d) => d.withCustomMetric(id, style)),
            resetToDefault: (c) => c.updateDashboardFields((d) => d.withFields(
                DashboardDetailMode.charging, defaultChargingDashboardFields)),
            hintHandleKey: _handleKey,
            hintPreviewKey: _previewKey,
          ),
          _FieldsTab(
            predefinedSpecs: _drivingPredef,
            previewBuilder: (f) =>
                _DashboardPreviewSheet(mode: _DashboardTabMode.driving, fields: f),
            key: ValueKey('driving:$vehicleId'),
            getFields: (c) => c.readDashboardFields().driving,
            setFields: (c, f) => c.updateDashboardFields(
                (d) => d.withFields(DashboardDetailMode.driving, f)),
            watchCustomMetrics: (c) => c.watchDashboardFields().customMetrics,
            setCustomMetric: (c, id, style) =>
                c.updateDashboardFields((d) => d.withCustomMetric(id, style)),
            resetToDefault: (c) => c.updateDashboardFields((d) =>
                d.withFields(DashboardDetailMode.driving, defaultDrivingDashboardFields)),
          ),
          _FieldsTab(
            predefinedSpecs: _generatorPredef,
            previewBuilder: (f) =>
                _DashboardPreviewSheet(mode: _DashboardTabMode.generator, fields: f),
            key: ValueKey('generator:$vehicleId'),
            getFields: (c) => c.readDashboardFields().generator,
            setFields: (c, f) => c.updateDashboardFields(
                (d) => d.withFields(DashboardDetailMode.generator, f)),
            watchCustomMetrics: (c) => c.watchDashboardFields().customMetrics,
            setCustomMetric: (c, id, style) =>
                c.updateDashboardFields((d) => d.withCustomMetric(id, style)),
            resetToDefault: (c) => c.updateDashboardFields((d) => d.withFields(
                DashboardDetailMode.generator, defaultGeneratorDashboardFields)),
          ),
          _StatusCardEditor(
            key: ValueKey('status:$vehicleId'),
            hintCanvasKey: _statusCanvasKey,
            hintDragKey: _statusDragKey,
          ),
          // The same editor as in the commands screen's dialog.
          ListView(
            key: ValueKey('buttons:$vehicleId'),
            padding: withBottomSystemInset(context, const EdgeInsets.all(16)),
            children: const [DashboardButtonsEditor()],
          ),
        ],
      ),
    );

    // The scaffold is always a child of this stack, hint or no hint: moving it
    // would rebuild the tabs and lose the selected one.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_activeHint case final hint?)
          FeatureHintOverlay(
            key: ValueKey(hint),
            steps: _hintSteps(hint, l10n),
            onDismissed: () => setState(() => _activeHint = null),
          ),
      ],
    );
  }
}

/// Asks before a tab is reset to its defaults.
Future<bool> _confirmReset(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.dashboardFields_resetTooltip),
      content: Text(l10n.dashboardFields_resetMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l10n.dashboardFields_cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l10n.dashboardFields_resetConfirm),
        ),
      ],
    ),
  );
  return confirmed == true;
}

enum _ScreenHint { fields, statusTab, statusEditor }

class _FieldsTab extends StatefulWidget {
  final List<_PredefSpec> predefinedSpecs;

  /// Builds the preview sheet for the current fields.
  final Widget Function(List<String> fields) previewBuilder;
  final List<String> Function(BuildContext) getFields;
  final Future<void> Function(BuildContext, List<String>) setFields;

  /// The tab's custom metric styles, watched so a row follows the dialog, and
  /// the setter (an empty style resets the metric).
  final Map<String, CustomMetricStyle> Function(BuildContext) watchCustomMetrics;
  final Future<void> Function(BuildContext, String id, CustomMetricStyle style) setCustomMetric;

  /// Hint targets: the first row's drag handle and the preview button. Set only
  /// on the tab shown on open.
  final GlobalKey? hintHandleKey;
  final GlobalKey? hintPreviewKey;

  /// Resets this tab to its defaults, for the active vehicle or app-wide when
  /// none is selected.
  final Future<void> Function(BuildContext) resetToDefault;

  const _FieldsTab({
    super.key,
    required this.predefinedSpecs,
    required this.previewBuilder,
    required this.getFields,
    required this.setFields,
    required this.watchCustomMetrics,
    required this.setCustomMetric,
    required this.resetToDefault,
    this.hintHandleKey,
    this.hintPreviewKey,
  });

  @override
  State<_FieldsTab> createState() => _FieldsTabState();
}

class _FieldsTabState extends State<_FieldsTab> {
  static const int _maxFields = 10;

  List<String> _selected = [];
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _selected = List<String>.from(widget.getFields(context));
      _initialized = true;
    }
  }

  void _save() {
    unawaited(
        reportDashboardSaveFailure(context, widget.setFields(context, _selected)));
  }

  void _removeAt(int index) {
    setState(() => _selected.removeAt(index));
    _save();
  }

  Future<void> _resetToDefault() async {
    if (!await _confirmReset(context) || !mounted) return;
    await reportDashboardSaveFailure(context, widget.resetToDefault(context));
    if (!mounted) return;
    // [_selected] is this tab's own copy; read back what was stored.
    setState(() => _selected = List<String>.from(widget.getFields(context)));
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      // onReorderItem already adjusts newIndex.
      final item = _selected.removeAt(oldIndex);
      _selected.insert(newIndex, item);
    });
    _save();
  }

  void _showPreview() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => widget.previewBuilder(List.from(_selected)),
    );
  }

  /// Asks how the custom metric [id] is shown: short name, unit, icon.
  Future<void> _editCustomMetric(String id, String label, CustomMetricStyle? current) async {
    final picked = await showDialog<CustomMetricStyle>(
      context: context,
      builder: (_) => _CustomMetricDialog(
        title: label,
        catalogIcon: iconForMetricPath(id),
        initial: current ?? CustomMetricStyle.none,
      ),
    );
    if (picked != null && mounted) {
      await reportDashboardSaveFailure(
          context, widget.setCustomMetric(context, id, picked));
    }
  }

  Future<void> _addMetric() async {
    final l10n = AppLocalizations.of(context)!;
    final vehicleSpecificPaths = vehicleSpecificDashboardPaths(
      context.read<OvmsDataProvider>().getVehicleSpecificMetricsData().keys,
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => _MetricPickerDialog(
        predefinedSpecs: widget.predefinedSpecs,
        vehicleSpecificPaths: vehicleSpecificPaths,
        alreadySelected: Set.from(_selected),
        l10n: l10n,
      ),
    );
    if (result != null && mounted) {
      setState(() => _selected.add(result));
      _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final atMax = _selected.length >= _maxFields;
    final vehicleName = context.select<OvmsDataProvider, String?>(
        (p) => p.activeVehicle?.displayName);
    final customMetrics = widget.watchCustomMetrics(context);

    return Column(
      children: [
        if (vehicleName != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                l10n.dashboardFields_forVehicle(vehicleName),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              Text(
                l10n.dashboardFields_selectedCount(_selected.length),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const Spacer(),
              if (atMax)
                Text(
                  l10n.dashboardFields_maxReached,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.restart_alt),
                tooltip: l10n.dashboardFields_resetTooltip,
                onPressed: _resetToDefault,
                iconSize: 20,
              ),
              IconButton(
                key: widget.hintPreviewKey,
                icon: const Icon(Icons.visibility_outlined),
                tooltip: l10n.dashboardFields_previewTooltip,
                onPressed: _showPreview,
                iconSize: 20,
              ),
            ],
          ),
        ),
        Expanded(
          child: _selected.isEmpty
              ? _EmptyState(onAdd: _addMetric)
              : CustomScrollView(
                  slivers: [
                    SliverReorderableList(
                      itemCount: _selected.length,
                      onReorderItem: _onReorder,
                      // The dragged row is drawn in the overlay, where no Material is above
                      // it and its ListTile fails; hence a card of its own.
                      proxyDecorator: (child, index, animation) => AnimatedBuilder(
                        animation: animation,
                        builder: (context, child) => Material(
                          elevation: 6 * Curves.easeInOut.transform(animation.value),
                          color: theme.cardTheme.color ?? theme.colorScheme.surface,
                          shadowColor: AppColors.shadow,
                          borderRadius: BorderRadius.circular(8),
                          child: child,
                        ),
                        child: child,
                      ),
                      itemBuilder: (context, index) {
                        final id = _selected[index];
                        final label = _labelForId(id, l10n);
                        final isRaw = _isRawPath(id);
                        final style = isRaw ? customMetrics[id] : null;
                        // The title keeps the catalog name, which identifies the metric; the
                        // short name is in the link below.
                        final icon = isRaw ? customMetricIcon(id, style) : _iconForId(id);
                        return ReorderableDragStartListener(
                          key: ValueKey(id),
                          index: index,
                          child: ListTile(
                            leading: Icon(icon, color: AppColors.iconDefault),
                            title: Text(label),
                            subtitle: isRaw
                                ? Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        id,
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                                          fontFamily: 'DroidSansMono',
                                          fontSize: 11,
                                        ),
                                      ),
                                      _CustomMetricLink(
                                        style: style,
                                        onTap: () => _editCustomMetric(id, label, style),
                                      ),
                                    ],
                                  )
                                : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(
                                    Icons.remove_circle_outline,
                                    color: theme.colorScheme.error.withValues(alpha: 0.8),
                                  ),
                                  onPressed: () => _removeAt(index),
                                  tooltip: l10n.dashboardFields_removeTooltip,
                                ),
                                Icon(
                                  Icons.drag_handle,
                                  key: index == 0 ? widget.hintHandleKey : null,
                                  color: AppColors.textTertiary,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: atMax ? null : _addMetric,
                icon: const Icon(Icons.add),
                label: Text(l10n.dashboardFields_addMetric),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.dashboard_customize_outlined,
            size: 48,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context)!.dashboardFields_emptyMessage,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: Text(AppLocalizations.of(context)!.dashboardFields_addMetric),
          ),
        ],
      ),
    );
  }
}

class _DashboardPreviewSheet extends StatelessWidget {
  final _DashboardTabMode mode;
  final List<String> fields;

  const _DashboardPreviewSheet({required this.mode, required this.fields});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    // Subscribe to exactly the metrics of the previewed fields.
    final ovmsProvider = context.watchMetrics(
      fields.map(_pathForFieldId).whereType<String>().toList(),
    );
    final settings = context.watch<AppSettingsProvider>();
    final customMetrics = context.readDashboardFields().customMetrics;

    final (IconData modeIcon, Color modeColor, String modeTitle) = switch (mode) {
      _DashboardTabMode.charging => (
        Icons.power_outlined,
        AppColors.success,
        l10n.dashboard_chargingDetailsTitle,
      ),
      _DashboardTabMode.generator => (
        Icons.power_off_outlined,
        AppColors.warning,
        l10n.dashboard_generatorDetailsTitle,
      ),
      _DashboardTabMode.driving => (
        Icons.directions_car_filled_outlined,
        AppColors.info,
        l10n.dashboard_drivingTripDetailsTitle,
      ),
    };

    final metricRows = fields.map((id) {
      final value = _previewValueForField(id, ovmsProvider, settings, l10n, customMetrics);
      final style = _isRawPath(id) ? customMetrics[id] : null;
      final label = style?.label ?? _labelForId(id, l10n);
      final icon = _isRawPath(id) ? customMetricIcon(id, style) : _iconForId(id);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5.0),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.iconDefault.withValues(alpha: 0.8)),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
            Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      );
    }).toList();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.cardTheme.color,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.cardBorder.withValues(alpha: 0.4),
                  width: 0.8,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(modeIcon, color: modeColor, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        modeTitle,
                        style: theme.textTheme.titleMedium?.copyWith(color: modeColor),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (fields.isEmpty)
                    Text(
                      l10n.dashboardFields_emptyMessage,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      ),
                    )
                  else
                    ...metricRows,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricPickerDialog extends StatefulWidget {
  final List<_PredefSpec> predefinedSpecs;

  /// The `x…` metrics the active vehicle reports, as offered by
  /// [vehicleSpecificDashboardPaths].
  final List<String> vehicleSpecificPaths;
  final Set<String> alreadySelected;
  final AppLocalizations l10n;

  const _MetricPickerDialog({
    required this.predefinedSpecs,
    required this.vehicleSpecificPaths,
    required this.alreadySelected,
    required this.l10n,
  });

  @override
  State<_MetricPickerDialog> createState() => _MetricPickerDialogState();
}

class _MetricPickerDialogState extends State<_MetricPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<_PredefSpec> get _availablePredef => widget.predefinedSpecs
      .where((s) => !widget.alreadySelected.contains(s.id))
      .toList();

  List<String> get _availableVehicleSpecific => widget.vehicleSpecificPaths
      .where((p) => !widget.alreadySelected.contains(p))
      .toList();

  // Matches among all entries not already selected.
  List<({String id, String label, IconData icon, bool isPredefined})> get _searchResults {
    final q = _query.toLowerCase();
    final results = <({String id, String label, IconData icon, bool isPredefined})>[];

    for (final spec in _availablePredef) {
      final label = spec.labelFn(widget.l10n).replaceAll(':', '').trim();
      if (label.toLowerCase().contains(q) || spec.id.toLowerCase().contains(q)) {
        results.add((id: spec.id, label: label, icon: spec.icon, isPredefined: true));
      }
    }

    for (final cat in ovmsMetricCatalog) {
      for (final e in cat.entries) {
        if (widget.alreadySelected.contains(e.path)) continue;
        if (e.label.toLowerCase().contains(q) ||
            e.path.toLowerCase().contains(q) ||
            cat.name.toLowerCase().contains(q) ||
            _translateCategory(cat.name, widget.l10n).toLowerCase().contains(q)) {
          results.add((id: e.path, label: e.label, icon: e.icon, isPredefined: false));
        }
      }
    }

    final vsCategory = widget.l10n.dashboardFields_categoryVehicleSpecific.toLowerCase();
    for (final path in _availableVehicleSpecific) {
      final label = vehicleSpecificMetricTitle(path);
      if (label.toLowerCase().contains(q) ||
          path.toLowerCase().contains(q) ||
          vsCategory.contains(q)) {
        results.add((id: path, label: label, icon: iconForMetricPath(path), isPredefined: false));
      }
    }

    return results;
  }

  void _pick(String id) => Navigator.pop(context, id);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.l10n.dashboardFields_pickerTitle),
      contentPadding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                autofocus: false,
                decoration: InputDecoration(
                  hintText: widget.l10n.dashboardFields_searchHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: AppLocalizations.of(context)!.a11y_clearSearch,
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Flexible(
              child: _query.isNotEmpty
                  ? _buildFlatResults(theme)
                  : _buildCategorized(theme),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.l10n.dashboardFields_cancel),
        ),
      ],
    );
  }

  Widget _buildFlatResults(ThemeData theme) {
    final results = _searchResults;
    if (results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          widget.l10n.dashboardFields_noSearchResults,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          textAlign: TextAlign.center,
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      itemCount: results.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 16, endIndent: 16),
      itemBuilder: (_, i) {
        final r = results[i];
        return _EntryTile(
          id: r.id,
          label: r.label,
          icon: r.icon,
          isPredefined: r.isPredefined,
          onTap: () => _pick(r.id),
        );
      },
    );
  }

  Widget _buildCategorized(ThemeData theme) {
    final predef = _availablePredef;
    final List<Widget> items = [];

    if (predef.isNotEmpty) {
      items.add(_SectionHeader(label: widget.l10n.dashboardFields_predefinedSection, icon: Icons.star_outline));
      for (final spec in predef) {
        final label = spec.labelFn(widget.l10n).replaceAll(':', '').trim();
        items.add(_EntryTile(
          id: spec.id,
          label: label,
          icon: spec.icon,
          isPredefined: true,
          onTap: () => _pick(spec.id),
        ));
      }
    }

    for (final cat in ovmsMetricCatalog) {
      final available = cat.entries
          .where((e) => !widget.alreadySelected.contains(e.path))
          .toList();
      if (available.isNotEmpty) {
        items.add(_SectionHeader(label: _translateCategory(cat.name, widget.l10n), icon: cat.icon));
        for (final e in available) {
          items.add(_EntryTile(
            id: e.path,
            label: e.label,
            icon: e.icon,
            isPredefined: false,
            onTap: () => _pick(e.path),
          ));
        }
      }
    }

    final vehicleSpecific = _availableVehicleSpecific;
    if (vehicleSpecific.isNotEmpty) {
      items.add(_SectionHeader(
        label: widget.l10n.dashboardFields_categoryVehicleSpecific,
        icon: Icons.directions_car_filled_outlined,
      ));
      for (final path in vehicleSpecific) {
        items.add(_EntryTile(
          id: path,
          label: vehicleSpecificMetricTitle(path),
          icon: iconForMetricPath(path),
          isPredefined: false,
          onTap: () => _pick(path),
        ));
      }
    }

    return ListView(
      shrinkWrap: true,
      children: items,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final IconData icon;
  const _SectionHeader({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: AppColors.accentPrimary),
          const SizedBox(width: 6),
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.accentPrimary,
              letterSpacing: 0.8,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  final String id;
  final String label;
  final IconData icon;
  final bool isPredefined;
  final VoidCallback onTap;

  const _EntryTile({
    required this.id,
    required this.label,
    required this.icon,
    required this.isPredefined,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 20, color: AppColors.iconDefault),
      title: Text(label, style: theme.textTheme.bodyMedium),
      subtitle: !isPredefined
          ? Text(
              id,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.accentPrimary.withValues(alpha: 0.7),
                fontFamily: 'DroidSansMono',
                fontSize: 10,
              ),
            )
          : null,
      trailing: Icon(Icons.add_circle_outline, size: 18, color: AppColors.iconInteractive),
      onTap: onTap,
    );
  }
}

/// The states in [states] in words; "Always" when it is all of them.
String _statesSummary(Set<BatteryCardState> states, AppLocalizations l10n) {
  if (states.length == BatteryCardState.values.length) {
    return '${l10n.dashboardFields_showWhen}: ${l10n.dashboardFields_stateAlways}';
  }
  final names = [
    for (final s in BatteryCardState.values)
      if (states.contains(s)) _stateName(s, l10n),
  ];
  return '${l10n.dashboardFields_showWhen}: ${names.join(', ')}';
}

String _stateName(BatteryCardState state, AppLocalizations l10n) => switch (state) {
      BatteryCardState.parked => l10n.dashboardFields_stateParked,
      BatteryCardState.driving => l10n.dashboardFields_stateDriving,
      BatteryCardState.charging => l10n.dashboardFields_stateCharging,
      BatteryCardState.generating => l10n.dashboardFields_stateGenerating,
    };

/// The states one battery-card field is shown in. At least one stays ticked:
/// hiding a field entirely is the remove button's job.
class _ConditionsDialog extends StatefulWidget {
  const _ConditionsDialog({required this.title, required this.initial, required this.defaults});

  final String title;
  final Set<BatteryCardState> initial;
  final Set<BatteryCardState> defaults;

  @override
  State<_ConditionsDialog> createState() => _ConditionsDialogState();
}

class _ConditionsDialogState extends State<_ConditionsDialog> {
  late final Set<BatteryCardState> _states = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l10n.dashboardFields_showWhen),
          ),
          for (final state in BatteryCardState.values)
            CheckboxListTile(
              title: Text(_stateName(state, l10n)),
              value: _states.contains(state),
              onChanged: _states.contains(state) && _states.length == 1
                  ? null
                  : (on) => setState(() => on! ? _states.add(state) : _states.remove(state)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() => _states
            ..clear()
            ..addAll(widget.defaults)),
          child: Text(l10n.dashboardFields_conditionsDefault),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.dashboardFields_cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, Set.of(_states)),
          child: Text(l10n.common_ok),
        ),
      ],
    );
  }
}

/// The icon a picker tile shows for [key], or a stand-in for "follows the
/// car's state".
IconData _batteryIconPreview(String key) =>
    batteryCardIconFor(key) ?? Icons.auto_mode_outlined;

/// Asks for the icon in front of the state of charge and stores it.
Future<void> _pickBatteryIcon(BuildContext context, String current) async {
  final l10n = AppLocalizations.of(context)!;
  final picked = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.dashboardFields_batteryIconPickerTitle),
      content: SingleChildScrollView(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final key in batteryCardIconKeys)
              _IconChoice(
                icon: _batteryIconPreview(key),
                selected: key == current,
                tooltip: key == batteryCardIconAuto ? l10n.dashboardFields_batteryIconAuto : null,
                onTap: () => Navigator.pop(ctx, key),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.dashboardFields_cancel),
        ),
      ],
    ),
  );
  if (picked != null && context.mounted) {
    await reportDashboardSaveFailure(
        context, context.updateStatusCard((card) => card.withIcon(picked)));
  }
}

String _sizeName(BatteryCardSize size, AppLocalizations l10n) => switch (size) {
      BatteryCardSize.small => l10n.dashboardFields_sizeSmall,
      BatteryCardSize.medium => l10n.dashboardFields_sizeMedium,
      BatteryCardSize.large => l10n.dashboardFields_sizeLarge,
    };

/// The vehicle status tab: the dashboard's own card as the canvas
/// (`BatteryStatusCard` with `BatteryCardEditing`), showing every reading in
/// any state, and below it the settings of the tapped element. A reading
/// dragged onto another goes in front of it, into a zone to the zone's end.
///
/// Every change is stored at once (`updateStatusCard`), and the card draws the
/// stored config, so the canvas always matches the dashboard.
class _StatusCardEditor extends StatefulWidget {
  const _StatusCardEditor({super.key, this.hintCanvasKey, this.hintDragKey});

  /// Hint targets: the card and the first reading.
  final GlobalKey? hintCanvasKey;
  final GlobalKey? hintDragKey;

  @override
  State<_StatusCardEditor> createState() => _StatusCardEditorState();
}

class _StatusCardEditorState extends State<_StatusCardEditor> {
  /// The element being edited: a field id, [batteryCardBarElement] or none.
  String? _selected;

  /// The only write path of the editor; reports a failed write to the user.
  Future<void> _update(VehicleStatusCardConfig Function(VehicleStatusCardConfig) change) =>
      reportDashboardSaveFailure(context, context.updateStatusCard(change));

  void _select(String id) => setState(() => _selected = id);

  Future<void> _move(String id, BatteryCardZone zone, {String? before, int? row, int? column}) {
    _select(id);
    return _update(
        (card) => card.moveField(id, zone, before: before, row: row, column: column));
  }

  Future<void> _resetToDefault() async {
    if (!await _confirmReset(context) || !mounted) return;
    setState(() => _selected = null);
    // Resets fields, layout, icon, conditions and styles.
    await _update((_) => VehicleStatusCardConfig());
  }

  Future<void> _addMetric() async {
    final l10n = AppLocalizations.of(context)!;
    final vehicleSpecificPaths = vehicleSpecificDashboardPaths(
      context.read<OvmsDataProvider>().getVehicleSpecificMetricsData().keys,
    );
    final current = context.readStatusCard().fields;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => _MetricPickerDialog(
        predefinedSpecs: _batteryPredef,
        vehicleSpecificPaths: vehicleSpecificPaths,
        alreadySelected: Set.from(current),
        l10n: l10n,
      ),
    );
    if (result == null || !mounted) return;
    _select(result);
    await _update((card) => card.withFields([...card.fields, result]));
  }

  Future<void> _remove(String id) {
    setState(() => _selected = null);
    return _update((card) => card.withFields(card.fields.where((f) => f != id)));
  }

  /// Asks in which states [id] is shown on the card.
  Future<void> _editConditions(String id, String label) async {
    final picked = await showDialog<Set<BatteryCardState>>(
      context: context,
      builder: (_) => _ConditionsDialog(
        title: label,
        initial: context.readStatusCard().statesFor(id),
        defaults: defaultBatteryCardStates(id),
      ),
    );
    if (picked != null && mounted) {
      await _update((card) => card.withStates(id, picked));
    }
  }

  /// Asks which metric the bar shows, then for its range, since a new metric
  /// rarely shares the old one's.
  Future<void> _pickBarMetric() async {
    final l10n = AppLocalizations.of(context)!;
    final vehicleSpecificPaths = vehicleSpecificDashboardPaths(
      context.read<OvmsDataProvider>().getVehicleSpecificMetricsData().keys,
    );
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => _MetricPickerDialog(
        predefinedSpecs: const [],
        vehicleSpecificPaths: vehicleSpecificPaths,
        alreadySelected: const {},
        l10n: l10n,
      ),
    );
    if (picked == null || !mounted) return;
    final bar = context.readStatusCard().bar;
    final next = BatteryCardBar.tryCreate(picked, bar.min, bar.max);
    if (next == null) return;
    await _update((c) => c.withBar(next));
    if (mounted) await _editBarRange();
  }

  Future<void> _editBarRange() async {
    final bar = context.readStatusCard().bar;
    final picked = await showDialog<BatteryCardBar>(
      context: context,
      builder: (_) => _BarRangeDialog(initial: bar),
    );
    if (picked != null && mounted) await _update((c) => c.withBar(picked));
  }

  /// Asks how the custom metric [id] is shown: short name, unit, icon.
  Future<void> _editCustomMetric(String id, String label, CustomMetricStyle? current) async {
    final picked = await showDialog<CustomMetricStyle>(
      context: context,
      builder: (_) => _CustomMetricDialog(
        title: label,
        catalogIcon: iconForMetricPath(id),
        initial: current ?? CustomMetricStyle.none,
      ),
    );
    if (picked != null && mounted) {
      await _update((card) => card.withCustomMetric(id, picked));
    }
  }

  /// One element on the canvas: a frame, accented while selected, that selects
  /// it on a tap. Readings and the state of charge can be dragged, the bar only
  /// selected. A reading dropped on another goes in front of it under the bar
  /// and swaps places with it on the top line.
  Widget _element(VehicleStatusCardConfig card, String id, Widget child) {
    final l10n = AppLocalizations.of(context)!;
    final selected = id == _selected;
    final isBar = id == batteryCardBarElement;
    Widget framed({bool target = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected || target
                  ? AppColors.accentPrimary
                  : AppColors.cardBorder.withValues(alpha: 0.5),
              width: selected || target ? 2 : 1,
            ),
            color: selected ? AppColors.accentPrimary.withValues(alpha: 0.08) : null,
          ),
          child: child,
        );
    final name = isBar ? l10n.dashboardFields_bar : batteryCardFieldName(id, card, l10n);
    Widget tappable(Widget box) => Semantics(
          button: true,
          selected: selected,
          label: name,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _select(id),
            child: box,
          ),
        );
    if (isBar) return tappable(framed());

    final zone = card.placementFor(id).zone;
    // Also accepts a reading dropped on itself, which then stays put; the zone
    // around it would move it to the zone's end.
    final draggable = DragTarget<String>(
      onAcceptWithDetails: (details) => _move(details.data, zone, before: id),
      builder: (context, candidates, _) => LongPressDraggable<String>(
        data: id,
        onDragStarted: () => _select(id),
        feedback: Material(
          color: Colors.transparent,
          child: Opacity(opacity: 0.85, child: framed()),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: framed()),
        child: tappable(framed(target: candidates.any((c) => c != id))),
      ),
    );
    return card.fields.isNotEmpty && id == card.fields.first
        ? KeyedSubtree(key: widget.hintDragKey, child: draggable)
        : draggable;
  }

  /// A drop zone of the canvas: a place on the top line ([index] its column) or
  /// a line under the bar ([index] its row), where a drop goes to the end.
  /// [index] == `rowCount` is the + that starts a new line.
  Widget _zone(VehicleStatusCardConfig card, BatteryCardZone zone, int? index, Widget child) {
    final top = zone == BatteryCardZone.top;
    final isNew = !top && index != null && index >= card.rowCount;
    final target = DragTarget<String>(
      onAcceptWithDetails: (details) => top
          ? _move(details.data, zone, column: index)
          : _move(details.data, zone, row: index),
      builder: (context, candidates, _) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: candidates.isNotEmpty
                ? AppColors.accentPrimary
                : AppColors.cardBorder.withValues(alpha: isNew ? 0.2 : 0.3),
          ),
        ),
        child: child,
      ),
    );
    if (!isNew) return target;
    return Semantics(label: AppLocalizations.of(context)!.dashboardFields_newRow, child: target);
  }

  Widget _sizeChooser(BatteryCardSize current, ValueChanged<BatteryCardSize> onChanged) {
    final l10n = AppLocalizations.of(context)!;
    return SegmentedButton<BatteryCardSize>(
      showSelectedIcon: false,
      segments: [
        for (final size in BatteryCardSize.values)
          ButtonSegment(value: size, label: Text(_sizeName(size, l10n))),
      ],
      selected: {current},
      onSelectionChanged: (picked) => onChanged(picked.single),
    );
  }

  /// The settings of the selected element, under the card.
  Widget _inspector(VehicleStatusCardConfig card) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final id = _selected;
    if (id == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text(
          l10n.dashboardFields_editorSelect,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
      );
    }
    final labelStyle = theme.textTheme.labelLarge;
    final children = <Widget>[];
    if (id == batteryCardBarElement) {
      final bar = card.bar;
      children.addAll([
        _InspectorTitle(icon: Icons.linear_scale, title: l10n.dashboardFields_bar),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(iconForMetricPath(bar.path)),
          title: Text(l10n.dashboardFields_barMetric),
          subtitle: Text('${labelForMetricPath(bar.path)} · ${bar.path}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickBarMetric,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.straighten),
          title: Text(l10n.dashboardFields_barRange),
          subtitle: Text('${_formatBound(bar.min)} – ${_formatBound(bar.max)}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _editBarRange,
        ),
        if (!bar.isDefault)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              icon: const Icon(Icons.restart_alt),
              label: Text(l10n.dashboardFields_barReset),
              onPressed: () => _update((c) => c.withBar(defaultBatteryCardBar)),
            ),
          ),
      ]);
    } else {
      final label = _labelForId(id, l10n);
      final isRaw = _isRawPath(id);
      final style = isRaw ? card.customMetrics[id] : null;
      final placement = card.placementFor(id);
      // Position on the top line, or within its line under the bar.
      final int index;
      final int count;
      if (placement.column case final column?) {
        index = column;
        count = kBatteryCardTopColumns;
      } else {
        final line = card.fieldsInRow(placement.row ?? 0);
        index = line.indexOf(id);
        count = line.length;
      }
      children.addAll([
        _InspectorTitle(
          icon: batteryCardFieldIcon(id, card),
          title: label,
          subtitle: isRaw ? id : null,
        ),
        Text(l10n.dashboardFields_size, style: labelStyle),
        const SizedBox(height: 6),
        _sizeChooser(placement.size,
            (size) => _update((c) => c.withPlacement(id, c.placementFor(id).copyWith(size: size)))),
        const SizedBox(height: 12),
        Text(l10n.dashboardFields_position, style: labelStyle),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: SegmentedButton<BatteryCardZone>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: BatteryCardZone.top,
                    label: Text(l10n.dashboardFields_zoneTop),
                    // The top line has three places, one of them the SOC's.
                    enabled: placement.zone == BatteryCardZone.top || card.hasFreeTopColumn,
                  ),
                  ButtonSegment(
                    value: BatteryCardZone.bottom,
                    label: Text(l10n.dashboardFields_zoneBottom),
                  ),
                ],
                selected: {placement.zone},
                onSelectionChanged: (picked) => _move(id, picked.single),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: l10n.dashboardFields_moveEarlier,
              onPressed: index > 0 ? () => _update((c) => c.shiftInZone(id, -1)) : null,
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              tooltip: l10n.dashboardFields_moveLater,
              onPressed: index < count - 1 ? () => _update((c) => c.shiftInZone(id, 1)) : null,
            ),
          ],
        ),
        if (placement.row case final row?)
          Row(
            children: [
              Expanded(child: Text(l10n.dashboardFields_row(row + 1), style: labelStyle)),
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_up),
                tooltip: l10n.dashboardFields_rowUp,
                onPressed: row > 0 ? () => _move(id, BatteryCardZone.bottom, row: row - 1) : null,
              ),
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_down),
                tooltip: l10n.dashboardFields_rowDown,
                // Alone on the last line, moving down would change nothing.
                onPressed: row < card.rowCount - 1 || card.fieldsInRow(row).length > 1
                    ? () => _move(id, BatteryCardZone.bottom, row: row + 1)
                    : null,
              ),
            ],
          ),
        const SizedBox(height: 4),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.tune),
          title: Text(l10n.dashboardFields_conditionsTooltip),
          subtitle: Text(_statesSummary(card.statesFor(id), l10n)),
          onTap: () => _editConditions(id, label),
        ),
        // The state of charge carries the card's state icon.
        if (id == batteryCardSocField)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(_batteryIconPreview(card.icon), color: AppColors.accentPrimary),
            title: Text(l10n.dashboardFields_batteryIcon),
            subtitle: card.icon == batteryCardIconAuto
                ? Text(l10n.dashboardFields_batteryIconAuto)
                : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pickBatteryIcon(context, card.icon),
          ),
        if (isRaw)
          _CustomMetricLink(style: style, onTap: () => _editCustomMetric(id, label, style)),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
            icon: const Icon(Icons.remove_circle_outline),
            label: Text(l10n.dashboardFields_removeTooltip),
            onPressed: () => _remove(id),
          ),
        ),
      ]);
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final card = context.watchStatusCard();
    // Drop a selection whose field was removed or reset. The bar is not a
    // field and always exists.
    if (_selected case final id?
        when id != batteryCardBarElement && !card.fields.contains(id)) {
      _selected = null;
    }
    final atMax = card.fields.length >= kDashboardFieldsMax;
    final vehicleName =
        context.select<OvmsDataProvider, String?>((p) => p.activeVehicle?.displayName);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
    );

    return Column(
      children: [
        if (vehicleName != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(l10n.dashboardFields_forVehicle(vehicleName), style: muted),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              Text(
                l10n.dashboardFields_selectedCount(card.fields.length),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
              ),
              const Spacer(),
              if (atMax)
                Text(
                  l10n.dashboardFields_maxReached,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              IconButton(
                icon: const Icon(Icons.restart_alt),
                tooltip: l10n.dashboardFields_resetTooltip,
                onPressed: _resetToDefault,
                iconSize: 20,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              KeyedSubtree(
                key: widget.hintCanvasKey,
                child: BatteryStatusCard(
                  editing: BatteryCardEditing(
                    element: (id, child) => _element(card, id, child),
                    zone: (zone, row, child) => _zone(card, zone, row, child),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(l10n.dashboardFields_editorNote, style: muted),
              ),
              _inspector(card),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: atMax ? null : _addMetric,
                icon: const Icon(Icons.add),
                label: Text(l10n.dashboardFields_addMetric),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Formats a bound without ".0" on a whole number.
String _formatBound(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

/// Edits the bar's range: minimum below maximum; a comma also counts as the
/// decimal point.
class _BarRangeDialog extends StatefulWidget {
  const _BarRangeDialog({required this.initial});

  final BatteryCardBar initial;

  @override
  State<_BarRangeDialog> createState() => _BarRangeDialogState();
}

class _BarRangeDialogState extends State<_BarRangeDialog> {
  late final TextEditingController _min =
      TextEditingController(text: _formatBound(widget.initial.min));
  late final TextEditingController _max =
      TextEditingController(text: _formatBound(widget.initial.max));

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  double? _parse(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

  BatteryCardBar? get _result {
    final min = _parse(_min.text);
    final max = _parse(_max.text);
    if (min == null || max == null) return null;
    return BatteryCardBar.tryCreate(widget.initial.path, min, max);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final result = _result;
    const keyboard = TextInputType.numberWithOptions(decimal: true, signed: true);
    return AlertDialog(
      title: Text(l10n.dashboardFields_barRange),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _min,
            keyboardType: keyboard,
            decoration: InputDecoration(labelText: l10n.dashboardFields_barMin),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _max,
            keyboardType: keyboard,
            decoration: InputDecoration(
              labelText: l10n.dashboardFields_barMax,
              errorText: result == null ? l10n.dashboardFields_barRangeInvalid : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.dashboardFields_cancel),
        ),
        TextButton(
          onPressed: result == null ? null : () => Navigator.pop(context, result),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}

class _InspectorTitle extends StatelessWidget {
  const _InspectorTitle({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: AppColors.accentPrimary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontFamily: 'DroidSansMono',
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.icon,
    required this.selected,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final tile = InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.accentPrimary : AppColors.cardBorder.withValues(alpha: 0.4),
            width: selected ? 2 : 1,
          ),
          color: selected ? AppColors.accentPrimary.withValues(alpha: 0.12) : null,
        ),
        child: Icon(icon, color: selected ? AppColors.accentPrimary : AppColors.iconDefault),
      ),
    );
    final semantic = Semantics(selected: selected, button: true, child: tile);
    return tooltip == null ? semantic : Tooltip(message: tooltip!, child: semantic);
  }
}

/// The custom metric's style ("Cell max · kWh"), or "Customize" while none is
/// set; a tap edits it.
class _CustomMetricLink extends StatelessWidget {
  const _CustomMetricLink({required this.style, required this.onTap});

  final CustomMetricStyle? style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textStyle =
        Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.accentPrimary);
    final parts = [
      if (style?.label case final label?) label,
      if (style?.unit case final unit?) unit,
    ];
    final text = parts.isEmpty ? l10n.dashboardFields_customizeMetric : parts.join(' · ');
    return Semantics(
      button: true,
      label: l10n.dashboardFields_customizeMetric,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_outlined, size: 14, color: AppColors.accentPrimary),
              const SizedBox(width: 4),
              Flexible(child: Text(text, style: textStyle)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for a custom metric's short name, unit and icon. Pops the new
/// [CustomMetricStyle] (empty resets the metric), or null on cancel.
///
/// Owns its controllers: the tab rebuilds as soon as the style is stored,
/// while this dialog is still fading out.
class _CustomMetricDialog extends StatefulWidget {
  const _CustomMetricDialog({
    required this.title,
    required this.catalogIcon,
    required this.initial,
  });

  final String title;

  /// Shown while no icon is picked.
  final IconData catalogIcon;
  final CustomMetricStyle initial;

  @override
  State<_CustomMetricDialog> createState() => _CustomMetricDialogState();
}

class _CustomMetricDialogState extends State<_CustomMetricDialog> {
  late final TextEditingController _label =
      TextEditingController(text: widget.initial.label ?? '');
  late final TextEditingController _unit =
      TextEditingController(text: widget.initial.unit ?? '');
  late String? _icon = widget.initial.icon;

  @override
  void dispose() {
    _label.dispose();
    _unit.dispose();
    super.dispose();
  }

  // Read on save, not from a build: a press can land before the frame that
  // follows the last keystroke.
  void _save() => Navigator.pop(
        context,
        CustomMetricStyle(label: _label.text, unit: _unit.text, icon: _icon),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _label,
              maxLength: kCustomMetricLabelMaxLength,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: l10n.dashboardFields_shortNameLabel,
                hintText: l10n.dashboardFields_shortNameHint,
              ),
            ),
            TextField(
              controller: _unit,
              maxLength: kCustomMetricUnitMaxLength,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: l10n.dashboardFields_unitDialogLabel,
                hintText: l10n.dashboardFields_unitDialogHint,
              ),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 8),
            Text(l10n.dashboardFields_metricIcon, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _IconChoice(
                  icon: widget.catalogIcon,
                  selected: _icon == null,
                  tooltip: l10n.dashboardFields_metricIconDefault,
                  onTap: () => setState(() => _icon = null),
                ),
                for (final entry in customMetricIcons.entries)
                  _IconChoice(
                    icon: entry.value,
                    selected: _icon == entry.key,
                    onTap: () => setState(() => _icon = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(l10n.dashboardFields_customMetricNote, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.dashboardFields_cancel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(l10n.common_save),
        ),
      ],
    );
  }
}
