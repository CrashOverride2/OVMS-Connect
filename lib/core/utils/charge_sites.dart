import 'dart:math' as math;

import 'package:latlong2/latlong.dart' as latlong;

import 'package:ovms_connect/core/models/charge_log_models.dart';
import 'package:ovms_connect/core/utils/map_camera_fit.dart';

/// Peak power in kW above which a session was DC; 22 kW (three phases at 32 A) is
/// the AC maximum. The server records no connector type.
const double kFastChargeThresholdKw = 22.0;

/// Sessions closer than this many metres are one place, allowing for GPS error and
/// neighbouring bays.
const double kChargeSiteRadiusM = 100.0;

/// One place the car was charged at, with every session there.
class ChargeSite {
  ChargeSite(List<ChargeSummary> sessions)
      : sessions = List<ChargeSummary>.unmodifiable(<ChargeSummary>[
          ...sessions
        ]..sort((a, b) => b.startTime.compareTo(a.startTime))),
        position = latlong.LatLng(
          sessions.map((c) => c.startLatitude!).reduce((a, b) => a + b) /
              sessions.length,
          sessions.map((c) => c.startLongitude!).reduce((a, b) => a + b) /
              sessions.length,
        );

  /// Newest first.
  final List<ChargeSummary> sessions;
  final latlong.LatLng position;

  int get count => sessions.length;
  DateTime get lastStart => sessions.first.startTime;

  /// Energy over the sessions that recorded it; null when none did.
  double? get totalEnergyKwh {
    final known = sessions.map((c) => c.energyAddedKwh).whereType<double>();
    return known.isEmpty ? null : known.reduce((a, b) => a + b);
  }

  double? get maxPowerKw {
    final known = sessions.map((c) => c.maxPowerKw).whereType<double>();
    return known.isEmpty ? null : known.reduce(math.max);
  }

  /// Whether any session there exceeded what AC can deliver.
  bool get isFast => (maxPowerKw ?? 0) > kFastChargeThresholdKw;
}

/// The places among [charges] with a usable location, grouped by
/// [kChargeSiteRadiusM]: busiest first, then most recent.
List<ChargeSite> chargeSitesOf(List<ChargeSummary> charges) {
  final located = charges.where((c) {
    final lat = c.startLatitude;
    final lon = c.startLongitude;
    return lat != null &&
        lon != null &&
        // The native map refuses coordinates off the globe outright.
        lat.isFinite &&
        lon.isFinite &&
        lat.abs() <= 90 &&
        lon.abs() <= 180 &&
        // 0/0 is a module without a fix.
        (lat.abs() > 0.1 || lon.abs() > 0.1);
  }).toList();
  // Haversine, because Vincenty throws for points it cannot converge on, which
  // would fail the whole layer.
  const distance = latlong.Distance(calculator: latlong.Haversine());
  final taken = List<bool>.filled(located.length, false);
  final sites = <ChargeSite>[];
  for (var i = 0; i < located.length; i++) {
    if (taken[i]) continue;
    taken[i] = true;
    final seed = latlong.LatLng(
        located[i].startLatitude!, located[i].startLongitude!);
    final members = [located[i]];
    for (var j = i + 1; j < located.length; j++) {
      if (taken[j]) continue;
      final other = latlong.LatLng(
          located[j].startLatitude!, located[j].startLongitude!);
      if (distance.as(latlong.LengthUnit.Meter, seed, other) <=
          kChargeSiteRadiusM) {
        taken[j] = true;
        members.add(located[j]);
      }
    }
    sites.add(ChargeSite(members));
  }
  sites.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : b.lastStart.compareTo(a.lastStart);
  });
  return sites;
}

/// What one map marker stands for at the current zoom: one place, or several too
/// close together on screen.
class ChargeSiteGroup {
  ChargeSiteGroup(List<ChargeSite> sites)
      : sites = List<ChargeSite>.unmodifiable(sites),
        position = sites.length == 1
            ? sites.first.position
            : latlong.LatLng(
                sites.map((s) => s.position.latitude).reduce((a, b) => a + b) /
                    sites.length,
                sites
                        .map((s) => s.position.longitude)
                        .reduce((a, b) => a + b) /
                    sites.length,
              );

  final List<ChargeSite> sites;
  final latlong.LatLng position;

  bool get isSingle => sites.length == 1;
  int get sessionCount => sites.fold(0, (n, s) => n + s.count);
}

/// Groups [sites] into the markers to draw at [zoom]: places closer than
/// [radiusPx] logical pixels on screen share one. Greedy from the busiest place
/// (the order of [chargeSitesOf]), so a group sits where most charging happened.
List<ChargeSiteGroup> groupChargeSites(List<ChargeSite> sites, double zoom,
    {double radiusPx = 44}) {
  final world = MapCameraFit.worldPx * math.pow(2, zoom);
  ({double x, double y}) project(latlong.LatLng p) => (
        x: (p.longitude + 180) / 360 * world,
        y: (1 - MapCameraFit.mercatorY(p.latitude) / math.pi) / 2 * world,
      );
  final points = [for (final s in sites) project(s.position)];
  final taken = List<bool>.filled(sites.length, false);
  final groups = <ChargeSiteGroup>[];
  for (var i = 0; i < sites.length; i++) {
    if (taken[i]) continue;
    taken[i] = true;
    final members = [sites[i]];
    for (var j = i + 1; j < sites.length; j++) {
      if (taken[j]) continue;
      final dx = points[i].x - points[j].x;
      final dy = points[i].y - points[j].y;
      if (dx * dx + dy * dy < radiusPx * radiusPx) {
        taken[j] = true;
        members.add(sites[j]);
      }
    }
    groups.add(ChargeSiteGroup(members));
  }
  return groups;
}
