import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';
import 'package:ovms_connect/core/models/ovms_metric_catalog.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/models/vehicle_status_card.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/vehicle_dashboard_access.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/battery_card_icons.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/dashboard_common.dart';

/// Slides the sweep highlight across the SOC bar while charging.
class SlidingGradientTransform extends GradientTransform {
  const SlidingGradientTransform({required this.slidePercent});

  final double slidePercent;

  @override
  Matrix4? transform(Rect bounds, {ui.TextDirection? textDirection}) {
    final double translate = bounds.width * (slidePercent * 2.0 - 1.0);
    return Matrix4.translationValues(translate, 0.0, 0.0);
  }
}

/// Hooks for drawing the card inside its editor: every reading regardless of
/// state or value, each element and both zones wrapped by the editor
/// (selection, drag and drop).
class BatteryCardEditing {
  const BatteryCardEditing({required this.element, required this.zone});

  /// Wraps one element: a reading by its field id, or the bar as
  /// [batteryCardBarElement].
  final Widget Function(String elementId, Widget child) element;

  /// Wraps a zone: the top one ([row] null) or line [row] under the bar. Empty
  /// zones are drawn too, as drop targets, plus one extra line to start a new
  /// one ([row] == `VehicleStatusCardConfig.rowCount`).
  final Widget Function(BatteryCardZone zone, int? row, Widget child) zone;
}

/// Font and icon size of a reading drawn at [size].
({double font, double icon, FontWeight weight}) batteryCardItemMetrics(BatteryCardSize size) =>
    switch (size) {
      BatteryCardSize.small => (font: 14, icon: 16, weight: FontWeight.w600),
      BatteryCardSize.medium => (font: 18, icon: 18, weight: FontWeight.w500),
      BatteryCardSize.large => (font: 24, icon: 24, weight: FontWeight.w600),
    };

/// Font and icon size of a reading at [placement]: the state of charge's scale
/// ([batteryCardSocMetrics]) on the top line, [batteryCardItemMetrics] under
/// the bar.
({double font, double icon, FontWeight weight}) batteryCardPlacementMetrics(
    BatteryCardPlacement placement) {
  if (placement.zone == BatteryCardZone.bottom) return batteryCardItemMetrics(placement.size);
  final soc = batteryCardSocMetrics(placement.size);
  return (font: soc.font, icon: soc.icon, weight: FontWeight.w600);
}

/// Font and icon size of the state of charge drawn at [size].
({double font, double icon}) batteryCardSocMetrics(BatteryCardSize size) => switch (size) {
      BatteryCardSize.small => (font: 22, icon: 24),
      BatteryCardSize.medium => (font: 30, icon: 30),
      BatteryCardSize.large => (font: 40, icon: 38),
    };

/// A reading's name, for screen readers and for a reading without a value in
/// the editor.
String batteryCardFieldName(String id, VehicleStatusCardConfig card, AppLocalizations l10n) =>
    switch (id) {
      batteryCardSocField => l10n.topicDisplayName_v_b_soc,
      'battery_range' => l10n.topicDisplayName_v_b_range_est,
      'battery_temp' => l10n.topicDisplayName_v_b_temp,
      'battery_power' => l10n.dashboardFields_batteryPower,
      'battery_charge_loss' => l10n.dashboardFields_chargingLoss,
      'battery_charge_times' => l10n.dashboardFields_chargeTimes,
      _ => card.customMetrics[id]?.label ?? labelForMetricPath(id),
    };

/// The icon a reading is drawn with.
IconData batteryCardFieldIcon(String id, VehicleStatusCardConfig card) => switch (id) {
      batteryCardSocField => batteryCardIconFor(card.icon) ?? Icons.battery_charging_full_outlined,
      'battery_range' => Icons.route_outlined,
      'battery_temp' => Icons.thermostat_outlined,
      'battery_power' => Icons.electric_bolt_outlined,
      'battery_charge_loss' => Icons.south_west_rounded,
      'battery_charge_times' => Icons.timer_outlined,
      _ => customMetricIcon(id, card.customMetrics[id]),
    };

/// The main card: state icon, state of charge with its bar, and the readings
/// chosen per vehicle (`VehicleStatusCardConfig`, via `watchStatusCard`), each
/// at its own place and size (`placementFor`).
///
/// With [editing] it is the editor's canvas ([BatteryCardEditing]).
class BatteryStatusCard extends StatefulWidget {
  const BatteryStatusCard({super.key, this.editing});

  final BatteryCardEditing? editing;

  @override
  State<BatteryStatusCard> createState() => _BatteryStatusCardState();
}

class _BatteryStatusCardState extends State<BatteryStatusCard> with TickerProviderStateMixin {
  late final AnimationController _chargingIconPulseController;
  late final AnimationController _generatorIconPulseController;
  late final Animation<double> _chargingPulseAnimation;
  late final Animation<double> _generatorPulseAnimation;
  late final AnimationController _socBarSweepController;

  @override
  void initState() {
    super.initState();
    _chargingIconPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _generatorIconPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _chargingPulseAnimation = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _chargingIconPulseController, curve: Curves.easeInOut),
    );
    _generatorPulseAnimation = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _generatorIconPulseController, curve: Curves.easeInOut),
    );

    _socBarSweepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  @override
  void dispose() {
    _chargingIconPulseController.dispose();
    _generatorIconPulseController.dispose();
    _socBarSweepController.dispose();
    super.dispose();
  }

  /// Starts or stops the three animations to match the current state.
  void _syncAnimations({required bool isCharging, required bool isGenerating}) {
    if (isCharging) {
      if (!_chargingIconPulseController.isAnimating) {
        _chargingIconPulseController.repeat(reverse: true);
      }
    } else if (_chargingIconPulseController.isAnimating) {
      _chargingIconPulseController.stop();
      _chargingIconPulseController.value = _chargingIconPulseController.lowerBound;
    }

    if (isGenerating) {
      if (!_generatorIconPulseController.isAnimating) {
        _generatorIconPulseController.repeat(reverse: true);
      }
    } else if (_generatorIconPulseController.isAnimating) {
      _generatorIconPulseController.stop();
      _generatorIconPulseController.value = _generatorIconPulseController.lowerBound;
    }

    if (isCharging || isGenerating) {
      if (!_socBarSweepController.isAnimating) {
        _socBarSweepController.repeat(reverse: isGenerating);
      }
    } else if (_socBarSweepController.isAnimating) {
      _socBarSweepController.stop();
    }
  }

  /// A metric as a double, or null when it carries no number.
  double? _asDouble(dynamic raw) {
    if (!isMetricValid(raw)) return null;
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw);
    return null;
  }

  /// The state icon. [key] is the user's pick; under [batteryCardIconAuto] the
  /// glyph follows the car's state. It pulses in the state's colour while
  /// charging or generating.
  Widget _stateIcon(String key, {
    required double size,
    required bool isCharging,
    required bool isGenerating,
    required bool isVehicleOn,
  }) {
    final chosen = batteryCardIconFor(key);
    // The pulse transforms every frame; without its own boundary each frame
    // repaints the whole card.
    if (isCharging) {
      return RepaintBoundary(
        child: ScaleTransition(
          scale: _chargingPulseAnimation,
          child: Icon(chosen ?? Icons.bolt_rounded, color: AppColors.success, size: size),
        ),
      );
    }
    if (isGenerating) {
      return RepaintBoundary(
        child: ScaleTransition(
          scale: _generatorPulseAnimation,
          child: Icon(chosen ?? Icons.sync_alt_rounded, color: AppColors.warning, size: size),
        ),
      );
    }
    if (isVehicleOn) {
      return Icon(chosen ?? Icons.drive_eta_outlined, color: AppColors.iconInteractive, size: size);
    }
    return Icon(chosen ?? Icons.battery_charging_full_outlined, color: AppColors.iconDefault, size: size);
  }

  /// The places on the card in the order of [card]'s readings, without those
  /// not wanted in [state] (`VehicleStatusCardConfig.statesFor`).
  ///
  /// A reading with nothing to show keeps its place, empty, so nothing moves
  /// when a value comes or goes. The editor draws every reading, dimmed when
  /// the dashboard would not show it.
  List<_CardSlot> _slots(
    VehicleStatusCardConfig card,
    OvmsDataProvider provider,
    AppSettingsProvider settings,
    AppLocalizations l10n,
    ThemeData theme,
    BatteryCardState state, {
    required bool editing,
  }) {
    final slots = <_CardSlot>[];
    final hvBatteryPowerWatts = _asDouble(provider.getMetric(constants.topicVBPower));

    for (final id in card.fields) {
      final shown = card.statesFor(id).contains(state);
      if (!shown && !editing) continue;
      final placement = card.placementFor(id);
      final readings = _readingsFor(id, card, provider, settings, l10n, theme, state, hvBatteryPowerWatts);
      if (!editing) {
        slots.add(_CardSlot(fieldId: id, placement: placement, readings: readings));
        continue;
      }
      final name = batteryCardFieldName(id, card, l10n);
      slots.add(_CardSlot(
        fieldId: id,
        placement: placement,
        dimmed: !shown || readings.isEmpty,
        // Only a value can overflow its place, not the stand-in name.
        flagOverflow: readings.isNotEmpty,
        readings: [
          readings.isNotEmpty
              ? readings.first
              : _Reading(icon: batteryCardFieldIcon(id, card), value: name, semanticsLabel: name),
        ],
      ));
    }
    return slots;
  }

  /// What [id] shows now: none, one, or for the charge times one per limit.
  List<_Reading> _readingsFor(
    String id,
    VehicleStatusCardConfig card,
    OvmsDataProvider provider,
    AppSettingsProvider settings,
    AppLocalizations l10n,
    ThemeData theme,
    BatteryCardState state,
    double? hvBatteryPowerWatts,
  ) {
    final icon = batteryCardFieldIcon(id, card);
    final name = batteryCardFieldName(id, card, l10n);
    switch (id) {
      case batteryCardSocField:
        final soc = _asDouble(provider.getMetric(constants.topicVBSoc));
        if (soc == null) return const [];
        final value = "${soc.clamp(0.0, 100.0).toStringAsFixed(0)}%";
        final charging = state == BatteryCardState.charging;
        final generating = state == BatteryCardState.generating;
        return [
          _Reading(
            icon: icon,
            value: value,
            semanticsLabel: '$name: $value',
            color: charging
                ? AppColors.success
                : (generating ? AppColors.warning : AppColors.textPrimary),
            leading: (size) => _stateIcon(
              card.icon,
              size: size,
              isCharging: charging,
              isGenerating: generating,
              isVehicleOn: state == BatteryCardState.driving,
            ),
          ),
        ];
      case 'battery_range':
        final raw = provider.getMetric(constants.topicVBRangeEst);
        if (!isMetricValid(raw)) return const [];
        final value = settings.formatDistance(l10n, raw);
        return [_Reading(icon: icon, value: value, semanticsLabel: '$name: $value')];
      case 'battery_temp':
        final raw = provider.getMetric(constants.topicVBTemp);
        if (!isMetricValid(raw)) return const [];
        final value = settings.formatTemperature(l10n, raw);
        return [_Reading(icon: icon, value: value, semanticsLabel: '$name: $value')];
      case 'battery_power':
        if (hvBatteryPowerWatts == null) return const [];
        final String value;
        final Color color;
        if (state == BatteryCardState.charging || state == BatteryCardState.generating) {
          value = "${settings.formatNumber(hvBatteryPowerWatts.abs(), precision: 1)} kW";
          color = state == BatteryCardState.charging ? AppColors.chargingIndicator : AppColors.warning;
        } else {
          // Signed, so consumption and recuperation read apart.
          value = "${settings.formatNumber(hvBatteryPowerWatts, precision: 1)} kW";
          if (hvBatteryPowerWatts > 0.05) {
            color = AppColors.dischargingIndicator;
          } else if (hvBatteryPowerWatts < -0.05) {
            color = AppColors.regenIndicator;
          } else {
            color = theme.textTheme.bodySmall?.color ?? AppColors.textTertiary;
          }
        }
        return [_Reading(icon: icon, value: value, color: color, semanticsLabel: '$name: $value')];
      case 'battery_charge_loss':
        if (hvBatteryPowerWatts == null) return const [];
        final chargePowerWatts = _asDouble(provider.getMetric(constants.topicVCPower));
        if (chargePowerWatts == null || chargePowerWatts <= 0) return const [];
        final lossKw = chargePowerWatts - hvBatteryPowerWatts.abs();
        if (lossKw <= 0.05) return const [];
        final value = "${settings.formatNumber(lossKw, precision: 1)} kW";
        return [
          _Reading(
            icon: icon,
            value: value,
            color: AppColors.danger.withValues(alpha: 0.9),
            semanticsLabel: '$name: $value',
          ),
        ];
      case 'battery_charge_times':
        return _chargeTimes(provider, settings, l10n);
      default:
        if (!id.contains('/')) return const [];
        // Only a user-given name is drawn; the catalog name goes to the screen
        // reader.
        final style = card.customMetrics[id];
        final value = formatRawDashboardValue(
          provider.getMetric(id),
          settings,
          yes: l10n.widget_metricCard_yes,
          no: l10n.widget_metricCard_no,
          unit: style?.unit,
        );
        if (value == null) return const [];
        return [
          _Reading(icon: icon, label: style?.label, value: value, semanticsLabel: '$name: $value'),
        ];
    }
  }

  /// The "until X" times while charging (range limit, SOC limit, full), each
  /// only once the module reports it.
  List<_Reading> _chargeTimes(
    OvmsDataProvider provider,
    AppSettingsProvider settings,
    AppLocalizations l10n,
  ) {
    final limitRange = provider.getMetric(constants.topicVCLimitRange);
    final durationRange = provider.getMetric(constants.topicVCDurationRange);
    final limitSoc = provider.getMetric(constants.topicVCLimitSoc);
    final durationSoc = provider.getMetric(constants.topicVCDurationSoc);
    final durationFull = provider.getMetric(constants.topicVCDurationFull);

    final texts = <String>[
      if (isPositiveMetric(limitRange) && isPositiveMetric(durationRange))
        "${l10n.dashboard_socBarToRange(settings.formatDistance(l10n, limitRange, precision: 0))} "
            "${formatters.formatChargeDuration(l10n, durationRange)}",
      if (isPositiveMetric(limitSoc) && isPositiveMetric(durationSoc))
        "${l10n.dashboard_socBarToTargetSoc(limitSoc as Object)} "
            "${formatters.formatChargeDuration(l10n, durationSoc)}",
    ];
    if (isMetricValid(durationFull)) {
      final full = formatters.formatChargeDuration(l10n, durationFull);
      if (full != l10n.valueNotAvailable &&
          full != l10n.dashboard_calculating &&
          full != l10n.dashboard_complete) {
        texts.add("${l10n.dashboard_socBarToFull} $full");
      }
    }
    return [
      for (final text in texts)
        _Reading(
          icon: Icons.timer_outlined,
          value: text,
          color: AppColors.success,
          semanticsLabel: '${l10n.dashboardFields_chargeTimes}: $text',
        ),
    ];
  }

  /// The line above the bar: [kBatteryCardTopColumns] places of equal width,
  /// possibly empty (`VehicleStatusCardConfig.topColumns`). As high as its
  /// largest element could be, and a value too wide is scaled down, so nothing
  /// moves when a value changes.
  Widget _topLine(BuildContext context, VehicleStatusCardConfig card, List<_CardSlot> slots,
      BatteryCardEditing? editing) {
    final scaler = MediaQuery.textScalerOf(context);
    final columns = card.topColumns;
    var height = 0.0;
    for (final id in columns) {
      if (id == null) continue;
      final m = batteryCardPlacementMetrics(card.placementFor(id));
      height = math.max(height, math.max(scaler.scale(m.font) * 1.3, m.icon));
    }
    if (height == 0) height = 36;

    Widget place(int c) {
      final id = columns[c];
      Widget? child;
      if (id != null) {
        final slot = slots.where((s) => s.fieldId == id).firstOrNull;
        if (slot != null) {
          final view = _SlotView(slot: slot);
          child = editing == null ? view : editing.element(id, view);
        }
      }
      final alignment = switch (c) {
        0 => AlignmentDirectional.centerStart,
        const (kBatteryCardTopColumns - 1) => AlignmentDirectional.centerEnd,
        _ => AlignmentDirectional.center,
      };
      final box = SizedBox(
        height: height,
        width: double.infinity,
        child: child == null
            ? null
            : Align(
                alignment: alignment,
                child: FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: child),
              ),
      );
      return editing == null ? box : editing.zone(BatteryCardZone.top, c, box);
    }

    return Row(
      children: [
        for (var c = 0; c < kBatteryCardTopColumns; c++) ...[
          if (c > 0) const SizedBox(width: 8),
          Expanded(child: place(c)),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = watchFormattingSettings(context);
    // The active vehicle's own card, or the app-wide one.
    final card = context.watchStatusCard();
    final fieldIds = card.fields;
    // The state, the SOC and exactly what the configured fields read.
    final provider = context.watchMetrics({
      constants.topicVBSoc,
      constants.topicVCCharging,
      constants.topicVGGenerating,
      constants.topicVEOn,
      card.bar.path,
      ...metricPathsForBatteryCardFields(fieldIds),
    }.toList(growable: false));
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final isGenerating = provider.getMetric<bool>(constants.topicVGGenerating) ?? false;
    final isCharging = !isGenerating && (provider.getMetric<bool>(constants.topicVCCharging) ?? false);
    final isVehicleOn = provider.getMetric<bool>(constants.topicVEOn) ?? false;

    _syncAnimations(isCharging: isCharging, isGenerating: isGenerating);

    // The state of charge unless the user chose another metric.
    final barValue = _asDouble(provider.getMetric(card.bar.path));
    final barPercent = barValue == null ? 0.0 : card.bar.fraction(barValue) * 100;

    final state = isGenerating
        ? BatteryCardState.generating
        : isCharging
            ? BatteryCardState.charging
            : isVehicleOn
                ? BatteryCardState.driving
                : BatteryCardState.parked;
    final editing = widget.editing;
    final slots =
        _slots(card, provider, settingsProvider, l10n, theme, state, editing: editing != null);

    Widget zone(BatteryCardZone z, int? row, Widget child) =>
        editing == null ? child : editing.zone(z, row, child);
    Widget line(List<_CardSlot> inLine) => _CardLine(
          slots: inLine,
          element: (slot, child) => editing == null ? child : editing.element(slot.fieldId, child),
        );
    // A line with no reading for this state is not drawn, except in the editor.
    final rowCount = card.rowCount;
    final rows = [
      for (var r = 0; r < rowCount; r++) [for (final s in slots) if (s.placement.row == r) s],
    ];
    // In the editor an empty zone keeps a height as a drop target.
    final minZoneHeight = editing == null ? 0.0 : 36.0;
    final bottom = <Widget>[
      for (var r = 0; r < rowCount; r++)
        if (rows[r].isNotEmpty || editing != null)
          zone(
            BatteryCardZone.bottom,
            r,
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: minZoneHeight),
              child: line(rows[r]),
            ),
          ),
      if (editing != null)
        zone(
          BatteryCardZone.bottom,
          rowCount,
          SizedBox(
            height: minZoneHeight,
            width: double.infinity,
            child: Icon(Icons.add, size: 18, color: AppColors.textSecondary.withValues(alpha: 0.6)),
          ),
        ),
    ];

    return DashboardCard(
      glowColor: isCharging
          ? AppColors.success
          : (isGenerating ? AppColors.warning : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _topLine(context, card, slots, editing),
          const SizedBox(height: 10),
          () {
            final bar = ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: _SocBar(
                percent: barPercent,
                isCharging: isCharging,
                isGenerating: isGenerating,
                sweepController: _socBarSweepController,
              ),
            );
            return editing == null ? bar : editing.element(batteryCardBarElement, bar);
          }(),
          if (bottom.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (var i = 0; i < bottom.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              bottom[i],
            ],
          ],
        ],
      ),
    );
  }
}

/// What one reading shows: icon, value and, for a custom metric, the short
/// name the user gave it.
class _Reading {
  const _Reading({
    required this.icon,
    required this.value,
    required this.semanticsLabel,
    this.label,
    this.color,
    this.leading,
  });

  /// Drawn at the given size in place of [icon] (the pulsing state icon).
  final Widget Function(double size)? leading;

  final IconData icon;
  final String value;
  final String semanticsLabel;
  final String? label;

  /// The state colour of icon and value; null is the ordinary text colour.
  final Color? color;
}

/// One reading's place on the card: position, size and what it shows now
/// (none, one, or for the charge times one per limit).
class _CardSlot {
  const _CardSlot({
    required this.fieldId,
    required this.placement,
    required this.readings,
    this.dimmed = false,
    this.flagOverflow = false,
  });

  final String fieldId;
  final BatteryCardPlacement placement;
  final List<_Reading> readings;

  /// In the editor: a reading the dashboard would not show right now.
  final bool dimmed;

  /// In the editor: mark the reading when its value does not fit its place.
  final bool flagOverflow;
}

/// One line under the bar. Never wraps: each reading gets its share of the
/// width (`batteryCardRowUnits`), the last one the rest, and a value too long
/// is cut short. Empty places keep their size, so nothing moves when a value
/// comes or goes.
class _CardLine extends StatelessWidget {
  const _CardLine({required this.slots, required this.element});

  final List<_CardSlot> slots;
  final Widget Function(_CardSlot slot, Widget child) element;

  @override
  Widget build(BuildContext context) {
    if (slots.isEmpty) return const SizedBox(width: double.infinity);
    var used = 0;
    for (final slot in slots) {
      used += batteryCardRowUnits(slot.placement.size);
    }
    final spare = used < kBatteryCardRowUnits ? kBatteryCardRowUnits - used : 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < slots.length; i++)
          Expanded(
            flex: batteryCardRowUnits(slots[i].placement.size) +
                (i == slots.length - 1 ? spare : 0),
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: i < slots.length - 1 ? 8 : 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: element(slots[i], _SlotView(slot: slots[i])),
              ),
            ),
          ),
      ],
    );
  }
}

/// The readings of one place side by side, or an invisible stand-in of the
/// same height when there is nothing to show.
class _SlotView extends StatelessWidget {
  const _SlotView({required this.slot});

  final _CardSlot slot;

  @override
  Widget build(BuildContext context) {
    final metrics = batteryCardPlacementMetrics(slot.placement);
    if (slot.readings.isEmpty) {
      return Visibility(
        visible: false,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: metrics.icon, height: metrics.icon),
            Text(' ', style: _readingStyle(context, slot.placement, null)),
          ],
        ),
      );
    }
    final views = [
      for (final r in slot.readings)
        _ReadingView(reading: r, placement: slot.placement, flagOverflow: slot.flagOverflow),
    ];
    final view = views.length == 1
        ? views.single
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < views.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Flexible(child: views[i]),
              ],
            ],
          );
    return slot.dimmed ? Opacity(opacity: 0.4, child: view) : view;
  }
}

TextStyle? _readingStyle(BuildContext context, BatteryCardPlacement placement, Color? color) {
  final metrics = batteryCardPlacementMetrics(placement);
  return Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: metrics.font,
        fontWeight: metrics.weight,
        color: color,
      );
}

/// One reading: icon, optional custom name and value. With [flagOverflow]
/// (editor) a value cut short shows a warning in place of its icon.
class _ReadingView extends StatelessWidget {
  const _ReadingView({required this.reading, required this.placement, this.flagOverflow = false});

  final _Reading reading;
  final BatteryCardPlacement placement;
  final bool flagOverflow;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.textSecondary;
    final metrics = batteryCardPlacementMetrics(placement);
    final span = TextSpan(children: [
      if (reading.label != null)
        TextSpan(
          text: '${reading.label} ',
          style: TextStyle(color: muted, fontWeight: FontWeight.w400),
        ),
      TextSpan(text: reading.value),
    ]);
    final style = _readingStyle(context, placement, reading.color);
    Widget build(bool overflowing) => Semantics(
          label: reading.semanticsLabel,
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              overflowing
                  ? Icon(Icons.warning_amber_rounded, size: metrics.icon, color: AppColors.warning)
                  : reading.leading?.call(metrics.icon) ??
                      Icon(reading.icon,
                          size: metrics.icon, color: reading.color ?? muted.withValues(alpha: 0.8)),
              const SizedBox(width: 4),
              Flexible(
                child: Text.rich(span, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        );
    if (!flagOverflow) return build(false);
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(style: style, children: [span]),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final needed = metrics.icon + 4 + painter.width;
      painter.dispose();
      return build(constraints.hasBoundedWidth && needed > constraints.maxWidth + 0.5);
    });
  }
}

/// The state-of-charge bar, with the sweep highlight while charging.
class _SocBar extends StatelessWidget {
  const _SocBar({
    required this.percent,
    required this.isCharging,
    required this.isGenerating,
    required this.sweepController,
  });

  final double percent;
  final bool isCharging;
  final bool isGenerating;
  final AnimationController sweepController;

  @override
  Widget build(BuildContext context) {
    final Color barColor;
    final Color highlightColor;

    if (isCharging) {
      barColor = AppColors.chargingIndicator;
      highlightColor = AppColors.accentHighlight.withValues(alpha: 0.7);
    } else if (isGenerating) {
      barColor = AppColors.warning;
      highlightColor = AppColors.textPrimary.withValues(alpha: 0.6);
    } else {
      if (percent < 20) {
        barColor = AppColors.socLow;
      } else if (percent < 50) {
        barColor = AppColors.socMedium;
      } else {
        barColor = AppColors.socHigh;
      }
      highlightColor = barColor;
    }

    final Widget bar = LinearProgressIndicator(
      value: percent / 100.0,
      backgroundColor: AppColors.surfaceInput.withValues(alpha: 0.7),
      valueColor: AlwaysStoppedAnimation<Color>(barColor),
      minHeight: 10,
      borderRadius: BorderRadius.circular(5),
    );

    if (!isCharging && !isGenerating) return bar;

    // The sweep runs at frame rate while charging; without a boundary it
    // repaints the surrounding card.
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: sweepController,
        builder: (context, child) {
          return ShaderMask(
            shaderCallback: (bounds) {
              return LinearGradient(
                colors: [
                  barColor.withValues(alpha: 0.0),
                  highlightColor,
                  barColor.withValues(alpha: 0.0),
                ],
                stops: const [0.3, 0.5, 0.7],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                transform: SlidingGradientTransform(slidePercent: sweepController.value),
              ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height));
            },
            blendMode: BlendMode.overlay,
            child: child,
          );
        },
        child: bar,
      ),
    );
  }
}
