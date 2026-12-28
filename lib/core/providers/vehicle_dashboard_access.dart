import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/models/vehicle_dashboard_fields.dart';
import 'package:ovms_connect/core/models/vehicle_status_card.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/presentation/widgets/tab_visibility.dart';

/// The dashboard configuration in force (status card, detail card fields): the
/// active vehicle's own, or the app-wide one if it has none or no vehicle is
/// selected. The only place that decides which.
///
/// A write goes to the active vehicle, whose first edit starts from the
/// app-wide configuration, or app-wide with none selected.
extension VehicleDashboardAccess on BuildContext {
  /// Rebuilds only on a change of the card in force, a vehicle switch included.
  VehicleStatusCardConfig watchStatusCard() => _watchOwn(
        (v) => v?.statusCard,
        select<AppSettingsProvider, VehicleStatusCardConfig>((s) => s.statusCardDefault),
      );

  VehicleStatusCardConfig readStatusCard() =>
      read<OvmsDataProvider>().activeVehicle?.statusCard ??
      read<AppSettingsProvider>().statusCardDefault;

  /// Applies [change] to the card in force and stores it where it belongs. The
  /// new card is in place before the write.
  Future<void> updateStatusCard(
    VehicleStatusCardConfig Function(VehicleStatusCardConfig current) change,
  ) {
    final provider = read<OvmsDataProvider>();
    final next = change(readStatusCard());
    if (provider.activeVehicle != null) {
      return provider.setActiveVehicleStatusCard(next);
    }
    return read<AppSettingsProvider>().setStatusCardDefault(next);
  }

  /// As [watchStatusCard], for the detail cards' fields.
  VehicleDashboardFields watchDashboardFields() => _watchOwn(
        (v) => v?.dashboardFields,
        select<AppSettingsProvider, VehicleDashboardFields>((s) => s.dashboardFieldsDefault),
      );

  VehicleDashboardFields readDashboardFields() =>
      read<OvmsDataProvider>().activeVehicle?.dashboardFields ??
      read<AppSettingsProvider>().dashboardFieldsDefault;

  /// As [updateStatusCard], for the detail cards' fields.
  Future<void> updateDashboardFields(
    VehicleDashboardFields Function(VehicleDashboardFields current) change,
  ) {
    final provider = read<OvmsDataProvider>();
    final next = change(readDashboardFields());
    if (provider.activeVehicle != null) {
      return provider.setActiveVehicleDashboardFields(next);
    }
    return read<AppSettingsProvider>().setDashboardFieldsDefault(next);
  }

  /// The active vehicle's own value, else [fallback]. Like the metric watchers
  /// it does not subscribe in a hidden tab.
  T _watchOwn<T extends Object>(T? Function(Vehicle?) own, T fallback) {
    final T? value = TabVisibility.of(this)
        ? select<OvmsDataProvider, T?>((p) => own(p.activeVehicle))
        : own(read<OvmsDataProvider>().activeVehicle);
    return value ?? fallback;
  }
}
