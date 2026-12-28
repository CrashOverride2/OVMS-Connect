import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/dashboard_common.dart';

/// The line under the car: elapsed drive or park time, odometer, elapsed
/// charge or generate time.
///
/// Its own subscription keeps odometer updates (every GPS fix while driving)
/// from repainting the card below.
class TripStatsRow extends StatelessWidget {
  const TripStatsRow({super.key});

  static String _formatParkTime(dynamic secondsRaw) {
    final totalSeconds = _toSeconds(secondsRaw);
    if (totalSeconds == null || totalSeconds <= 0) return 'N/A';

    final duration = Duration(seconds: totalSeconds);
    final days = duration.inDays;
    final hours = duration.inHours.remainder(24);
    final minutes = duration.inMinutes.remainder(60);

    final parts = <String>[];
    if (days > 0) parts.add("${days}d");
    if (hours > 0 || (days > 0 && minutes > 0)) parts.add("${hours}h");
    if (minutes > 0 || (days == 0 && hours == 0)) parts.add("${minutes}m");

    return parts.isNotEmpty ? parts.join(' ') : '0m';
  }

  static String _formatDriveTime(dynamic secondsRaw) {
    final totalSeconds = _toSeconds(secondsRaw);
    if (totalSeconds == null || totalSeconds < 0) return 'N/A';

    final duration = Duration(seconds: totalSeconds);
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    final hours = duration.inHours;
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));

    return hours > 0 ? "$hours:$minutes:$seconds" : "$minutes:$seconds";
  }

  static String _formatChargeTimeUsed(dynamic secondsRaw) {
    final totalSeconds = _toSeconds(secondsRaw);
    if (totalSeconds == null || totalSeconds < 0) return 'N/A';

    final duration = Duration(seconds: totalSeconds);
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    final hours = duration.inHours;
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));

    if (hours > 0) {
      return "$hours:${minutes}h";
    } else if (duration.inMinutes > 0) {
      return "${duration.inMinutes.remainder(60)}:${seconds}m";
    } else {
      return "${seconds}s";
    }
  }

  /// Seconds from a payload of any type. Null means "not a duration"; an
  /// unparsable string yields -1, which every caller rejects.
  static int? _toSeconds(dynamic secondsRaw) {
    if (secondsRaw == null || secondsRaw == 'N/A') return null;
    if (secondsRaw is String) return int.tryParse(secondsRaw) ?? -1;
    if (secondsRaw is num) return secondsRaw.toInt();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = watchFormattingSettings(context);
    final provider = context.watchMetrics(const [
      constants.topicVEOn,
      constants.topicVEParkTime,
      constants.topicVEDriveTime,
      constants.topicVCCharging,
      constants.topicVCTime,
      constants.topicVGGenerating,
      constants.topicVGTime,
      constants.topicVPOdometer,
    ]);
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final isVehicleOn = provider.getMetric<bool>(constants.topicVEOn) ?? false;
    final isGenerating = provider.getMetric<bool>(constants.topicVGGenerating) ?? false;
    final isCharging = !isGenerating && (provider.getMetric<bool>(constants.topicVCCharging) ?? false);

    final parkTimeRaw = provider.getMetric(constants.topicVEParkTime);
    final driveTimeRaw = provider.getMetric(constants.topicVEDriveTime);
    final chargeTimeUsedRaw = provider.getMetric(constants.topicVCTime);
    final generatorTimeRaw = provider.getMetric(constants.topicVGTime);
    final odometerRaw = provider.getMetric(constants.topicVPOdometer);

    final formattedParkTime = _formatParkTime(parkTimeRaw);
    final formattedDriveTime = _formatDriveTime(driveTimeRaw);
    final formattedChargeTimeUsed = _formatChargeTimeUsed(chargeTimeUsedRaw);
    final formattedGeneratorTimeUsed = _formatChargeTimeUsed(generatorTimeRaw);

    final showParkTime = !isVehicleOn && isMetricValid(parkTimeRaw) && formattedParkTime != 'N/A';
    final showDriveTime = isVehicleOn &&
        !isCharging &&
        !isGenerating &&
        isMetricValid(driveTimeRaw) &&
        formattedDriveTime != 'N/A';
    final showChargeTimeUsed =
        isCharging && isMetricValid(chargeTimeUsedRaw) && formattedChargeTimeUsed != 'N/A';
    final showGeneratorTimeUsed =
        isGenerating && isMetricValid(generatorTimeRaw) && formattedGeneratorTimeUsed != 'N/A';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: (showDriveTime || showParkTime)
                  ? _IconStat(
                      icon: showDriveTime ? Icons.timer_outlined : Icons.local_parking_outlined,
                      label: showDriveTime ? l10n.status_driveTime : l10n.status_parkTime,
                      value: showDriveTime ? formattedDriveTime : formattedParkTime,
                      color: AppColors.textTertiary,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          if (isMetricValid(odometerRaw))
            Semantics(
              label: '${l10n.location_odometer}: '
                  '${settingsProvider.formatDistance(l10n, odometerRaw, precision: 0)}',
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.speed_outlined, size: 14, color: AppColors.textTertiary.withValues(alpha: 0.8)),
                  const SizedBox(width: 4),
                  Text(
                    settingsProvider.formatDistance(l10n, odometerRaw, precision: 0),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textTertiary.withValues(alpha: 0.8),
                      fontSize: 12,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            )
          else
            Text(
              l10n.dashboard_waitingForData,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textTertiary.withValues(alpha: 0.6),
                fontSize: 11,
                fontStyle: FontStyle.italic,
              ),
            ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: showChargeTimeUsed
                  ? _IconStat(
                      icon: Icons.hourglass_bottom_outlined,
                      label: l10n.chargeLog_duration,
                      value: formattedChargeTimeUsed,
                      color: AppColors.success.withValues(alpha: 0.9),
                      iconFirst: false,
                    )
                  : (showGeneratorTimeUsed
                      ? _IconStat(
                          icon: Icons.hourglass_bottom_outlined,
                          label: l10n.generator_runTime,
                          value: formattedGeneratorTimeUsed,
                          color: AppColors.warning.withValues(alpha: 0.9),
                          iconFirst: false,
                        )
                      : const SizedBox.shrink()),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small `icon value` pair. [label] never renders; it is what a screen
/// reader announces with the value ("Charging: 1:23h").
class _IconStat extends StatelessWidget {
  const _IconStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.iconFirst = true,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final bool iconFirst;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Text(
      value,
      style: theme.textTheme.labelSmall?.copyWith(color: color, fontSize: 11),
    );
    final iconWidget = Icon(icon, size: 16, color: color);

    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: iconFirst
            ? [iconWidget, const SizedBox(width: 4), text]
            : [text, const SizedBox(width: 4), iconWidget],
      ),
    );
  }
}
