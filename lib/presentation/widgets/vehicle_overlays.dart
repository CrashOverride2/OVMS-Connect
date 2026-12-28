import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/ovms_metric_catalog.dart';
import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/utils/icon_utils.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

// Shared rendering of the configurable vehicle overlays (data points, tyre
// data, stateful icons), so a layout looks the same on the dashboard, the
// vehicle screen and in the layout editor.

const String vehicleOverlayIconFontFamily = 'MaterialSymbols';
const double defaultTyreWidgetWidth = 60.0;
const double defaultTyreWidgetHeight = 38.0;

/// The stage width an overlay layout is authored at: the layout editor on a
/// phone in portrait.
///
/// Overlays are positioned as fractions of the car image but sized in logical
/// pixels; [overlayScaleFor] scales them so the composition matches on every
/// stage.
const double overlayReferenceStageWidth = 500.0;

/// Bounds of [overlayScaleFor]: strictly proportional readouts would be too
/// small to read on the dashboard and oversized on a tablet.
const double overlayMinScale = 0.8;
const double overlayMaxScale = 2.0;

/// Content scale for an overlay drawn on a stage of [constraints].
double overlayScaleFor(BoxConstraints constraints) {
  final width = constraints.maxWidth;
  if (!width.isFinite) return 1.0;
  return (width / overlayReferenceStageWidth)
      .clamp(overlayMinScale, overlayMaxScale);
}

/// Glyph size of a [StatefulIconBadge] at scale 1.
const double statefulIconGlyphSize = 22.0;

/// Padding around that glyph at scale 1.
const double statefulIconBadgePadding = 4.0;

Widget? overlayIconFromHex(String? hexString,
    {String fontFamily = vehicleOverlayIconFontFamily}) {
  if (hexString == null || hexString.isEmpty) return null;
  final normalized = hexString.toLowerCase().replaceFirst('0x', '');
  final codePoint = int.tryParse(normalized, radix: 16);
  if (codePoint == null) return null;
  return DynamicIcon(codePoint: codePoint, fontFamily: fontFamily);
}

bool isMetricUnavailable(dynamic rawValue) =>
    rawValue == null ||
    rawValue.toString().isEmpty ||
    rawValue.toString().toLowerCase() == 'n/a';

/// The [index]th entry of a list metric, or null when out of range. A raw
/// String, so a selector compares by value; the lists are rebuilt on every
/// parse and never compare equal.
String? listEntry(List<String> list, int index) =>
    index < 0 || index >= list.length ? null : list[index];

double? numericValue(String? raw) {
  if (raw == null) return null;
  final value = raw.trim();
  if (value.isEmpty || value.toLowerCase() == 'n/a') return null;
  return double.tryParse(value.replaceAll(RegExp(r'[^\d.-]'), ''));
}

bool boolValue(String? raw, {bool defaultValue = false}) {
  if (raw == null) return defaultValue;
  final v = raw.trim().toLowerCase();
  return v == '1' || v == 'true' || v == 'yes';
}

/// Whether an entry of an alert list (`v.t.alert`, `v.b.c.*.alert`) asks for
/// attention. These are levels (0 normal, 1 warning, 2 alert), not switches, so
/// [boolValue] alone misses level 2.
bool isAlertLevel(String? raw) =>
    boolValue(raw) || (double.tryParse(raw?.trim() ?? '') ?? 0) > 0;

double? numericListValue(List<String> list, int index) =>
    numericValue(listEntry(list, index));

/// The visual card of a [DataPoint]: label and icon above the metric value.
///
/// `widthPercent` is the card's width relative to the car image; without it the
/// card sizes to its content, capped at 45%. Height follows the content.
/// Renders nothing without a metric value, unless [showPlaceholder] is set
/// (layout editor).
class DataPointCard extends StatelessWidget {
  final DataPoint point;
  final BoxConstraints carImageConstraints;
  final bool showPlaceholder;

  const DataPointCard({
    super.key,
    required this.point,
    required this.carImageConstraints,
    this.showPlaceholder = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<AppSettingsProvider>();
    final theme = Theme.of(context);

    final rawValue = context.watchMetric(point.mqttTopic);
    if (!showPlaceholder && isMetricUnavailable(rawValue)) {
      return const SizedBox.shrink();
    }

    String displayValue = l10n.valueNotAvailable;
    String displayUnit = point.unit ?? '';
    Color valueColor = AppColors.textPrimary;

    if (rawValue is bool) {
      displayValue =
          rawValue ? l10n.widget_metricCard_yes : l10n.widget_metricCard_no;
      valueColor = rawValue ? AppColors.success : AppColors.warning;
    } else if (rawValue is num) {
      if (point.unit == '°C' || point.unit == '°F') {
        displayValue = settings.formatTemperature(l10n, rawValue, precision: 0);
        displayUnit = ''; // formatTemperature includes the unit
      } else {
        displayValue = settings.formatNumber(rawValue, precision: 1);
      }
    } else if (rawValue != null) {
      displayValue = rawValue.toString();
    }

    final double scale = overlayScaleFor(carImageConstraints);
    final double baseFontSize = (point.fontSize ?? 12.0) * scale;
    final double labelFontSize = baseFontSize * 0.83;
    final icon = overlayIconFromHex(point.iconCodepoint);
    final double? cardWidth = point.widthPercent != null
        ? point.widthPercent! * carImageConstraints.maxWidth
        : null;

    // One "Label: value unit" announcement instead of two fragments.
    return Semantics(
      label: '${point.label}: $displayValue$displayUnit',
      excludeSemantics: true,
      child: Container(
      width: cardWidth,
      constraints: cardWidth == null
          ? BoxConstraints(maxWidth: carImageConstraints.maxWidth * 0.45)
          : null,
      margin: EdgeInsets.all(4.0 * scale),
      padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 4 * scale),
      decoration: BoxDecoration(
        color: AppColors.surfaceBase.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(8 * scale),
        border: Border.all(
            color: AppColors.textTertiary.withValues(alpha: 0.3), width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null)
                IconTheme(
                    data: IconThemeData(
                        size: labelFontSize, color: AppColors.accentPrimary),
                    child: icon),
              if (icon != null) SizedBox(width: 4 * scale),
              Flexible(
                child: Text(point.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: labelFontSize,
                        color: AppColors.textSecondary),
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          SizedBox(height: 2 * scale),
          Text('$displayValue$displayUnit',
              style: theme.textTheme.labelLarge
                  ?.copyWith(fontSize: baseFontSize, color: valueColor),
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis),
        ],
      ),
      ),
    );
  }
}

/// [DataPointCard] positioned on the car image (top-left anchored, as the
/// layout editor stores positions).
class DataPointOverlay extends StatelessWidget {
  final DataPoint point;
  final BoxConstraints carImageConstraints;

  const DataPointOverlay({
    super.key,
    required this.point,
    required this.carImageConstraints,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: point.xPercent * carImageConstraints.maxWidth,
      top: point.yPercent * carImageConstraints.maxHeight,
      child: DataPointCard(point: point, carImageConstraints: carImageConstraints),
    );
  }
}

/// The visual tyre box (pressure over temperature). With null [width]/[height]
/// it fills its parent (pre-packaged tyre overlay slots).
class TyreDataVisual extends StatelessWidget {
  final String pressureDisplay;
  final String temperatureDisplay;
  final bool isAlert;
  final double? width;
  final double? height;
  final double fontSize;
  final bool showPlaceholder;

  /// Which tyre this box belongs to, for screen readers; not drawn.
  final String? positionLabel;

  const TyreDataVisual({
    super.key,
    required this.pressureDisplay,
    required this.temperatureDisplay,
    required this.isAlert,
    this.width,
    this.height,
    this.fontSize = 10.0,
    this.showPlaceholder = false,
    this.positionLabel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    if (pressureDisplay == l10n.valueNotAvailable &&
        temperatureDisplay == l10n.valueNotAvailable) {
      return showPlaceholder
          ? SizedBox(width: width, height: height)
          : const SizedBox.shrink();
    }

    TextStyle? valueStyle = theme.textTheme.labelSmall?.copyWith(
      fontSize: fontSize,
      color: isAlert ? AppColors.danger : AppColors.textSecondary,
      fontWeight: FontWeight.w600,
    );

    final announcement = [
      if (positionLabel != null) positionLabel!,
      if (pressureDisplay != l10n.valueNotAvailable) pressureDisplay,
      if (temperatureDisplay != l10n.valueNotAvailable) temperatureDisplay,
      if (isAlert) l10n.status_tyreAlerts,
    ].join(', ');

    return Semantics(
      label: announcement,
      excludeSemantics: true,
      child: Container(
      width: width,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: isAlert
            ? AppColors.danger.withValues(alpha: 0.25)
            : AppColors.surfaceInput.withValues(alpha: 0.5),
        border: Border.all(
          color: isAlert
              ? AppColors.danger.withValues(alpha: 0.7)
              : AppColors.textTertiary.withValues(alpha: 0.4),
          width: isAlert ? 1.5 : 1.0,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (pressureDisplay != l10n.valueNotAvailable)
            Text(pressureDisplay,
                style: valueStyle,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis),
          if (temperatureDisplay != l10n.valueNotAvailable)
            Text(temperatureDisplay,
                style: valueStyle,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis),
        ],
      ),
      ),
    );
  }
}

/// Names a tyre by its TPMS index, matching the vehicle status screen.
String _tyrePositionLabel(AppLocalizations l10n, int index) => switch (index) {
      0 => l10n.status_tyreLabelFrontLeft,
      1 => l10n.status_tyreLabelFrontRight,
      2 => l10n.status_tyreLabelRearLeft,
      3 => l10n.status_tyreLabelRearRight,
      _ => l10n.status_tyreLabelGeneric('${index + 1}'),
    };

/// Resolves a [TyreDataPoint] against the TPMS list metrics and renders it.
class TyreDataCard extends StatelessWidget {
  final TyreDataPoint point;
  final BoxConstraints carImageConstraints;
  final bool showPlaceholder;

  const TyreDataCard({
    super.key,
    required this.point,
    required this.carImageConstraints,
    this.showPlaceholder = false,
  });

  double get _scale => overlayScaleFor(carImageConstraints);

  double get width => point.widthPercent != null
      ? point.widthPercent! * carImageConstraints.maxWidth
      : defaultTyreWidgetWidth * _scale;

  double get height => point.heightPercent != null
      ? point.heightPercent! * carImageConstraints.maxHeight
      : defaultTyreWidgetHeight * _scale;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<AppSettingsProvider>();

    final double? pressureKpa = numericValue(
        context.watchListEntry(constants.topicVTPressure, point.tyreIndex));
    final double? tempCelsius = numericValue(
        context.watchListEntry(constants.topicVTTemp, point.tyreIndex));
    final bool isAlert =
        isAlertLevel(context.watchListEntry(constants.topicVTAlert, point.tyreIndex));

    return TyreDataVisual(
      pressureDisplay: pressureKpa != null
          ? settings.formatPressure(l10n, pressureKpa)
          : l10n.valueNotAvailable,
      temperatureDisplay: tempCelsius != null
          ? settings.formatTemperature(l10n, tempCelsius, precision: 0)
          : l10n.valueNotAvailable,
      isAlert: isAlert,
      width: width,
      height: height,
      fontSize: (point.fontSize ?? 10.0) * _scale,
      showPlaceholder: showPlaceholder,
      positionLabel: _tyrePositionLabel(l10n, point.tyreIndex),
    );
  }
}

/// [TyreDataCard] positioned on the car image (center anchored).
class TyreDataOverlay extends StatelessWidget {
  final TyreDataPoint point;
  final BoxConstraints carImageConstraints;

  const TyreDataOverlay({
    super.key,
    required this.point,
    required this.carImageConstraints,
  });

  @override
  Widget build(BuildContext context) {
    final card = TyreDataCard(
        point: point, carImageConstraints: carImageConstraints);
    return Positioned(
      left: point.xPercent * carImageConstraints.maxWidth - card.width / 2,
      top: point.yPercent * carImageConstraints.maxHeight - card.height / 2,
      child: card,
    );
  }
}

/// The circular badge of a [StatefulIconPoint]. Icon and color follow the
/// bool metric; lock/valet topics get their dedicated color scheme.
class StatefulIconBadge extends StatelessWidget {
  final StatefulIconPoint point;

  /// Content scale, see [overlayScaleFor]. 1.0 outside a car stage.
  final double scale;

  const StatefulIconBadge({super.key, required this.point, this.scale = 1.0});

  @override
  Widget build(BuildContext context) {
    final rawValue = context.watchMetric(point.mqttTopic);

    String? iconHex;
    Color iconColor = AppColors.iconDefault;

    if (rawValue == null || rawValue.toString().toLowerCase() == 'n/a') {
      iconHex = point.iconForNull;
      iconColor = AppColors.textTertiary;
    } else if (rawValue == true) {
      iconHex = point.iconForTrue;
      iconColor = AppColors.danger;
    } else if (rawValue == false) {
      iconHex = point.iconForFalse;
      iconColor = point.mqttTopic == constants.topicVEValet
          ? AppColors.info
          : AppColors.success;
    }

    if (iconHex == null || iconHex.isEmpty) return const SizedBox.shrink();
    final icon = overlayIconFromHex(iconHex);
    if (icon == null) return const SizedBox.shrink();

    // For screen readers: what the glyph stands for and its state.
    final l10n = AppLocalizations.of(context)!;
    final state = rawValue == true
        ? l10n.widget_metricCard_yes
        : (rawValue == false
            ? l10n.widget_metricCard_no
            : l10n.valueNotAvailable);

    return Semantics(
      label: '${labelForMetricPath(point.mqttTopic)}: $state',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.all(statefulIconBadgePadding * scale),
        decoration: BoxDecoration(
          color: AppColors.surfaceBase.withValues(alpha: 0.6),
          shape: BoxShape.circle,
        ),
        child: IconTheme(
            data: IconThemeData(
                size: statefulIconGlyphSize * scale, color: iconColor),
            child: icon),
      ),
    );
  }
}

/// [StatefulIconBadge] positioned on the car image (center anchored).
class StatefulIconOverlay extends StatelessWidget {
  final StatefulIconPoint point;
  final BoxConstraints carImageConstraints;

  const StatefulIconOverlay({
    super.key,
    required this.point,
    required this.carImageConstraints,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: point.xPercent * carImageConstraints.maxWidth,
      top: point.yPercent * carImageConstraints.maxHeight,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: StatefulIconBadge(
            point: point, scale: overlayScaleFor(carImageConstraints)),
      ),
    );
  }
}
