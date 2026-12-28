import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/models/module_location.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';

/// The module's geofences: named circles checked against its own GPS, and what
/// it does on crossing them.
///
/// Read from `config list locations` and written back whole, never through
/// `location set`, which drops a location's actions (see [ModuleLocation]).
/// Absent on V2: the passthrough turns the value's commas into `;`, the
/// separator of the actions.
class LocationsScreen extends StatefulWidget {
  const LocationsScreen({super.key, @visibleForTesting this.shell});

  final ModuleShell? shell;

  @override
  State<LocationsScreen> createState() => _LocationsScreenState();
}

class _LocationsScreenState extends State<LocationsScreen> {
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());

  List<ModuleLocation> _locations = const [];
  List<String> _invalid = const [];
  ModuleLocationStatus? _status;
  bool _loading = true;
  bool _silent = false;
  bool _busy = false;

  /// Whether the one-off hint at the add button is up. Decided after the load,
  /// and only for a module that answered.
  bool _showHint = false;
  final GlobalKey _addKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Recorded as seen when shown, not when dismissed.
  Future<void> _maybeShowHint() async {
    if (_silent) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.moduleLocations)) return;
    setState(() => _showHint = true);
    await FeatureHintStore.markSeen(prefs, FeatureHint.moduleLocations);
  }

  Future<void> _load() async {
    setState(() {
      _loading = _locations.isEmpty && _status == null;
      _silent = false;
    });
    final instances = await _shell.configList('locations');
    if (!mounted) return;
    final status = await _shell.run('location status');
    if (!mounted) return;
    setState(() {
      _silent = instances == null;
      if (instances != null) {
        final decoded = decodeLocations(instances);
        _locations = decoded.valid;
        _invalid = decoded.invalid;
      }
      if (status != null && !looksLikeShellError(status)) {
        _status = parseLocationStatus(status);
      }
      _loading = false;
    });
    await _maybeShowHint();
  }

  void _say(String message, Color color) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));

  /// Refuses a write over V2, which would have turned the value's commas into
  /// `;`. The hub hides this page there, but an open page can drop from a
  /// direct link to V2.
  bool _refuseOnV2(AppLocalizations l10n) {
    if (!context.read<OvmsDataProvider>().isV2Mode) return false;
    _say(l10n.moduleLocations_v2Refused, AppColors.danger);
    return true;
  }

  Future<void> _edit(ModuleLocation? existing) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<OvmsDataProvider>();
    if (_refuseOnV2(l10n)) return;
    final result = await showModalBottomSheet<ModuleLocation>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _LocationEditor(
        existing: existing,
        takenNames: [for (final l in _locations) l.name],
        vehiclePosition: () {
          final lat = provider.getMetric<num>('v/p/latitude');
          final lon = provider.getMetric<num>('v/p/longitude');
          if (lat == null || lon == null) return null;
          return (lat.toDouble(), lon.toDouble());
        },
      ),
    );
    if (result == null || !mounted || _refuseOnV2(l10n)) return;
    setState(() => _busy = true);
    final write = await _shell.configSet('locations', result.name, result.encode());
    if (!mounted) return;
    setState(() => _busy = false);
    if (!write.ok) {
      _say(
        write.silent
            ? l10n.moduleForm_noAnswer
            : write.unquotable
                ? l10n.moduleForm_unquotable
                : l10n.moduleForm_rejected(write.output),
        AppColors.danger,
      );
      return;
    }
    await _load();
  }

  Future<void> _remove(String name) async {
    final l10n = AppLocalizations.of(context)!;
    if (_refuseOnV2(l10n)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.moduleLocations_removeTitle(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.common_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.moduleWifi_removeAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final write = await _shell.configRm('locations', name);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!write.ok) {
      _say(l10n.moduleForm_rejected(write.output), AppColors.danger);
      return;
    }
    await _load();
  }

  String _actionLabel(AppLocalizations l10n, LocationAction action) {
    final when = action.enter ? l10n.moduleLocations_onEnter : l10n.moduleLocations_onLeave;
    final what = switch (action.kind) {
      LocationActionKind.homelink =>
        l10n.moduleLocations_actionHomelink(action.params.split(',').first),
      LocationActionKind.notify => l10n.moduleLocations_actionNotify(action.params),
      LocationActionKind.acc => l10n.moduleLocations_actionAcc(action.params),
    };
    return '$when: $what';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final enabled = connected && !_busy;
    final status = _status;

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(l10n.moduleLocations_title),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: _addKey,
        onPressed: enabled ? () => _edit(null) : null,
        icon: const Icon(Icons.add_location_alt_outlined),
        label: Text(l10n.moduleLocations_add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: withBottomSystemInset(
                    context, const EdgeInsets.fromLTRB(8, 8, 8, 88)),
                children: [
                  if (!connected)
                    _note(theme, l10n.firmware_notConnected, AppColors.warning),
                  if (_silent) _note(theme, l10n.moduleForm_silent, AppColors.danger),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: Text(l10n.moduleLocations_intro,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: AppColors.textSecondary)),
                  ),
                  if (status != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: Text(
                        [
                          if (status.latitude != null && status.longitude != null)
                            l10n.moduleLocations_vehicleAt(
                                status.latitude!.toStringAsFixed(5),
                                status.longitude!.toStringAsFixed(5))
                          else
                            l10n.moduleLocations_noPosition,
                          if (!status.gpsLock) '· ${l10n.moduleLocations_noGpsLock}',
                          if (status.active.isNotEmpty)
                            '· ${l10n.moduleLocations_inside(status.active.join(', '))}',
                        ].join(' '),
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: AppColors.textTertiary),
                      ),
                    ),
                  if (_locations.isEmpty && _invalid.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(l10n.moduleLocations_empty,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textTertiary)),
                    ),
                  for (final location in _locations)
                    Card(
                      elevation: theme.cardTheme.elevation,
                      shape: theme.cardTheme.shape,
                      color: theme.cardTheme.color,
                      margin: theme.cardTheme.margin,
                      child: ListTile(
                        leading: Icon(
                          status?.active.contains(location.name) ?? false
                              ? Icons.location_on
                              : Icons.location_on_outlined,
                          color: status?.active.contains(location.name) ?? false
                              ? AppColors.success
                              : AppColors.iconSecondary,
                        ),
                        title: Text(location.name),
                        subtitle: Text(
                          [
                            '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)} · ${location.radius} m',
                            for (final action in location.actions)
                              _actionLabel(l10n, action),
                          ].join('\n'),
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppColors.textTertiary),
                        ),
                        isThreeLine: location.actions.isNotEmpty,
                        trailing: IconButton(
                          tooltip: l10n.moduleWifi_removeAction,
                          icon: Icon(Icons.delete_outline, color: AppColors.danger),
                          onPressed: enabled ? () => _remove(location.name) : null,
                        ),
                        onTap: enabled ? () => _edit(location) : null,
                      ),
                    ),
                  for (final name in _invalid)
                    Card(
                      elevation: theme.cardTheme.elevation,
                      shape: theme.cardTheme.shape,
                      color: theme.cardTheme.color,
                      margin: theme.cardTheme.margin,
                      child: ListTile(
                        leading: Icon(Icons.error_outline, color: AppColors.danger),
                        title: Text(name),
                        subtitle: Text(l10n.moduleLocations_invalid),
                        trailing: IconButton(
                          tooltip: l10n.moduleWifi_removeAction,
                          icon: Icon(Icons.delete_outline, color: AppColors.danger),
                          onPressed: enabled ? () => _remove(name) : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );

    // The scaffold is always a child of this stack, with or without a hint.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_showHint)
          FeatureHintOverlay(
            steps: [
              FeatureHintStep(
                target: _addKey,
                title: l10n.moduleLocations_add,
                text: l10n.locationsHint_add,
              ),
            ],
            onDismissed: () => setState(() => _showHint = false),
          ),
      ],
    );
  }

  Widget _note(ThemeData theme, String text, Color color) => Container(
        margin: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
          ],
        ),
      );
}

/// Name, circle and actions of one location. Returns the location to write.
class _LocationEditor extends StatefulWidget {
  const _LocationEditor({
    required this.existing,
    required this.takenNames,
    required this.vehiclePosition,
  });

  final ModuleLocation? existing;
  final List<String> takenNames;
  final (double, double)? Function() vehiclePosition;

  @override
  State<_LocationEditor> createState() => _LocationEditorState();
}

class _LocationEditorState extends State<_LocationEditor> {
  late final TextEditingController _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _lat = TextEditingController(
      text: widget.existing?.latitude.toStringAsFixed(6) ?? '');
  late final TextEditingController _lon = TextEditingController(
      text: widget.existing?.longitude.toStringAsFixed(6) ?? '');
  late final TextEditingController _radius = TextEditingController(
      text: '${widget.existing?.radius ?? ModuleLocation.defaultRadius}');
  late final List<LocationAction> _actions =
      List.of(widget.existing?.actions ?? const []);
  String? _nameError, _latError, _lonError, _radiusError;

  @override
  void dispose() {
    _name.dispose();
    _lat.dispose();
    _lon.dispose();
    _radius.dispose();
    super.dispose();
  }

  void _useVehiclePosition() {
    final l10n = AppLocalizations.of(context)!;
    final position = widget.vehiclePosition();
    if (position == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(l10n.moduleLocations_noPosition),
          backgroundColor: AppColors.warning));
      return;
    }
    setState(() {
      _lat.text = position.$1.toStringAsFixed(6);
      _lon.text = position.$2.toStringAsFixed(6);
      _latError = null;
      _lonError = null;
    });
  }

  Future<void> _addAction() async {
    final action = await showDialog<LocationAction>(
      context: context,
      builder: (context) => const _ActionDialog(),
    );
    if (action == null || !mounted) return;
    setState(() => _actions.add(action));
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    // An existing name is locked and kept as stored: the module's web UI allows
    // spaces, which `configSet` quotes. Only a new name must meet the rules
    // below.
    final existing = widget.existing;
    final name = existing?.name ?? _name.text.trim();
    final lat = double.tryParse(_lat.text.trim());
    final lon = double.tryParse(_lon.text.trim());
    final radius = int.tryParse(_radius.text.trim());
    setState(() {
      // The name is a config instance key: unique, no spaces, no `?` (the
      // shell's help request).
      _nameError = existing != null
          ? null
          : name.isEmpty || name == '?' || RegExp(r'[\s:;,]').hasMatch(name)
              ? l10n.moduleLocations_nameInvalid
              : widget.takenNames.contains(name)
                  ? l10n.moduleLocations_nameTaken
                  : null;
      _latError = lat == null || lat < -90 || lat > 90
          ? l10n.moduleLocations_coordinateInvalid
          : null;
      _lonError = lon == null || lon < -180 || lon > 180
          ? l10n.moduleLocations_coordinateInvalid
          : null;
      _radiusError = radius == null || radius < 1 || radius > 100000
          ? l10n.moduleForm_outOfRange('1', '100000')
          : null;
    });
    if ([_nameError, _latError, _lonError, _radiusError].any((e) => e != null)) {
      return;
    }
    Navigator.pop(
      context,
      ModuleLocation(
        name: name,
        latitude: lat!,
        longitude: lon!,
        radius: radius!,
        actions: _actions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        // A modal sheet leaves the bottom inset to its content; without it the
        // save button sits under the navigation bar.
        padding: withBottomSystemInset(
            context, const EdgeInsets.fromLTRB(16, 0, 16, 24)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null
                  ? l10n.moduleLocations_add
                  : l10n.moduleLocations_edit(widget.existing!.name),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              enabled: widget.existing == null,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.moduleLocations_name,
                helperText: widget.existing == null ? l10n.moduleLocations_nameHelp : null,
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _lat,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    decoration: InputDecoration(
                        labelText: l10n.moduleLocations_latitude, errorText: _latError),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _lon,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    decoration: InputDecoration(
                        labelText: l10n.moduleLocations_longitude, errorText: _lonError),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _useVehiclePosition,
                icon: const Icon(Icons.my_location, size: 18),
                label: Text(l10n.moduleLocations_useVehiclePosition),
              ),
            ),
            TextField(
              controller: _radius,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.moduleLocations_radius,
                suffixText: 'm',
                errorText: _radiusError,
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.moduleLocations_actions,
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: AppColors.accentPrimary)),
            Text(l10n.moduleLocations_actionsHelp,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary)),
            for (var i = 0; i < _actions.length; i++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _actions[i].enter ? Icons.login : Icons.logout,
                  color: AppColors.iconSecondary,
                ),
                title: Text(_describe(l10n, _actions[i])),
                trailing: IconButton(
                  icon: Icon(Icons.delete_outline, color: AppColors.danger),
                  onPressed: () => setState(() => _actions.removeAt(i)),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _addAction,
                icon: const Icon(Icons.add, size: 18),
                label: Text(l10n.moduleLocations_addAction),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _submit, child: Text(l10n.common_save)),
          ],
        ),
      ),
    );
  }

  String _describe(AppLocalizations l10n, LocationAction action) {
    final when = action.enter ? l10n.moduleLocations_onEnter : l10n.moduleLocations_onLeave;
    final what = switch (action.kind) {
      LocationActionKind.homelink =>
        l10n.moduleLocations_actionHomelink(action.params.split(',').first),
      LocationActionKind.notify => l10n.moduleLocations_actionNotify(action.params),
      LocationActionKind.acc => l10n.moduleLocations_actionAcc(action.params),
    };
    return '$when: $what';
  }
}

/// One new action: when, what, and its parameter.
class _ActionDialog extends StatefulWidget {
  const _ActionDialog();

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  bool _enter = true;
  LocationActionKind _kind = LocationActionKind.notify;
  String _homelink = '1';
  final TextEditingController _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    final String params;
    switch (_kind) {
      case LocationActionKind.homelink:
        params = _homelink;
      case LocationActionKind.notify:
        final text = _text.text.trim();
        // `;` separates actions in the stored form.
        if (text.isEmpty || text.contains(';')) {
          setState(() => _error = l10n.moduleLocations_notifyTextInvalid);
          return;
        }
        params = text;
      case LocationActionKind.acc:
        params = _text.text.trim();
        if (params.isEmpty || params.contains(';')) {
          setState(() => _error = l10n.moduleLocations_notifyTextInvalid);
          return;
        }
    }
    Navigator.pop(context, LocationAction(enter: _enter, kind: _kind, params: params));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.moduleLocations_addAction),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                    value: true,
                    label: Text(l10n.moduleLocations_onEnter),
                    icon: const Icon(Icons.login)),
                ButtonSegment(
                    value: false,
                    label: Text(l10n.moduleLocations_onLeave),
                    icon: const Icon(Icons.logout)),
              ],
              selected: {_enter},
              onSelectionChanged: (s) => setState(() {
                _enter = s.first;
                // ACC is only defined on entering.
                if (!_enter && _kind == LocationActionKind.acc) {
                  _kind = LocationActionKind.notify;
                }
              }),
            ),
            const SizedBox(height: 12),
            RadioGroup<LocationActionKind>(
              groupValue: _kind,
              onChanged: (v) => setState(() => _kind = v ?? _kind),
              child: Column(
                children: [
                  RadioListTile<LocationActionKind>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: LocationActionKind.notify,
                    title: Text(l10n.moduleLocations_kindNotify),
                  ),
                  RadioListTile<LocationActionKind>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: LocationActionKind.homelink,
                    title: Text(l10n.moduleLocations_kindHomelink),
                  ),
                ],
              ),
            ),
            if (_kind == LocationActionKind.homelink)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _homelink,
                decoration: InputDecoration(
                    labelText: l10n.moduleLocations_homelinkButton, isDense: true),
                items: const [
                  DropdownMenuItem(value: '1', child: Text('1')),
                  DropdownMenuItem(value: '2', child: Text('2')),
                  DropdownMenuItem(value: '3', child: Text('3')),
                ],
                onChanged: (v) => setState(() => _homelink = v ?? '1'),
              )
            else
              TextField(
                controller: _text,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.moduleLocations_notifyText,
                  errorText: _error,
                ),
                onSubmitted: (_) => _submit(),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.common_cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.moduleLocations_addAction)),
      ],
    );
  }
}
