import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/dashboard_common.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_overlays.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_render_image.dart';

/// The car render with everything drawn on it: valet badge, speed while
/// driving, and the layout config's data points, status icons and tyre boxes.
///
/// Subscribes only to the four metrics its own chrome reads; the overlays
/// subscribe per metric (`vehicle_overlays.dart`).
class VehicleStage extends StatefulWidget {
  const VehicleStage({super.key});

  @override
  State<VehicleStage> createState() => _VehicleStageState();
}

class _VehicleStageState extends State<VehicleStage> {
  /// Maximum stage width in logical pixels; on a tablet an uncapped 3:2 stage
  /// would push the rest of the page below the fold.
  static const double _maxStageWidth = 560.0;

  // The car image is the heaviest widget here and independent of live metrics.
  // Returning the identical instance lets the framework skip its subtree, and
  // the RepaintBoundary keeps its raster when a neighbour repaints.

  String? _carImageCacheKey;
  Widget? _carImageCache;

  Widget _carImage(String? path, bool isCustom, AppLocalizations l10n) {
    // The error fallbacks are localized, so the locale belongs in the key.
    final key = '${l10n.localeName}|${isCustom ? 'file' : 'asset'}|$path';
    final cached = _carImageCache;
    if (cached != null && key == _carImageCacheKey) return cached;

    final Widget built;
    if (path == null) {
      built = _buildCarImageErrorFallback(l10n.dashboard_imageErrorLoading);
    } else {
      built = RepaintBoundary(
        child: isCustom
            ? Image(
                image: vehicleRenderImage(path),
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  appLog("Error loading dashboard custom car image $path: $error");
                  return _buildCarImageErrorFallback(l10n.dashboard_imageError(path.split('/').last));
                },
              )
            : Image.asset(
                path,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  appLog("Error loading dashboard car image $path: $error");
                  return _buildCarImageErrorFallback(l10n.dashboard_imageError(path.split('/').last));
                },
              ),
      );
    }

    _carImageCacheKey = key;
    _carImageCache = built;
    return built;
  }

  Widget _buildCarImageErrorFallback(String message) {
    return Container(
      height: 200,
      margin: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.textTertiary.withValues(alpha: 0.3)),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 40, color: AppColors.textTertiary),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = watchFormattingSettings(context);
    final provider = context.watchMetrics(const [
      constants.topicVEValet,
      constants.topicVEOn,
      constants.topicVCCharging,
      constants.topicVGGenerating,
      constants.topicVPSpeed,
    ]);
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final activeVehicle = provider.activeVehicle;
    final layoutConfig = provider.activeVehicleLayoutConfig;

    final isValetModeActive = provider.getMetric<bool>(constants.topicVEValet) ?? false;
    final isVehicleOn = provider.getMetric<bool>(constants.topicVEOn) ?? false;
    // Generating wins over charging: a module that reports both is generating.
    final isGenerating = provider.getMetric<bool>(constants.topicVGGenerating) ?? false;
    final isCharging = !isGenerating && (provider.getMetric<bool>(constants.topicVCCharging) ?? false);
    final vehicleSpeedRaw = provider.getMetric(constants.topicVPSpeed);

    final vehicleImage = activeVehicle?.getSideImagePath();
    final isCustomImage = vehicleImage != null && p.isAbsolute(vehicleImage);
    // Cached instance; see [_carImage].
    final carImage = _carImage(vehicleImage, isCustomImage, l10n);

    final stage = AspectRatio(
      aspectRatio: 3.0 / 2.0,
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          return Stack(
            alignment: Alignment.center,
            children: [
              // Soft halo: the renders are transparent-backed, and a black car
              // on a dark theme (or white on a light one) would vanish.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.of(context).vehicleStage),
                ),
              ),
              SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                child: carImage,
              ),
              if (isValetModeActive)
                Positioned(
                  top: 4.0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.textPrimary.withValues(alpha: 0.7), width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_parking_rounded, size: 16, color: AppColors.textPrimary),
                        const SizedBox(width: 4),
                        Text(
                          l10n.dashboard_valetMode,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (isVehicleOn && !isCharging && isMetricValid(vehicleSpeedRaw))
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.center,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceBase.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: AppColors.accentPrimary.withValues(alpha: 0.5), width: 1),
                      ),
                      child: Text(
                        settingsProvider.formatSpeed(l10n, vehicleSpeedRaw),
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accentPrimary,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ),
              if (layoutConfig?.sideDataPoints != null)
                for (final dp in layoutConfig!.sideDataPoints!)
                  DataPointOverlay(point: dp, carImageConstraints: constraints),
              if (layoutConfig?.sideStatefulIconPoints != null)
                for (final icon in layoutConfig!.sideStatefulIconPoints!)
                  StatefulIconOverlay(point: icon, carImageConstraints: constraints),
              if (layoutConfig?.sideTyreDataPoints != null)
                for (final tp in layoutConfig!.sideTyreDataPoints!)
                  TyreDataOverlay(point: tp, carImageConstraints: constraints),
            ],
          );
        },
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxStageWidth),
        child: stage,
      ),
    );
  }
}
