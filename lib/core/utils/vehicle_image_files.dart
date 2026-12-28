import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Whether [path] is a vehicle photo this app wrote for [vehicleId] and may
/// therefore delete: a file directly in the app's documents directory named
/// `<vehicleId>_…` (`<id>_<role>_<uuid><ext>`, from the layout editor and the
/// backup restore).
///
/// False for anything else: a bundled asset, a file elsewhere, another file in the
/// directory, a path from an earlier install whose container has moved.
bool isOwnVehicleImageFile(
  String path, {
  required String vehicleId,
  required String documentsDir,
}) {
  if (!p.isAbsolute(path)) return false;
  final normalized = p.normalize(path);
  if (!p.equals(p.dirname(normalized), documentsDir)) return false;
  return p.basename(normalized).startsWith('${vehicleId}_');
}

/// Deletes those [candidates] that no vehicle in [vehicles] still names and
/// [isOwnVehicleImageFile] allows; returns the deleted paths. A failure is logged,
/// not thrown: the vehicle is already saved.
Future<List<String>> deleteUnreferencedVehicleImages(
  Iterable<String> candidates, {
  required String vehicleId,
  required Iterable<Vehicle> vehicles,
  required String documentsDir,
}) async {
  final referenced = <String>{
    for (final vehicle in vehicles) ...[
      if (vehicle.customTopImagePath != null) vehicle.customTopImagePath!,
      if (vehicle.customSideImagePath != null) vehicle.customSideImagePath!,
    ],
  };
  final deleted = <String>[];
  for (final path in candidates.toSet()) {
    if (referenced.contains(path)) continue;
    if (!isOwnVehicleImageFile(path,
        vehicleId: vehicleId, documentsDir: documentsDir)) {
      continue;
    }
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
        deleted.add(path);
      }
    } catch (e) {
      appLog('Could not delete replaced vehicle image ${p.basename(path)}: $e');
    }
  }
  return deleted;
}
