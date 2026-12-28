import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_render_image.dart';

/// Every image the vehicle screens draw for [vehicles], in decoding order:
/// [active]'s two views and overlays first, then the other vehicles.
Set<String> vehicleImagePathsToWarm(
  Vehicle? active,
  List<Vehicle> vehicles,
  VehicleLayoutConfig? layout,
) =>
    {
      if (active != null) ...[
        ..._viewPaths(active),
        if (layout != null) ..._overlayPaths(active, layout),
      ],
      for (final vehicle in vehicles) ..._viewPaths(vehicle),
    };

Iterable<String> _viewPaths(Vehicle vehicle) => [
      for (final path in [
        vehicle.getSideImagePath(),
        vehicle.getTopViewImagePath(),
      ])
        if (path != null && path.isNotEmpty) path,
    ];

/// The overlays [vehicle]'s screen can draw: hood, trunk, charge port,
/// headlights, doors and tyres in either state, plus the charge-state and
/// charge-mode images. None for the fallback model or a custom photo
/// ([Vehicle.getFullOverlayImagePath] returns null).
Iterable<String> _overlayPaths(Vehicle vehicle, VehicleLayoutConfig layout) {
  final points = <OverlayPoint?>[
    layout.hood,
    layout.trunk,
    layout.chargePort,
    layout.headlights,
    layout.doorFL,
    layout.doorFR,
    layout.doorRL,
    layout.doorRR,
    ...?layout.tyres,
  ];
  final relative = <String?>[
    for (final point in points) ...[
      point?.activeStateImagePath,
      point?.inactiveStateImagePath,
    ],
    ...?layout.chargeStateOverlay?.imagePathMap.values,
    ...?layout.chargeModeOverlay?.imagePathMap.values,
  ];

  final paths = <String>[];
  for (final path in relative) {
    if (path == null || path.isEmpty) continue;
    final full = vehicle.getFullOverlayImagePath(path);
    if (full != null) paths.add(full);
  }
  return paths;
}

/// Decodes the vehicle renders and overlays into the image cache ahead of
/// navigation, so the vehicle screen does not appear with empty image slots.
///
/// Covers both views of every saved vehicle plus the active one's overlays in
/// both states (only its layout config is loaded).
///
/// Must sit inside [MaterialApp.builder]: [precacheImage] keys on the context's
/// image configuration, so warming from above the app would miss.
///
/// Follows [MetricWatch.watchVehicleChrome] and the layout config's identity.
/// A custom top image replaced on its own is missed, but its picker has
/// already decoded it.
class VehicleImageWarmer extends StatefulWidget {
  const VehicleImageWarmer({super.key, required this.child});

  final Widget? child;

  @override
  State<VehicleImageWarmer> createState() => _VehicleImageWarmerState();
}

class _VehicleImageWarmerState extends State<VehicleImageWarmer> {
  /// Paths already handed to [precacheImage]. A custom image that failed is
  /// dropped so a later pass retries it (its file can appear later). A failed
  /// asset stays in: some overlays named by layouts are not in the bundle
  /// (`test/vehicle_asset_paths_test.dart`), and a retry only repeats the log.
  final Set<String> _warmed = {};

  @override
  Widget build(BuildContext context) {
    final provider = context.watchVehicleChrome();
    // The layout config names the overlays and loads after the vehicle, so it
    // needs its own selector. Identity is enough: every load replaces it whole.
    context.select<OvmsDataProvider, int>(
      (p) => identityHashCode(p.activeVehicleLayoutConfig),
    );
    _scheduleWarm(
      provider.activeVehicle,
      provider.savedVehicles,
      provider.activeVehicleLayoutConfig,
    );
    return widget.child ?? const SizedBox.shrink();
  }

  void _scheduleWarm(
    Vehicle? active,
    List<Vehicle> vehicles,
    VehicleLayoutConfig? layout,
  ) {
    final pending =
        vehicleImagePathsToWarm(active, vehicles, layout).difference(_warmed);
    if (pending.isEmpty) return;

    _warmed.addAll(pending);
    // Not from build itself: that would resolve images mid-frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _warm(pending));
  }

  Future<void> _warm(Set<String> paths) async {
    for (final path in paths) {
      if (!mounted) return;
      final isCustomImage = p.isAbsolute(path);
      await precacheImage(
        vehicleRenderImage(path),
        context,
        onError: (error, stackTrace) {
          if (isCustomImage) _warmed.remove(path);
          appLog('VehicleImageWarmer: could not precache $path: $error');
        },
      );
    }
  }
}
