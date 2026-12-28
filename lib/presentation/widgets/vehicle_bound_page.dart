import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';

/// Rebuilds [child] from scratch when another vehicle becomes active.
///
/// A module page shows what it read from one car but sends to the active one,
/// so after a switch it would write the first car's settings into the second.
/// Disposing the old state also stops its dialogs and write sequences
/// (unmounted). `ModuleShell` separately refuses to send for the other car.
class VehicleBoundPage extends StatefulWidget {
  const VehicleBoundPage({super.key, required this.child});

  final Widget child;

  @override
  State<VehicleBoundPage> createState() => _VehicleBoundPageState();
}

class _VehicleBoundPageState extends State<VehicleBoundPage> {
  String? _vehicleId;

  @override
  Widget build(BuildContext context) {
    final active =
        context.select<OvmsDataProvider, String?>((p) => p.activeVehicle?.id);
    // No active vehicle is not another vehicle: the page stays.
    _vehicleId = active ?? _vehicleId;
    return KeyedSubtree(key: ValueKey(_vehicleId), child: widget.child);
  }
}
