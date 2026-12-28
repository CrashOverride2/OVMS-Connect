import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/services/app_restart.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/presentation/widgets/restart_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/utils/vehicle_map_icons.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/presentation/screens/server_vehicles_screen.dart';
import 'package:ovms_connect/presentation/widgets/color_picker_tile.dart';
import 'package:ovms_connect/presentation/widgets/direct_connection_sheet.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_render_image.dart';
import 'package:ovms_connect/core/services/v2/ovms_v2_connection.dart';

class VehicleManagementScreen extends StatefulWidget {
  static const accountSection = 'account';
  static const addVehicleSection = 'add_vehicle';
  static const savedVehiclesSection = 'saved_vehicles';

  final String? initialSection;

  /// Set after a setup-time restore: the bottom button restarts the app instead
  /// of going home, which a restored configuration needs to be fully in force
  /// ([AppRestart]).
  final bool restartOnFinish;

  const VehicleManagementScreen({
    super.key,
    this.initialSection,
    this.restartOnFinish = false,
  });

  @override
  State<VehicleManagementScreen> createState() =>
      _VehicleManagementScreenState();
}

class _VehicleManagementScreenState extends State<VehicleManagementScreen> {
  final _addVehicleFormKey = GlobalKey<FormState>();
  final _newVehicleIdController = TextEditingController();
  final GlobalKey _scrollViewKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    VehicleManagementScreen.accountSection: GlobalKey(),
    VehicleManagementScreen.addVehicleSection: GlobalKey(),
    VehicleManagementScreen.savedVehiclesSection: GlobalKey(),
  };

  // V2 authenticates a vehicle, not an account, so adding one collects its
  // credentials. The server fields are folded: most vehicles are on the
  // configured server.
  final _newVehiclePasswordController = TextEditingController();
  final _newVehicleHostController = TextEditingController();
  final _newVehiclePortController = TextEditingController();
  bool _newVehicleUseTls = false;
  bool _newVehicleOwnServer = false;

  bool _isAddingVehicle = false;
  bool _isDiscovering = false;
  String? _highlightedSection;
  bool _initialFocusApplied = false;

  /// Whether the one-off hint is up (tap and long press on a row, direct-link
  /// button). Decided on open, and only with a row to point at.
  bool _showHint = false;
  final GlobalKey _firstRowKey = GlobalKey();
  final GlobalKey _firstRowDirectConnectKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _maybeShowHint();
    // The layout follows the server type, which can change while the screen is
    // open. Listen to `kind`, not `isPyovms`: a switch from a plain broker to V2
    // leaves the latter false, so its notifier never fires.
    ServerProfile.kind.addListener(_onServerProfileChanged);
    _scheduleInitialSectionFocus();
  }

  void _tryFocusInitialSection() {
    final target = widget.initialSection;
    if (_initialFocusApplied || target == null) return;

    final key = _sectionKeys[target];
    final targetContext = key?.currentContext;
    if (targetContext == null) return;

    _focusSection(target);
  }

  /// Marked as seen when shown, not when dismissed. Not shown when the screen
  /// was opened onto another section, which must not be scrolled away, or while
  /// there is no vehicle; it then waits for a later open.
  Future<void> _maybeShowHint() async {
    final section = widget.initialSection;
    if (section != null &&
        section != VehicleManagementScreen.savedVehiclesSection) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.vehicleManagement)) return;
    if (context.read<OvmsDataProvider>().savedVehicles.isEmpty) return;
    // The rows sit under other cards: scroll the section into view before the
    // spotlight is cut around a row.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final sectionContext =
        _sectionKeys[VehicleManagementScreen.savedVehiclesSection]?.currentContext;
    if (sectionContext != null && sectionContext.mounted) {
      await _scrollToSection(sectionContext);
    }
    if (!mounted) return;
    setState(() => _showHint = true);
    await FeatureHintStore.markSeen(prefs, FeatureHint.vehicleManagement);
  }

  List<FeatureHintStep> _hintSteps(AppLocalizations l10n) => [
        FeatureHintStep(
          target: _firstRowKey,
          title: l10n.vehicleManagement_savedVehicles,
          text: l10n.vehicleManagementHint_row,
        ),
        FeatureHintStep(
          target: _firstRowDirectConnectKey,
          title: l10n.directConnection_menuItem,
          text: l10n.vehicleManagementHint_directConnect,
        ),
      ];

  Future<void> _focusSection(String sectionId) async {
    final key = _sectionKeys[sectionId];
    final targetContext = key?.currentContext;
    if (targetContext == null) return;

    if (mounted) {
      setState(() => _highlightedSection = sectionId);
    }

    await _scrollToSection(targetContext);
    _initialFocusApplied = true;

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _highlightedSection == sectionId) {
        setState(() => _highlightedSection = null);
      }
    });
  }

  Future<void> _scrollToSection(BuildContext targetContext) async {
    if (!_scrollController.hasClients) return;
    final renderObject = targetContext.findRenderObject();
    if (renderObject == null) return;
    final viewport = RenderAbstractViewport.of(renderObject);

    final targetOffset = viewport.getOffsetToReveal(renderObject, 0.12).offset;
    final clampedOffset = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    await _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _scheduleInitialSectionFocus() {
    for (final delay in const [
      Duration(milliseconds: 0),
      Duration(milliseconds: 120),
      Duration(milliseconds: 320),
      Duration(milliseconds: 650),
      Duration(milliseconds: 1000),
      Duration(milliseconds: 1400),
    ]) {
      Future.delayed(delay, () {
        if (!mounted || _initialFocusApplied) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryFocusInitialSection();
        });
      });
    }
  }

  Widget _wrapSection({
    required String sectionId,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    final highlighted = _highlightedSection == sectionId;
    return AnimatedContainer(
      key: _sectionKeys[sectionId],
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: highlighted
            ? theme.colorScheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: highlighted
            ? Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.45),
                width: 1.3,
              )
            : null,
      ),
      child: child,
    );
  }

  void _onServerProfileChanged() {
    if (mounted) setState(() {});
  }

  /// The "this car is on a different server" fold, shared by the add form and
  /// the edit dialog. Folded because it is rare; an unset host means the
  /// configured server.
  Widget _buildV2ServerFold({
    required AppLocalizations l10n,
    required bool expanded,
    required ValueChanged<bool> onExpanded,
    required TextEditingController hostController,
    required TextEditingController portController,
    required bool useTls,
    required ValueChanged<bool> onTls,
  }) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        // ExpansionTile reads initiallyExpanded only on its first build, so the
        // key changes with it.
        key: ValueKey<bool>(expanded),
        initiallyExpanded: expanded,
        onExpansionChanged: onExpanded,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        title: Text(
          l10n.vehicleManagement_v2OwnServer,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        children: [
          TextFormField(
            controller: hostController,
            decoration: InputDecoration(
              labelText: l10n.serverSettings_customServerLabel,
              hintText: l10n.vehicleManagement_v2OwnServerHint,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: portController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.serverSettings_portLabel,
                    hintText:
                        useTls ? '$kV2DefaultTlsPort' : '$kV2DefaultPort',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.vehicleManagement_v2UseTls,
                      style: Theme.of(context).textTheme.bodySmall),
                  value: useTls,
                  // TLS has its own V2 port, so 6867 must move with the switch. An empty
                  // field means "the default" and is left alone; its hint already moves.
                  onChanged: (v) {
                    final current = portController.text.trim();
                    if (current ==
                        (v ? '$kV2DefaultPort' : '$kV2DefaultTlsPort')) {
                      portController.text =
                          v ? '$kV2DefaultTlsPort' : '$kV2DefaultPort';
                    }
                    onTls(v);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String? _emptyToNull(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _handleAddNewVehicle() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_addVehicleFormKey.currentState!.validate()) return;
    _addVehicleFormKey.currentState!.save();
    final newId = _newVehicleIdController.text.trim();
    if (newId.isEmpty) return;

    setState(() => _isAddingVehicle = true);
    final ovmsProvider = context.read<OvmsDataProvider>();
    final isPyOVMS = ServerProfile.isPyovms.value;
    final isV2 = ServerProfile.isV2.value;

    // On V2 the topic path is synthetic (`ovms/v2/<id>/`), and the credential is
    // the vehicle's own.
    String? newCustomTopicPath;
    if (!isPyOVMS && !isV2) {
      final mqttUsername =
          (await SharedPreferences.getInstance()).getString('mqtt_username') ??
              '';
      newCustomTopicPath =
          'ovms/${mqttUsername.isNotEmpty ? mqttUsername : "<MQTT_USER>"}/$newId';
    }

    String guessedModelKey = guessModelKeyFromId(newId);
    String? defaultColorKey;
    if (availableVehicleVisuals.containsKey(guessedModelKey) &&
        availableVehicleVisuals[guessedModelKey]!.colors.isNotEmpty) {
      defaultColorKey = availableVehicleVisuals[guessedModelKey]!.colors.first;
    }

    if (isV2) {
      await SecureCredentialStore.writeV2Password(
          newId, _newVehiclePasswordController.text);
    }

    bool success = await ovmsProvider.addNewVehicleToList(
      newId,
      modelKey: guessedModelKey,
      colorKey: defaultColorKey,
      makeActive: ovmsProvider.activeVehicle == null,
      customTopicPath: newCustomTopicPath,
    );

    if (success && isV2 && _newVehicleOwnServer) {
      final added = ovmsProvider.savedVehicles
          .firstWhere((v) => v.id == newId, orElse: () => Vehicle(id: newId));
      added.v2Host = _newVehicleHostController.text.trim();
      added.v2Port = int.tryParse(_newVehiclePortController.text.trim());
      added.v2UseTls = _newVehicleUseTls;
      await ovmsProvider.updateVehicleDetails(added);
    }

    if (mounted) {
      setState(() => _isAddingVehicle = false);
      if (success) {
        _newVehicleIdController.clear();
        _newVehiclePasswordController.clear();
        _newVehicleHostController.clear();
        _newVehiclePortController.clear();
        setState(() {
          _newVehicleOwnServer = false;
          _newVehicleUseTls = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(l10n.vehicleManagement_addSuccess),
              backgroundColor: AppColors.success),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(l10n.vehicleManagement_addError(newId)),
              backgroundColor: AppColors.danger),
        );
      }
    }
  }

  /// Lists a PyOVMS account's vehicles, or scans a plain broker for them. Both
  /// need the server, which the direct link does not reach.
  Widget _buildDiscoveryButton(
      AppLocalizations l10n, OvmsDataProvider provider) {
    final isPyOVMS = ServerProfile.isPyovms.value;
    final label = isPyOVMS
        ? l10n.vehicleManagement_serverVehicles
        : l10n.vehicleManagement_rescan;
    return Tooltip(
      message:
          provider.isDirectMode ? l10n.directConnection_unavailableHint : label,
      child: ElevatedButton.icon(
        icon: _isDiscovering
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(isPyOVMS ? Icons.dns_outlined : Icons.radar_outlined,
                size: 18),
        label: FittedBox(child: Text(label)),
        onPressed: (_isDiscovering ||
                provider.isDiscoveringVehicles ||
                provider.isDirectMode)
            ? null
            : _handleDiscovery,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
    );
  }

  Future<void> _handleDiscovery() async {
    final l10n = AppLocalizations.of(context)!;
    final ovmsProvider = context.read<OvmsDataProvider>();

    // A PyOVMS server lists the account's vehicles, offline ones included.
    // Discovery is for plain brokers, which have no such list.
    if (ServerProfile.isPyovms.value) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ServerVehiclesScreen()),
      );
      return;
    }

    if (ovmsProvider.connectionStatus != OvmsMqttState.connected) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(l10n.homeScreen_snackbar_notConnected),
              backgroundColor: AppColors.warning),
        );
      }
      return;
    }

    setState(() => _isDiscovering = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(l10n.vehicleManagement_discovering),
          backgroundColor: AppColors.info),
    );

    try {
      final discoveredVehicleIds = await ovmsProvider.discoverVehicles();

      final existingVehicleIds =
          ovmsProvider.savedVehicles.map((v) => v.id).toSet();
      final newVehicleIds = discoveredVehicleIds
          .where((id) => !existingVehicleIds.contains(id))
          .toSet();

      if (newVehicleIds.isNotEmpty) {
        bool shouldMakeFirstActive = ovmsProvider.activeVehicle == null;
        int i = 0;
        for (var id in newVehicleIds) {
          String guessedModelKey = guessModelKeyFromId(id);
          String? defaultColorKey;
          if (availableVehicleVisuals.containsKey(guessedModelKey) &&
              availableVehicleVisuals[guessedModelKey]!.colors.isNotEmpty) {
            defaultColorKey =
                availableVehicleVisuals[guessedModelKey]!.colors.first;
          }
          await ovmsProvider.addNewVehicleToList(id,
              modelKey: guessedModelKey,
              colorKey: defaultColorKey,
              makeActive: shouldMakeFirstActive && i == 0);
          i++;
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(l10n
                    .vehicleManagement_discoverSuccess(newVehicleIds.length)),
                backgroundColor: AppColors.success),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(l10n.vehicleManagement_discoverNoneFound),
                backgroundColor: AppColors.textTertiary),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(l10n.vehicleManagement_discoverError(e.toString())),
              backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDiscovering = false);
      }
    }
  }

  Future<void> _showEditVehicleDialog(Vehicle vehicle, bool isPyOVMS) async {
    final isV2 = ServerProfile.isV2.value;
    // Read before the dialog is built: a field filled in a frame later would
    // look empty and could be saved back empty.
    final storedPassword =
        isV2 ? await SecureCredentialStore.readV2Password(vehicle.id) : null;
    // The editor's own one-off hint: a long press on a map icon picks its color.
    // Marked as seen at once, so a killed app does not show it again.
    final prefs = await SharedPreferences.getInstance();
    bool showIconColorHint =
        !FeatureHintStore.wasSeen(prefs, FeatureHint.vehicleIconColor);
    if (showIconColorHint) {
      await FeatureHintStore.markSeen(prefs, FeatureHint.vehicleIconColor);
    }
    final iconGridKey = GlobalKey();
    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;
    final ovmsProvider = context.read<OvmsDataProvider>();
    final friendlyNameController =
        TextEditingController(text: vehicle.friendlyName ?? vehicle.id);
    final customTopicController =
        TextEditingController(text: vehicle.customTopicPath ?? '');
    final v2PasswordController =
        TextEditingController(text: storedPassword ?? '');
    final v2HostController = TextEditingController(text: vehicle.v2Host ?? '');
    final v2PortController =
        TextEditingController(text: vehicle.v2Port?.toString() ?? '');
    bool v2UseTls = vehicle.v2UseTls ?? false;
    bool v2OwnServer = vehicle.hasV2ServerOverride;
    String? selectedModelKey = vehicle.modelKey ?? 'defaults';
    String? selectedColorKey = vehicle.colorKey;
    String? selectedMapIconCodepoint = vehicle.mapIconCodepoint;
    String? selectedMapIconColor = vehicle.mapIconColor;

    if (!availableVehicleVisuals.containsKey(selectedModelKey)) {
      selectedModelKey = 'defaults';
    }

    List<String> availableColorsForCurrentModel =
        availableVehicleVisuals[selectedModelKey]!.colors;
    if (selectedColorKey == null ||
        !availableColorsForCurrentModel.contains(selectedColorKey)) {
      selectedColorKey = availableColorsForCurrentModel.first;
    }

    final formKey = GlobalKey<FormState>();
    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          List<String> availableColorsForDialog =
              availableVehicleVisuals[selectedModelKey!]!.colors;
          if (!availableColorsForDialog.contains(selectedColorKey)) {
            selectedColorKey = availableColorsForDialog.first;
          }

          String? previewImagePath = Vehicle(
            id: vehicle.id,
            modelKey: selectedModelKey,
            colorKey: selectedColorKey,
            customSideImagePath: selectedModelKey == 'custom'
                ? vehicle.customSideImagePath
                : null,
          ).getSideImagePath();
          final isCustomPreviewImage = previewImagePath != null &&
              (vehicle.customSideImagePath == previewImagePath);

          final dialog = AlertDialog(
            title: Text(l10n.vehicleManagement_editTitle(vehicle.displayName)),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  TextFormField(
                    controller: friendlyNameController,
                    decoration: InputDecoration(
                        labelText: l10n.vehicleManagement_friendlyName),
                  ),
                  const SizedBox(height: 16),
                  // V2 has no topic namespace to name; it needs the vehicle's own
                  // credential instead.
                  if (isV2) ...[
                    TextFormField(
                      controller: v2PasswordController,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: l10n.serverSettings_v2PasswordLabel,
                      ),
                    ),
                    _buildV2ServerFold(
                      l10n: l10n,
                      expanded: v2OwnServer,
                      onExpanded: (v) => setDialogState(() => v2OwnServer = v),
                      hostController: v2HostController,
                      portController: v2PortController,
                      useTls: v2UseTls,
                      onTls: (v) => setDialogState(() => v2UseTls = v),
                    ),
                    const SizedBox(height: 16),
                  ] else if (!isPyOVMS) ...[
                    TextFormField(
                      controller: customTopicController,
                      decoration: InputDecoration(
                        labelText: l10n.vehicleManagement_customTopic,
                        hintText: l10n.vehicleManagement_customTopicHint,
                      ),
                      // Empty means the default path, which is built from the user name, so
                      // it is only invalid without one.
                      validator: (v) => (v == null || v.trim().isEmpty) &&
                              ovmsProvider.ovmsUsername.isEmpty
                          ? l10n.vehicleManagement_customTopicValidator
                          : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text(l10n.vehicleManagement_visuals,
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    // The ellipsis below needs the bounded width isExpanded gives the item.
                    isExpanded: true,
                    decoration: InputDecoration(
                        labelText: l10n.vehicleManagement_model),
                    initialValue: selectedModelKey,
                    items: availableVehicleVisuals.keys.map((key) {
                      return DropdownMenuItem<String>(
                        value: key,
                        child: Text(getVehicleModelDisplayName(l10n, key),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (String? newValue) {
                      setDialogState(() {
                        selectedModelKey = newValue;
                        selectedColorKey =
                            availableVehicleVisuals[selectedModelKey!]!
                                .colors
                                .first;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  if (selectedModelKey != null &&
                      availableVehicleVisuals[selectedModelKey!]!
                              .colors
                              .length >
                          1 &&
                      selectedModelKey != 'defaults' &&
                      selectedModelKey != 'custom')
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: InputDecoration(
                          labelText: l10n.vehicleManagement_color),
                      initialValue: selectedColorKey,
                      items: availableColorsForDialog
                          .map((color) => DropdownMenuItem<String>(
                              value: color,
                              child: Text(
                                  color.replaceAll('_', ' ').capitalize(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (String? newValue) {
                        setDialogState(() {
                          selectedColorKey = newValue;
                        });
                      },
                    )
                  else if (selectedModelKey == 'defaults' ||
                      selectedModelKey == 'custom')
                    Container()
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Text(
                          "${l10n.vehicleManagement_color}: ${availableColorsForDialog.first.capitalize()}",
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                  const SizedBox(height: 16),
                  Text("${l10n.vehicleManagement_preview}:",
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(color: AppColors.textPrimary)),
                  const SizedBox(height: 8),
                  Container(
                    height: 120,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      border: Border.all(
                          color:
                              AppColors.textTertiary.withValues(alpha: 0.4)),
                      borderRadius: BorderRadius.circular(8),
                      color: AppColors.surfaceBase.withValues(alpha: 0.7),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: previewImagePath != null
                          ? (isCustomPreviewImage
                              // The warmer's bounded cache entry; avoids a
                              // second full-size decode for a 120-px box.
                              ? Image(
                                  image: vehicleRenderImage(previewImagePath),
                                  fit: BoxFit.contain,
                                  errorBuilder: (ctx, err, st) => Center(
                                      child: Icon(Icons.no_photography_outlined,
                                          size: 40,
                                          color: AppColors.textTertiary)),
                                )
                              : Image.asset(
                                  previewImagePath,
                                  fit: BoxFit.contain,
                                  errorBuilder: (ctx, err, st) => Center(
                                      child: Icon(Icons.no_photography_outlined,
                                          size: 40,
                                          color: AppColors.textTertiary)),
                                ))
                          : Center(
                              child: Icon(Icons.no_photography_outlined,
                                  size: 40, color: AppColors.textTertiary)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.map_mapIcon,
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    key: iconGridKey,
                    spacing: 8,
                    runSpacing: 8,
                    children: vehicleMapIcons.map((icon) {
                      final cpStr = vehicleMapIconToHex(icon);
                      final isSelected = selectedMapIconCodepoint == cpStr;
                      // The selected tile shows the marker as the map draws it: in the
                      // picked color, or the accent when the map theme decides.
                      final tint =
                          vehicleMapIconColorFromHex(selectedMapIconColor) ??
                              AppColors.accentSecondary;
                      return Semantics(
                        button: true,
                        selected: isSelected,
                        label: l10n.a11y_selectIcon,
                        onLongPressHint: l10n.a11y_pickIconColor,
                        child: GestureDetector(
                          onTap: () => setDialogState(
                              () => selectedMapIconCodepoint = cpStr),
                          // A long press also selects the icon: the color belongs
                          // to the vehicle, not to one glyph.
                          onLongPress: () async {
                            setDialogState(
                                () => selectedMapIconCodepoint = cpStr);
                            final result = await showColorPickerDialog(
                              context,
                              initialColor: tint,
                              defaultLabel: l10n.colorPicker_useDefault,
                            );
                            if (result == null || !context.mounted) return;
                            setDialogState(() {
                              final picked = result.color;
                              selectedMapIconColor = picked == null
                                  ? null
                                  : vehicleMapIconColorToHex(picked);
                            });
                          },
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? tint.withValues(alpha: 0.2)
                                  : AppColors.surfaceBase.withValues(alpha: 0.5),
                              border: Border.all(
                                color: isSelected
                                    ? tint
                                    : AppColors.textTertiary
                                        .withValues(alpha: 0.3),
                                width: isSelected ? 2 : 1,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              icon,
                              size: 24,
                              color: isSelected ? tint : AppColors.textTertiary,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.vehicleManagement_mapIconColorHint,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            ),
            actions: <Widget>[
              TextButton(
                  child: Text(l10n.serverSettings_cancel),
                  onPressed: () => Navigator.of(context).pop()),
              ElevatedButton(
                child: Text(l10n.vehicleManagement_save),
                onPressed: () async {
                  if (formKey.currentState?.validate() == false) return;
                  final navigator = Navigator.of(context);
                  final currentVehicleState = ovmsProvider.savedVehicles
                      .firstWhere((v) => v.id == vehicle.id,
                          orElse: () => vehicle);

                  if (isV2) {
                    await SecureCredentialStore.writeV2Password(
                        vehicle.id, v2PasswordController.text);
                  }

                  final updatedVehicle = Vehicle(
                    id: vehicle.id,
                    friendlyName: friendlyNameController.text.trim().isNotEmpty
                        ? friendlyNameController.text.trim()
                        : null,
                    modelKey: selectedModelKey,
                    colorKey: (selectedModelKey == 'defaults' ||
                            selectedModelKey == 'custom')
                        ? 'default'
                        : selectedColorKey,
                    customTopicPath: isPyOVMS
                        ? vehicle.customTopicPath
                        : _emptyToNull(customTopicController.text),
                    customLayoutConfig: currentVehicleState.customLayoutConfig,
                    customSideImagePath:
                        currentVehicleState.customSideImagePath,
                    customTopImagePath: currentVehicleState.customTopImagePath,
                    mapIconCodepoint: selectedMapIconCodepoint,
                    mapIconColor: selectedMapIconColor,
                    // Edited under Dashboard fields, not here.
                    statusCard: currentVehicleState.statusCard,
                    dashboardFields: currentVehicleState.dashboardFields,
                    // Edited in the WiFi sheet (WiFi icon on the vehicle row); carried over
                    // unchanged.
                    wifiApSsid: currentVehicleState.wifiApSsid,
                    wifiApPassword: currentVehicleState.wifiApPassword,
                    moduleApiKey: currentVehicleState.moduleApiKey,
                    directHost: currentVehicleState.directHost,
                    homeNetworkHost: currentVehicleState.homeNetworkHost,
                    // Clearing the fold clears the override, which puts the vehicle back on
                    // the configured server.
                    v2Host: isV2 && v2OwnServer
                        ? _emptyToNull(v2HostController.text)
                        : (isV2 ? null : currentVehicleState.v2Host),
                    v2Port: isV2 && v2OwnServer
                        ? int.tryParse(v2PortController.text.trim())
                        : (isV2 ? null : currentVehicleState.v2Port),
                    v2UseTls: isV2 && v2OwnServer
                        ? v2UseTls
                        : (isV2 ? null : currentVehicleState.v2UseTls),
                  );
                  await ovmsProvider.updateVehicleDetails(updatedVehicle);
                  // An open V2 connection keeps the password and server it was given, and
                  // stops trying after a few refusals, so changed ones need a reconnect.
                  final loginChanged = isV2 &&
                      (v2PasswordController.text != (storedPassword ?? '') ||
                          updatedVehicle.v2Host != currentVehicleState.v2Host ||
                          updatedVehicle.v2Port != currentVehicleState.v2Port ||
                          updatedVehicle.v2UseTls !=
                              currentVehicleState.v2UseTls);
                  if (loginChanged &&
                      !ovmsProvider.isDirectMode &&
                      ovmsProvider.activeVehicle?.id == vehicle.id) {
                    unawaited(ovmsProvider.connectFromSavedSettings());
                  }
                  navigator.pop();
                },
              ),
            ],
          );

          // The dialog is a route above the screen's overlay, so its hint is
          // stacked inside the route. The dialog is always a child of this stack,
          // so its fields keep their text when the hint goes.
          return Stack(
            fit: StackFit.expand,
            children: [
              dialog,
              if (showIconColorHint)
                FeatureHintOverlay(
                  steps: [
                    FeatureHintStep(
                      target: iconGridKey,
                      title: l10n.map_mapIcon,
                      text: l10n.vehicleManagementHint_iconColor,
                    ),
                  ],
                  onDismissed: () =>
                      setDialogState(() => showIconColorHint = false),
                ),
            ],
          );
        });
      },
    ).whenComplete(() {
      // Dialog-scoped, so the state's `dispose` never sees them.
      friendlyNameController.dispose();
      customTopicController.dispose();
      v2PasswordController.dispose();
      v2HostController.dispose();
      v2PortController.dispose();
    });
  }

  Future<void> _handleDeleteVehicle(Vehicle vehicle) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(l10n.vehicleManagement_deleteConfirmTitle),
        content: Text(
            l10n.vehicleManagement_deleteConfirmMessage(vehicle.displayName)),
        actions: <Widget>[
          TextButton(
              child: Text(l10n.serverSettings_cancel),
              onPressed: () => Navigator.of(context).pop(false)),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(l10n.vehicleManagement_delete),
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );

    if (!mounted) return;

    if (confirmed == true) {
      await context.read<OvmsDataProvider>().deleteVehicle(vehicle);
    }
  }

  @override
  void dispose() {
    ServerProfile.kind.removeListener(_onServerProfileChanged);
    _newVehicleIdController.dispose();
    _newVehiclePasswordController.dispose();
    _newVehicleHostController.dispose();
    _newVehiclePortController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialFocusApplied && widget.initialSection != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tryFocusInitialSection();
      });
    }
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isPyOVMS = ServerProfile.isPyovms.value;
    final isV2 = ServerProfile.isV2.value;

    final scaffold = Scaffold(
        appBar: AppBar(
            title: Text(l10n.vehicleManagement_title,
                style: theme.appBarTheme.titleTextStyle)),
        // Watches only the vehicle list and the discovery flag, not every MQTT
        // message.
        body: Builder(
          builder: (context) {
            final provider = context.watchVehicleChrome();
            context.select<OvmsDataProvider, bool>(
                (p) => p.isDiscoveringVehicles);
            final savedVehicles = provider.savedVehicles;
            final activeVehicle = provider.activeVehicle;
            final bool hasVehicles = savedVehicles.isNotEmpty;

            return SingleChildScrollView(
              key: _scrollViewKey,
              controller: _scrollController,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (isPyOVMS)
                      _wrapSection(
                        sectionId: VehicleManagementScreen.accountSection,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.vehicleManagement_turboservAccount,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                _buildDiscoveryButton(l10n, provider),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (isPyOVMS) const SizedBox(height: 12),
                    if (!isPyOVMS)
                      _wrapSection(
                        sectionId: VehicleManagementScreen.addVehicleSection,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Form(
                              key: _addVehicleFormKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _newVehicleIdController,
                                          decoration: InputDecoration(
                                            labelText: l10n
                                                .vehicleManagement_newVehicleId,
                                            hintText: l10n
                                                .vehicleManagement_newVehicleIdHint,
                                          ),
                                          validator: (value) => value == null ||
                                                  value.trim().isEmpty
                                              ? l10n
                                                  .vehicleManagement_newVehicleIdValidator
                                              : null,
                                          textInputAction: isV2
                                              ? TextInputAction.next
                                              : TextInputAction.done,
                                          onFieldSubmitted: isV2
                                              ? null
                                              : (_) => _handleAddNewVehicle(),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _isAddingVehicle
                                          ? const SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : ElevatedButton(
                                              onPressed: _handleAddNewVehicle,
                                              child: Text(
                                                  l10n.vehicleManagement_add),
                                            ),
                                    ],
                                  ),
                                  // A V2 connection covers a single vehicle: nothing
                                  // to scan.
                                  if (!isV2) ...[
                                    const SizedBox(height: 12),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child:
                                          _buildDiscoveryButton(l10n, provider),
                                    ),
                                  ],
                                  // V2 authenticates the vehicle: without its server
                                  // password it can be selected but never connects.
                                  if (isV2) ...[
                                    TextFormField(
                                      controller:
                                          _newVehiclePasswordController,
                                      obscureText: true,
                                      decoration: InputDecoration(
                                        labelText:
                                            l10n.serverSettings_v2PasswordLabel,
                                      ),
                                      validator: (value) =>
                                          value == null || value.isEmpty
                                              ? l10n
                                                  .vehicleManagement_v2PasswordRequired
                                              : null,
                                      textInputAction: TextInputAction.done,
                                      onFieldSubmitted: (_) =>
                                          _handleAddNewVehicle(),
                                    ),
                                    _buildV2ServerFold(
                                      l10n: l10n,
                                      expanded: _newVehicleOwnServer,
                                      onExpanded: (v) => setState(
                                          () => _newVehicleOwnServer = v),
                                      hostController: _newVehicleHostController,
                                      portController: _newVehiclePortController,
                                      useTls: _newVehicleUseTls,
                                      onTls: (v) =>
                                          setState(() => _newVehicleUseTls = v),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    _wrapSection(
                      sectionId: VehicleManagementScreen.savedVehiclesSection,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.vehicleManagement_savedVehicles,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              if (hasVehicles)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: AppColors.info
                                        .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    l10n.vehicleManagement_tip,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              if (savedVehicles.isEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8.0),
                                  child: Text(
                                    l10n.vehicleManagement_noVehicles,
                                    style: TextStyle(
                                      color: AppColors.textTertiary,
                                    ),
                                  ),
                                )
                              else
                                ListView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: savedVehicles.length,
                                  itemBuilder: (context, index) {
                                    final vehicle = savedVehicles[index];
                                    final isActive =
                                        activeVehicle?.id == vehicle.id;
                                    final imagePath =
                                        vehicle.getSideImagePath();
                                    final isCustomImage =
                                        vehicle.modelKey == 'custom' &&
                                            (vehicle.customSideImagePath
                                                    ?.isNotEmpty ??
                                                false);
                                    return ListTile(
                                      key: index == 0 ? _firstRowKey : null,
                                      dense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 0,
                                        vertical: 4,
                                      ),
                                      leading: SizedBox(
                                        width: 56,
                                        height: 42,
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          child: imagePath != null
                                              ? (isCustomImage
                                                  ? Image.file(
                                                      File(imagePath),
                                                      fit: BoxFit.contain,
                                                      // Bounded decode for a 56x42 list thumbnail.
                                                      cacheWidth: 224,
                                                      errorBuilder:
                                                          (_, __, ___) =>
                                                              Icon(
                                                        Icons
                                                            .directions_car_filled_outlined,
                                                        size: 30,
                                                        color: AppColors.textTertiary,
                                                      ),
                                                    )
                                                  : Image.asset(
                                                      imagePath,
                                                      fit: BoxFit.contain,
                                                      cacheWidth: 224,
                                                      errorBuilder:
                                                          (_, __, ___) =>
                                                              Icon(
                                                        Icons
                                                            .directions_car_filled_outlined,
                                                        size: 30,
                                                        color: AppColors.textTertiary,
                                                      ),
                                                    ))
                                              : Icon(
                                                  Icons
                                                      .directions_car_filled_outlined,
                                                  size: 30,
                                                  color:
                                                      AppColors.textTertiary,
                                                ),
                                        ),
                                      ),
                                      title: Text(
                                        vehicle.displayName,
                                        style: TextStyle(
                                          color: isActive
                                              ? AppColors.accentPrimary
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                      subtitle: Text(
                                        vehicle.id,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textTertiary,
                                        ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            key: index == 0
                                                ? _firstRowDirectConnectKey
                                                : null,
                                            icon: Icon(
                                              Icons.wifi,
                                              size: 20,
                                              // Accent while the link is up, info with
                                              // access data stored (as on the connection
                                              // line's WiFi button), grey with none.
                                              color: provider.isDirectMode &&
                                                      isActive
                                                  ? AppColors.accentPrimary
                                                  : vehicle
                                                          .hasDirectConnectionConfig
                                                      ? AppColors.info
                                                      : AppColors.textTertiary,
                                            ),
                                            tooltip: l10n
                                                .directConnection_menuItem,
                                            onPressed: () =>
                                                showDirectConnectionSheet(
                                                    context, vehicle,
                                                    settings: true),
                                          ),
                                          IconButton(
                                            icon: Icon(
                                              Icons.delete_outline,
                                              size: 20,
                                              color: AppColors.danger
                                                  .withValues(
                                                alpha: 0.7,
                                              ),
                                            ),
                                            tooltip:
                                                "${l10n.vehicleManagement_delete} ${vehicle.displayName}",
                                            onPressed: () =>
                                                _handleDeleteVehicle(vehicle),
                                          ),
                                        ],
                                      ),
                                      onTap: isActive
                                          ? null
                                          : () => provider
                                              .setActiveVehicle(vehicle),
                                      onLongPress: () => _showEditVehicleDialog(
                                          vehicle, isPyOVMS),
                                      selected: isActive,
                                      selectedTileColor: AppColors.accentPrimary
                                          .withValues(alpha: 0.08),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    );
                                  },
                                ),
                              if (activeVehicle != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8.0),
                                  child: Text(
                                    l10n.vehicleManagement_active(
                                      activeVehicle.displayName,
                                    ),
                                    style: TextStyle(
                                      fontStyle: FontStyle.italic,
                                      color: AppColors.accentPrimary,
                                    ),
                                  ),
                                )
                              else if (savedVehicles.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8.0),
                                  child: Text(
                                    l10n.vehicleManagement_noActive,
                                    style: TextStyle(
                                      fontStyle: FontStyle.italic,
                                      color: AppColors.warning,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (widget.restartOnFinish) ...[
                      const SizedBox(height: 24),
                      Center(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.restart_alt),
                          label: Text(AppRestart.supportsRelaunch
                              ? l10n.restart_action
                              : l10n.restart_actionIos),
                          style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 12),
                              backgroundColor: AppColors.success),
                          onPressed: () => restartAppWithNotice(context),
                        ),
                      ),
                    ] else if (hasVehicles) ...[
                      const SizedBox(height: 24),
                      Center(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.home_work_outlined),
                          label: Text(l10n.vehicleManagement_goToHome),
                          style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 12),
                              backgroundColor: AppColors.success),
                          onPressed: () {
                            Navigator.pushNamedAndRemoveUntil(
                                context, '/home', (route) => false);
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 280),
                  ],
                ),
              ),
            );
          },
        ));

    // The scaffold is always a child of this stack, hint or no hint: moving it
    // would rebuild the form and drop what is typed in it.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_showHint)
          FeatureHintOverlay(
            steps: _hintSteps(l10n),
            onDismissed: () => setState(() => _showHint = false),
          ),
      ],
    );
  }
}

extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1).toLowerCase()}";
  }
}
