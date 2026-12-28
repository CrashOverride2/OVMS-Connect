import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/presentation/screens/detail_info/vehicle_detail_screen.dart';

class VehicleInfoScreen extends StatelessWidget {
  final VehicleDetailScreenController? controller;

  /// The car stage's key for the home shell's one-off hint.
  final GlobalKey? hintStageKey;

  const VehicleInfoScreen({super.key, this.controller, this.hintStageKey});

  @override
  Widget build(BuildContext context) {
    return VehicleDetailScreen(
      key: const ValueKey('vehicle_detail_screen'),
      controller: controller,
      hintStageKey: hintStageKey,
    );
  }
}
