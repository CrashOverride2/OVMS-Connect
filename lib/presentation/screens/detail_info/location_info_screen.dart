import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';

/// Position, motion and GPS quality, plus the valet-mode geofence. Several of
/// these update about once a second while driving; each row subscribes to its
/// own metric so the others do not repaint.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(
      topic: constants.topicVPGpsLock,
      title: _gpsLockTitle,
      icon: Icons.gps_fixed_outlined,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicVPLatitude,
      title: _latitudeTitle,
      format: MetricFormat.number,
      precision: 5,
      icon: Icons.my_location_outlined,
    ),
    MetricField(
      topic: constants.topicVPLongitude,
      title: _longitudeTitle,
      format: MetricFormat.number,
      precision: 5,
      icon: Icons.location_on_outlined,
    ),
    MetricField(
      topic: constants.topicVPAltitude,
      title: _altitudeTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'm',
      icon: Icons.landscape_outlined,
    ),
    MetricField(
      topic: constants.topicVPGpsSpeed,
      title: _gpsSpeedTitle,
      format: MetricFormat.speed,
      icon: Icons.speed_outlined,
    ),
    MetricField(
      topic: constants.topicVPSpeed,
      title: _vehicleSpeedTitle,
      format: MetricFormat.speed,
      icon: Icons.directions_car_filled_outlined,
    ),
    MetricField(
      topic: constants.topicVPAcceleration,
      title: _accelerationTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: 'm/s²',
      icon: Icons.show_chart_outlined,
    ),
    MetricField(
      topic: constants.topicVPDirection,
      title: _headingTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: '°',
      icon: Icons.explore_outlined,
    ),
    MetricField(
      topic: constants.topicVPSatCount,
      title: _satsTitle,
      format: MetricFormat.number,
      precision: 0,
      icon: Icons.satellite_alt_outlined,
    ),
    MetricField(
      topic: constants.topicVPGpsSq,
      title: _gpsSignalTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: '%',
      icon: Icons.signal_cellular_alt_outlined,
    ),
    MetricField(
      topic: constants.topicVPGpsHdop,
      title: _hdopTitle,
      format: MetricFormat.number,
      precision: 1,
      icon: Icons.scatter_plot_outlined,
    ),
    MetricField(
      topic: constants.topicVPGpsMode,
      title: _modeTitle,
      icon: Icons.gps_not_fixed_outlined,
    ),
    MetricField(
      topic: constants.topicVPGpsTime,
      title: _gpsTimeTitle,
      format: MetricFormat.utcTime,
      icon: Icons.timer_outlined,
    ),
    MetricField(
      topic: constants.topicVPOdometer,
      title: _odometerTitle,
      format: MetricFormat.distance,
      precision: 0,
      icon: Icons.drive_eta_outlined,
    ),
    MetricField(
      topic: constants.topicVPTrip,
      title: _tripTitle,
      format: MetricFormat.distance,
      icon: Icons.social_distance_outlined,
    ),
    MetricField(
      topic: constants.topicVPLocation,
      title: _locationNameTitle,
      icon: Icons.pin_drop_outlined,
    ),
  ]),
  MetricSection(
    title: _valetTitle,
    fields: [
      MetricField(
        topic: constants.topicVEValet,
        title: _valetModeTitle,
        icon: Icons.local_parking_outlined,
        isBoolSpecial: true,
      ),
      MetricField(
        topic: constants.topicVPValetLatitude,
        title: _valetLatitudeTitle,
        format: MetricFormat.number,
        precision: 5,
        icon: Icons.my_location,
      ),
      MetricField(
        topic: constants.topicVPValetLongitude,
        title: _valetLongitudeTitle,
        format: MetricFormat.number,
        precision: 5,
        icon: Icons.location_on,
      ),
      MetricField(
        topic: constants.topicVPValetDistance,
        title: _valetDistanceTitle,
        format: MetricFormat.smallDistance,
        icon: Icons.social_distance,
      ),
    ],
  ),
];

String _gpsLockTitle(AppLocalizations l10n) =>
    l10n.topicDisplayName_v_p_gpslock;
String _latitudeTitle(AppLocalizations l10n) =>
    l10n.topicDisplayName_v_p_latitude;
String _longitudeTitle(AppLocalizations l10n) =>
    l10n.topicDisplayName_v_p_longitude;
String _altitudeTitle(AppLocalizations l10n) => l10n.location_altitude;
String _gpsSpeedTitle(AppLocalizations l10n) => l10n.location_speedGps;
String _vehicleSpeedTitle(AppLocalizations l10n) => l10n.location_speedVehicle;
String _accelerationTitle(AppLocalizations l10n) => l10n.location_acceleration;
String _headingTitle(AppLocalizations l10n) => l10n.location_heading;
String _satsTitle(AppLocalizations l10n) => l10n.location_sats;
String _gpsSignalTitle(AppLocalizations l10n) => l10n.location_gpsSignal;
String _hdopTitle(AppLocalizations l10n) => l10n.location_hdop;
String _modeTitle(AppLocalizations l10n) => l10n.location_mode;
String _gpsTimeTitle(AppLocalizations l10n) => l10n.location_gpsTime;
String _odometerTitle(AppLocalizations l10n) => l10n.location_odometer;
String _tripTitle(AppLocalizations l10n) => l10n.location_trip;
String _locationNameTitle(AppLocalizations l10n) => l10n.location_locationName;
String _valetTitle(AppLocalizations l10n) => l10n.location_valetTitle;
String _valetModeTitle(AppLocalizations l10n) => l10n.status_valetMode;
String _valetLatitudeTitle(AppLocalizations l10n) => l10n.location_valetLatitude;
String _valetLongitudeTitle(AppLocalizations l10n) =>
    l10n.location_valetLongitude;
String _valetDistanceTitle(AppLocalizations l10n) => l10n.location_valetDistance;
String _screenTitle(AppLocalizations l10n) => l10n.detailScreen_location_title;
String _dataType(AppLocalizations l10n) => l10n.detailScreen_dataType_location;

class LocationInfoScreen extends StatelessWidget {
  final bool showAppBar;
  final String? scrollToTopic;

  const LocationInfoScreen({
    super.key,
    this.showAppBar = true,
    this.scrollToTopic,
  });

  @override
  Widget build(BuildContext context) {
    return MetricDetailView(
      sections: _sections,
      title: _screenTitle,
      dataTypeLabel: _dataType,
      refreshPatterns: const ['v.p.*'],
      showAppBar: showAppBar,
      scrollToTopic: scrollToTopic,
    );
  }
}
