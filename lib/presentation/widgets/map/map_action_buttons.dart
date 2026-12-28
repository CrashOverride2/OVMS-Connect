import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/controllers/map_feature_controller.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/routing_availability_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/folding_tool_stack.dart';
import 'package:ovms_connect/presentation/widgets/map/map_bottom_sheets.dart';

/// The floating action buttons of the map screens, shared by both renderers.
///
/// Which buttons appear follows the *Visible map buttons* setting and what the
/// server supports. Landscape uses a second column, as one would run off the
/// top of the screen.
class MapActionButtons extends StatelessWidget {
  const MapActionButtons({
    super.key,
    required this.controller,
    required this.onTripListPressed,
    this.hintKey,
  });

  final MapFeatureController controller;

  /// Anchor of the map tab's one-off hint. Set on the folded stack, not on this
  /// widget: with no stack an empty box would give the hint a zero-size hole.
  final GlobalKey? hintKey;

  /// Opens the trip list; the host chooses the route or the tablet detail pane.
  final VoidCallback onTripListPressed;

  /// Long-press feedback; the tooltip alone is easy to miss on touch devices.
  void _showFabLabel(BuildContext context, String label) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(label),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
  }

  Widget _fab({
    required BuildContext context,
    required String heroTag,
    required String label,
    required VoidCallback? onPressed,
    required Color backgroundColor,
    required Color foregroundColor,
    required Widget child,
    double elevation = 4.0,
  }) {
    return GestureDetector(
      onLongPress: () => _showFabLabel(context, label),
      child: FloatingActionButton.small(
        heroTag: heroTag,
        onPressed: onPressed,
        tooltip: label,
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        elevation: elevation,
        child: child,
      ),
    );
  }

  /// Icon color that stays legible on a FAB's fill. The two accents have an
  /// on-color in the palette; the semantic fills (`success`, `textTertiary`) do
  /// not and use the luminance rule.
  static Color _onFill(Color background) {
    if (background == AppColors.accentPrimary) return AppColors.onAccentPrimary;
    if (background == AppColors.accentSecondary) {
      return AppColors.onAccentSecondary;
    }
    return AppColors.onFill(background);
  }

  // Takes the color as an argument: a static field would freeze the palette
  // live at first use.
  static Widget _spinner(Color color) => SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
      );

  Widget _chargeFab(BuildContext context, AppLocalizations l10n) {
    final loading = controller.isLoadingChargePoints;
    final shown = controller.showChargePoints;
    final background = loading
        ? AppColors.textTertiary
        : (shown ? AppColors.success : AppColors.accentSecondary);
    final foreground = _onFill(background);
    return _fab(
      context: context,
      heroTag: 'chargePointsFab',
      label: shown ? l10n.map_hideChargePoints : l10n.map_showChargePoints,
      onPressed: loading ? null : controller.toggleChargePointsVisibility,
      backgroundColor: background,
      foregroundColor: foreground,
      child: loading
          ? _spinner(foreground)
          : Icon(shown ? Icons.stop_circle_outlined : Icons.ev_station,
              size: 20),
    );
  }

  Widget _tripFab(BuildContext context, AppLocalizations l10n) {
    final background = AppColors.accentSecondary;
    return _fab(
      context: context,
      heroTag: 'tripListFab',
      label: l10n.tripList_title,
      onPressed: onTripListPressed,
      backgroundColor: background,
      foregroundColor: _onFill(background),
      child: const Icon(Icons.timeline_outlined, size: 20),
    );
  }

  Widget _routeFab(BuildContext context, AppLocalizations l10n) {
    final loading = controller.isLoadingRoute;
    final hasRoute = controller.hasRoute;
    final background = loading
        ? AppColors.textTertiary
        : (hasRoute ? AppColors.success : AppColors.accentSecondary);
    final foreground = _onFill(background);
    return _fab(
      context: context,
      heroTag: 'routeFab',
      label: l10n.map_navigateToVehicle,
      onPressed: loading ? null : () => showRouteOptionsSheet(context, controller),
      backgroundColor: background,
      foregroundColor: foreground,
      child: loading
          ? _spinner(foreground)
          : Icon(hasRoute ? Icons.alt_route : Icons.directions, size: 20),
    );
  }

  Widget _vehicleTrackFab(BuildContext context, AppLocalizations l10n) {
    final tracking = controller.isTrackingVehicleLocation;
    final background =
        tracking ? AppColors.success : AppColors.accentSecondary;
    return _fab(
      context: context,
      heroTag: 'vehicleTrackingFab',
      label: tracking ? l10n.map_stopTrackingVehicle : l10n.map_trackVehicle,
      onPressed: controller.toggleVehicleLocationTracking,
      backgroundColor: background,
      foregroundColor: _onFill(background),
      child: Icon(
        tracking ? Icons.stop_circle_outlined : Icons.directions_car_rounded,
        size: 20,
      ),
    );
  }

  Widget _phoneTrackFab(BuildContext context, AppLocalizations l10n) {
    final getting = controller.isGettingPhoneLocation;
    final tracking = controller.isTrackingPhoneLocation;
    final background = getting
        ? AppColors.textTertiary
        : (tracking ? AppColors.success : AppColors.accentSecondary);
    final foreground = _onFill(background);
    return _fab(
      context: context,
      heroTag: 'phoneLocationFab',
      label: tracking ? l10n.map_stopPhoneTracking : l10n.map_startPhoneTracking,
      onPressed: getting ? null : controller.togglePhoneLocationTracking,
      backgroundColor: background,
      foregroundColor: foreground,
      child: getting
          ? _spinner(foreground)
          : Icon(
              tracking
                  ? Icons.stop_circle_outlined
                  : Icons.person_pin_rounded,
              size: 20),
    );
  }

  Widget _recenterFab(BuildContext context, AppLocalizations l10n) {
    final background = AppColors.accentPrimary;
    return _fab(
      context: context,
      heroTag: 'vehicleLocationFab',
      label: l10n.map_recenter,
      onPressed: controller.recenter,
      backgroundColor: background,
      foregroundColor: _onFill(background),
      elevation: 6.0,
      child: const Icon(Icons.gps_fixed_rounded, size: 22),
    );
  }

  /// The *Visible map buttons* setting cut down to what the configured server
  /// offers. Gated on the server kind, not the transport: a direct WiFi link
  /// does not take the PyOVMS account away.
  Set<MapButton> _shown(BuildContext context) {
    final visible = context.read<AppSettingsProvider>().visibleMapButtons;
    final trips = controller.showTripsButton;
    final routing = RoutingAvailabilityService.server.value != null;
    return {
      for (final button in visible)
        if (switch (button) {
          MapButton.chargePoints || MapButton.tripList => trips,
          MapButton.route => routing,
          MapButton.trackVehicle ||
          MapButton.trackPhone ||
          MapButton.recenter =>
            true,
        })
          button,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final shown = _shown(context);

    // Every button deselected, or gated by the server: no toggle either.
    if (shown.isEmpty) return const SizedBox.shrink();

    return FoldingToolStack(
      key: hintKey,
      icon: Icons.layers_outlined,
      tooltip: l10n.map_tools,
      closeTooltip: l10n.a11y_close,
      toggleColor: AppColors.accentPrimary,
      toggleForegroundColor: _onFill(AppColors.accentPrimary),
      heroTag: 'mapToolsFab',
      tools: _tools(context, l10n, shown),
    );
  }

  Widget _tools(
      BuildContext context, AppLocalizations l10n, Set<MapButton> shown) {
    // The screen's orientation, not an [OrientationBuilder]: the stack is in a
    // column with unbounded height, where that always answers "portrait".
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final spacing = isLandscape ? 6.0 : 12.0;

    final showCharge = shown.contains(MapButton.chargePoints);
    final showTrip = shown.contains(MapButton.tripList);
    final showRoute = shown.contains(MapButton.route);
    final showVehicleTrack = shown.contains(MapButton.trackVehicle);
    final showPhoneTrack = shown.contains(MapButton.trackPhone);
    final showRecenter = shown.contains(MapButton.recenter);

    Widget spaced(Widget w) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [w, SizedBox(height: spacing)]);

    // Sized to the buttons: the scaffold gives the FAB loose constraints the
    // size of the whole body, which a flex would fill, and the one-off hint
    // cuts its hole around this widget's box.
    if (isLandscape) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (showCharge) spaced(_chargeFab(context, l10n)),
              if (showRoute) spaced(_routeFab(context, l10n)),
              if (showVehicleTrack) spaced(_vehicleTrackFab(context, l10n)),
              if (showPhoneTrack) _phoneTrackFab(context, l10n),
            ],
          ),
          SizedBox(width: spacing),
          Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (showTrip) spaced(_tripFab(context, l10n)),
              if (showRecenter) _recenterFab(context, l10n),
            ],
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (showCharge) ...[
          _chargeFab(context, l10n),
          SizedBox(height: spacing)
        ],
        if (showTrip) ...[_tripFab(context, l10n), SizedBox(height: spacing)],
        if (showRoute) ...[
          _routeFab(context, l10n),
          SizedBox(height: spacing)
        ],
        if (showVehicleTrack) ...[
          _vehicleTrackFab(context, l10n),
          SizedBox(height: spacing)
        ],
        if (showPhoneTrack) ...[
          _phoneTrackFab(context, l10n),
          SizedBox(height: spacing)
        ],
        if (showRecenter) _recenterFab(context, l10n),
      ],
    );
  }
}
