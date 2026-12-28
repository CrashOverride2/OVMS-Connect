import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/app_restart.dart';
import 'package:ovms_connect/core/services/pyovms_api_service.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/module_setup_wizard_screen.dart';
import 'package:ovms_connect/presentation/widgets/restart_notice.dart';

/// The vehicles registered on a PyOVMS account, straight from the server.
///
/// Replaces MQTT discovery there, which only finds modules online at that
/// moment; plain brokers have no such list and keep discovery. An account
/// without vehicles is a new user and goes straight to the setup wizard.
///
/// After a setup-time restore ([restartOnFinish]) the flow ends by restarting
/// the app, which a restored configuration needs to be fully in force
/// ([AppRestart]).
class ServerVehiclesScreen extends StatefulWidget {
  const ServerVehiclesScreen({super.key, this.restartOnFinish = false});

  final bool restartOnFinish;

  @override
  State<ServerVehiclesScreen> createState() => _ServerVehiclesScreenState();
}

class _ServerVehiclesScreenState extends State<ServerVehiclesScreen> {
  List<PyovmsVehicleSummary>? _vehicles;
  bool _loading = true;
  bool _failed = false;

  /// Keeps an abandoned wizard from being pushed again right after returning.
  bool _wizardOffered = false;

  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });

    final prefs = await SharedPreferences.getInstance();
    final api = PyovmsApiService.forStoredServer(prefs);
    final apiKey = await SecureCredentialStore.readApiKey();
    if (api == null || apiKey == null || apiKey.isEmpty) {
      api?.dispose();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
      return;
    }

    List<PyovmsVehicleSummary>? vehicles;
    try {
      vehicles = await api.listVehicles(apiKey);
    } finally {
      api.dispose();
    }

    if (vehicles != null) await _rememberAccountName(prefs, vehicles);
    if (!mounted) return;

    setState(() {
      _loading = false;
      _failed = vehicles == null;
      _vehicles = vehicles;
      if (vehicles != null) {
        final known =
            context.read<OvmsDataProvider>().savedVehicles.map((v) => v.id);
        _selected
          ..clear()
          ..addAll(vehicles
              .map((v) => v.vehicleId)
              .where((id) => !known.contains(id)));
      }
    });

    // Not awaited: a pull-to-refresh or a delete waiting on this load would
    // otherwise wait for the wizard to close.
    if (vehicles != null && vehicles.isEmpty) unawaited(_offerWizard());
  }

  /// Records the account name if the login flow could not.
  ///
  /// The passwordless (WebAuthn) login never learns it, but `ovms_username` is
  /// the middle segment of every MQTT topic; the vehicle list carries the owner.
  /// Only fills a blank: overwriting a differing name would silently break a
  /// working setup.
  Future<void> _rememberAccountName(
      SharedPreferences prefs, List<PyovmsVehicleSummary> vehicles) async {
    final stored = prefs.getString('ovms_username');
    if (stored != null && stored.isNotEmpty) return;

    final owner = vehicles
        .map((v) => v.ownerUsername)
        .firstWhere((name) => name != null && name.isNotEmpty && name != 'N/A',
            orElse: () => null);
    if (owner == null) return;

    appLog('ServerVehiclesScreen: learned account name from the vehicle list');
    await prefs.setString('ovms_username', owner);
  }

  Future<void> _offerWizard() async {
    if (_wizardOffered || !mounted) return;
    _wizardOffered = true;
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ModuleSetupWizardScreen(
              restartOnFinish: widget.restartOnFinish)),
    );
    if (mounted) await _load();
  }

  /// Removes a vehicle from the server, after the confirmation the web interface
  /// (`edit_vehicle.html`) asks for: the vehicle's ID typed out.
  ///
  /// Deletion takes the recorded history with it, trips and charge logs included,
  /// and cannot be undone.
  Future<void> _confirmDelete(PyovmsVehicleSummary vehicle) async {
    final l10n = AppLocalizations.of(context)!;
    final id = vehicle.id;
    if (id == null) return;

    final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => _DeleteVehicleDialog(vehicle: vehicle),
        ) ??
        false;
    if (!confirmed || !mounted) return;

    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    final api = PyovmsApiService.forStoredServer(prefs);
    final apiKey = await SecureCredentialStore.readApiKey();
    if (api == null || apiKey == null) {
      // Nothing to delete with: keep the list and clear the spinner.
      api?.dispose();
      if (mounted) setState(() => _loading = false);
      return;
    }

    final VehicleDeleteOutcome outcome;
    try {
      outcome = await api.deleteVehicle(apiKey: apiKey, id: id);
    } finally {
      api.dispose();
    }
    if (!mounted) return;

    if (outcome == VehicleDeleteOutcome.success) {
      // The local copy would point at a vehicle the server no longer knows and
      // silently receive nothing.
      final provider = context.read<OvmsDataProvider>();
      final local = provider.savedVehicles
          .where((v) => v.id == vehicle.vehicleId)
          .toList();
      for (final v in local) {
        await provider.deleteVehicle(v);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(switch (outcome) {
          VehicleDeleteOutcome.tripDataBusy =>
            l10n.serverVehicles_deleteTripDataBusy,
          VehicleDeleteOutcome.notAllowed => l10n.serverVehicles_deleteDenied,
          _ => l10n.serverVehicles_deleteFailed,
        }),
        backgroundColor: AppColors.danger,
      ));
    }
    await _load();
  }

  Future<void> _addSelected() async {
    final provider = context.read<OvmsDataProvider>();
    final vehicles = _vehicles ?? const <PyovmsVehicleSummary>[];
    var first = provider.savedVehicles.isEmpty;

    for (final vehicle in vehicles) {
      if (!_selected.contains(vehicle.vehicleId)) continue;
      final modelKey = guessModelKeyFromId(vehicle.vehicleId);
      await provider.addNewVehicleToList(
        vehicle.vehicleId,
        modelKey: modelKey,
        colorKey: availableVehicleVisuals[modelKey]?.colors.first,
        makeActive: first,
      );
      first = false;
    }
    if (!mounted) return;
    if (widget.restartOnFinish) {
      await restartAppWithNotice(context);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final vehicles = _vehicles;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.serverVehicles_title),
        actions: [
          IconButton(
            tooltip: l10n.serverVehicles_refresh,
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding:
                    withBottomSystemInset(context, const EdgeInsets.all(16)),
                children: [
                  if (_failed) ...[
                    Text(l10n.serverVehicles_loadFailed),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _load,
                      child: Text(l10n.serverVehicles_retry),
                    ),
                    // The back gesture restarts as well, but only the button says so.
                    if (widget.restartOnFinish) ...[
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        icon: const Icon(Icons.restart_alt),
                        label: Text(AppRestart.supportsRelaunch
                            ? l10n.restart_action
                            : l10n.restart_actionIos),
                        onPressed: () => restartAppWithNotice(context),
                      ),
                    ],
                  ] else ...[
                    Text(
                      vehicles == null || vehicles.isEmpty
                          ? l10n.serverVehicles_emptyHint
                          : widget.restartOnFinish
                              ? AppRestart.supportsRelaunch
                                  ? l10n.serverVehicles_restartHint
                                  : l10n.serverVehicles_restartHintIos
                              : l10n.serverVehicles_hint,
                      style: TextStyle(color: AppColors.textTertiary),
                    ),
                    const SizedBox(height: 16),
                    for (final vehicle in vehicles ?? const <PyovmsVehicleSummary>[])
                      _VehicleRow(
                        vehicle: vehicle,
                        selected: _selected.contains(vehicle.vehicleId),
                        onChanged: (value) => setState(() => value
                            ? _selected.add(vehicle.vehicleId)
                            : _selected.remove(vehicle.vehicleId)),
                        onDelete: () => _confirmDelete(vehicle),
                      ),
                    const SizedBox(height: 16),
                    if (_selected.isNotEmpty)
                      FilledButton(
                        onPressed: _addSelected,
                        child: Text(
                            l10n.serverVehicles_addAction(_selected.length)),
                      )
                    else if (widget.restartOnFinish)
                      FilledButton.icon(
                        icon: const Icon(Icons.restart_alt),
                        label: Text(AppRestart.supportsRelaunch
                            ? l10n.restart_action
                            : l10n.restart_actionIos),
                        onPressed: () => restartAppWithNotice(context),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      label: Text(l10n.gettingStarted_setupEntry),
                      onPressed: () {
                        _wizardOffered = false;
                        _offerWizard();
                      },
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _VehicleRow extends StatelessWidget {
  const _VehicleRow({
    required this.vehicle,
    required this.selected,
    required this.onChanged,
    required this.onDelete,
  });

  final PyovmsVehicleSummary vehicle;
  final bool selected;
  final ValueChanged<bool> onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final alreadyKnown = context
        .read<OvmsDataProvider>()
        .savedVehicles
        .any((v) => v.id == vehicle.vehicleId);

    return CheckboxListTile(
      value: selected,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: alreadyKnown ? null : (value) => onChanged(value ?? false),
      title: Text(vehicle.displayName),
      secondary: IconButton(
        tooltip: l10n.serverVehicles_deleteTooltip,
        icon: Icon(Icons.delete_outline, color: AppColors.danger),
        onPressed: vehicle.id == null ? null : onDelete,
      ),
      // No state of charge here: irrelevant for choosing vehicles.
      subtitle: Row(
        children: [
          _StatusBadge(vehicle: vehicle),
          if (alreadyKnown) ...[
            const SizedBox(width: 8),
            Text(l10n.serverVehicles_alreadyAdded,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.textTertiary)),
          ],
        ],
      ),
    );
  }
}

/// Confirms a deletion by making the user type the vehicle's ID, as the
/// server's web interface does: the erased history cannot be recovered.
class _DeleteVehicleDialog extends StatefulWidget {
  const _DeleteVehicleDialog({required this.vehicle});
  final PyovmsVehicleSummary vehicle;

  @override
  State<_DeleteVehicleDialog> createState() => _DeleteVehicleDialogState();
}

class _DeleteVehicleDialogState extends State<_DeleteVehicleDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final id = widget.vehicle.vehicleId;
    final matches = _controller.text.trim().toUpperCase() == id.toUpperCase();

    return AlertDialog(
      title: Text(l10n.serverVehicles_deleteTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.serverVehicles_deleteWarning),
          const SizedBox(height: 12),
          Text(l10n.serverVehicles_deleteConfirmPrompt(id)),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: id),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.common_cancel),
        ),
        TextButton(
          onPressed: matches ? () => Navigator.of(context).pop(true) : null,
          child: Text(l10n.serverVehicles_deleteAction,
              style: TextStyle(
                  color: matches ? AppColors.danger : AppColors.textTertiary)),
        ),
      ],
    );
  }
}

/// The connection badge the server's own dashboard shows.
///
/// `V2` alone is not shown as plain "online": the module is reachable, but over
/// a protocol this app cannot read here, so the vehicle would stay blank.
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.vehicle});
  final PyovmsVehicleSummary vehicle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (color, label) = switch (vehicle) {
      _ when vehicle.isOnlineV3 => (
          AppColors.success,
          l10n.serverVehicles_online(vehicle.connectionType)
        ),
      _ when vehicle.isOnline => (
          AppColors.warning,
          l10n.serverVehicles_onlineV2Only
        ),
      _ => (AppColors.textTertiary, l10n.serverVehicles_offline),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(label,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: color, fontWeight: FontWeight.bold)),
    );
  }
}
