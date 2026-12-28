import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/models/custom_command.dart';
import 'package:ovms_connect/presentation/widgets/pin_entry_dialog.dart';
import 'package:ovms_connect/presentation/widgets/dashboard_config_dialogs.dart';
import 'package:ovms_connect/presentation/widgets/color_picker_tile.dart';
import 'package:ovms_connect/presentation/widgets/icon_picker_dialog.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/command_feedback.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/services/shortcuts_manager_service.dart';
import 'package:ovms_connect/core/utils/color_utils.dart';
import 'package:ovms_connect/core/utils/material_symbols_data.dart';
import 'package:ovms_connect/core/utils/icon_utils.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/presentation/screens/dashboard_screen.dart' show DashboardScreen;
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';

const _shortcutIconFontFamily = 'MaterialSymbols';

Widget _symbolIcon(String name, {Widget? fallback}) {
  final code = materialSymbolCodepoints[name];
  if (code != null) return DynamicIcon(codePoint: code, fontFamily: _shortcutIconFontFamily);
  return fallback ?? const Icon(Icons.help_outline);
}

String? _symbolHex(String name) {
  final code = materialSymbolCodepoints[name];
  return code != null ? '0x${code.toRadixString(16)}' : null;
}

Widget? _iconFromHex(String? hexString) {
  if (hexString == null || hexString.isEmpty) return null;
  try {
    final normalized =
        (hexString.startsWith('0x') || hexString.startsWith('0X'))
            ? hexString.substring(2)
            : hexString;
    return DynamicIcon(codePoint: int.parse(normalized, radix: 16), fontFamily: _shortcutIconFontFamily);
  } catch (_) {
    return null;
  }
}

class CommandsScreen extends StatefulWidget {
  const CommandsScreen({super.key});

  @override
  State<CommandsScreen> createState() => _CommandsScreenState();
}

class _CommandsScreenState extends State<CommandsScreen> {
  bool _isLoading = false;
  final Uuid _uuid = const Uuid();

  /// Whether the one-off hint is up (long press, slot editor, custom command
  /// button). Decided once on open.
  bool _showHint = false;
  final GlobalKey _firstCommandKey = GlobalKey();
  final GlobalKey _dashboardConfigKey = GlobalKey();
  final GlobalKey _addCustomKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _maybeShowHint();
  }

  /// Marked as seen when shown, not when dismissed, so a killed app does not
  /// show it again.
  Future<void> _maybeShowHint() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.commandsCustomize)) return;
    setState(() => _showHint = true);
    await FeatureHintStore.markSeen(prefs, FeatureHint.commandsCustomize);
  }

  List<FeatureHintStep> _hintSteps(AppLocalizations l10n) => [
        FeatureHintStep(
          target: _firstCommandKey,
          title: l10n.commands_title,
          text: l10n.commandsHint_longPress,
        ),
        FeatureHintStep(
          target: _dashboardConfigKey,
          title: l10n.commands_configDashboard,
          text: l10n.commandsHint_dashboardConfig,
        ),
        FeatureHintStep(
          target: _addCustomKey,
          title: l10n.commands_addCustom,
          text: l10n.commandsHint_addCustom,
        ),
      ];

  Future<void> _executeOvmsCommand(
    String commandString,
    String commandFriendlyName, {
    bool needsPin = false,
  }) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final ovmsProvider = context.read<OvmsDataProvider>();
    final settingsProvider = context.read<AppSettingsProvider>();
    String finalCommand = commandString;
    String? pinFromDialog;
    // Captured before the PIN dialog: a shortcut can switch the vehicle while it
    // is open.
    final vehicleId = ovmsProvider.activeVehicle?.id;

    if (needsPin) {
      pinFromDialog = await showPinEntryDialog(
        context,
        title: l10n.widget_pin_dialog_title,
        message: l10n.widget_pin_dialog_message,
      );
      if (pinFromDialog == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content:
                    Text(l10n.commands_snackbar_cancelled(commandFriendlyName)),
                backgroundColor: AppColors.textTertiary,
                duration: const Duration(seconds: 2)),
          );
        }
        return;
      }
      if (pinFromDialog.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content:
                    Text(l10n.commands_snackbar_pinEmpty(commandFriendlyName)),
                backgroundColor: AppColors.warning,
                duration: const Duration(seconds: 2)),
          );
        }
        return;
      }
      finalCommand = "$commandString $pinFromDialog";
    }

    if (!mounted) return;
    if (ovmsProvider.activeVehicle?.id != vehicleId) {
      _sayNotSent(l10n.commands_snackbar_vehicleChanged(commandFriendlyName));
      return;
    }
    setState(() => _isLoading = true);
    final messenger = ScaffoldMessenger.of(context);
    String? requestId;
    try {
      requestId = await ovmsProvider.sendCommand(finalCommand,
          customRequestId: _uuid.v4(), pin: pinFromDialog);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
    if (requestId != null) {
      unawaited(reportCommandOutcome(
        messenger: messenger,
        l10n: l10n,
        provider: ovmsProvider,
        requestId: requestId,
        commandName: commandFriendlyName,
      ));
    }
    if (!mounted) return;
    // Null: the command never went out. Must not read as "sent".
    if (requestId == null) {
      _sayNotSent(l10n.commands_snackbar_notSent(commandFriendlyName));
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.commands_snackbar_sent(commandFriendlyName)),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 2),
        ),
      );
    }
    final delaySeconds = settingsProvider.postCommandDelaySeconds;
    if (delaySeconds > 0) {
      Future.delayed(Duration(seconds: delaySeconds), () {
        if (mounted) {
          ovmsProvider.refreshMetricsForScreen();
        }
      });
    }
  }

  void _sayNotSent(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.danger),
      );

  /// Creates a home screen shortcut for a command (Android only).
  Future<void> _createShortcut({
    required String commandLabel,
    required String commandString,
    String? customCommandName,
    bool needsPin = false,
    String? iconCodepoint,
  }) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final ovmsProvider = context.read<OvmsDataProvider>();

    if (!ShortcutsManagerService.isSupported()) {
      if (Platform.isIOS) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.shortcuts_ios_not_supported),
            backgroundColor: AppColors.warning,
            duration: const Duration(seconds: 4),
          ),
        );
      }
      return;
    }

    final vehicleId = ovmsProvider.activeVehicle?.id;
    final vehicleName = ovmsProvider.activeVehicle?.friendlyName ??
        ovmsProvider.activeVehicle?.id;
    if (vehicleId == null || vehicleId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.shortcuts_no_vehicle),
          backgroundColor: AppColors.warning,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    String? pin;
    if (needsPin) {
      pin = await showPinEntryDialog(
        context,
        title: l10n.shortcuts_pin_title,
        message: l10n.shortcuts_pin_message,
      );
      if (pin == null || pin.isEmpty) {
        return;
      }
    }

    if (!mounted) return;

    final defaultShortcutName = vehicleName != null && vehicleName.isNotEmpty
        ? '$commandLabel ($vehicleName)'
        : commandLabel;

    final customization = await showDialog<_ShortcutCustomization>(
      context: context,
      builder: (ctx) => _CustomizeShortcutNameDialog(
        defaultName: defaultShortcutName,
        commandLabel: commandLabel,
        initialIconCodepoint: iconCodepoint,
      ),
    );

    if (customization == null) return;

    final result = await ShortcutsManagerService.createHomeScreenShortcut(
      commandName: customization.name,
      vehicleId: vehicleId,
      vehicleName:
          null, // already part of the custom name
      commandString: customCommandName == null ? commandString : null,
      customCommandName: customCommandName,
      pin: pin,
      iconCodepoint: customization.iconCodepoint,
    );

    if (!mounted) return;

    if (result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.shortcuts_created_success(commandLabel)),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 3),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (result.failure) {
            ShortcutCreationFailure.unsupportedPlatform =>
              l10n.shortcuts_ios_not_supported,
            ShortcutCreationFailure.deviceUnsupported =>
              l10n.shortcuts_device_not_supported,
            _ => l10n.shortcuts_created_error,
          }),
          backgroundColor: AppColors.danger,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _showAddEditCustomCommandDialog({CustomCommand? existingCommand}) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return _CustomCommandDialog(existingCommand: existingCommand);
      },
    );
  }

  void _showSetChargeCurrentDialog() {
    final provider = context.read<OvmsDataProvider>();
    final l10n = AppLocalizations.of(context)!;
    final currentLimitRaw = provider.getMetric(constants.topicVCClimit) ?? 13;
    double currentLimit = 13.0;
    if (currentLimitRaw is num) {
      currentLimit = currentLimitRaw.toDouble();
    } else if (currentLimitRaw is String) {
      currentLimit = double.tryParse(currentLimitRaw) ?? 13.0;
    }

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return SetChargeCurrentDialog(
          currentLimit: currentLimit,
          onSet: (newLimit) {
            _executeOvmsCommand(
                'charge current $newLimit', l10n.commands_setChargeCurrent);
          },
        );
      },
    );
  }

  void _showSetChargeModeDialog() {
    final provider = context.read<OvmsDataProvider>();
    final l10n = AppLocalizations.of(context)!;
    final currentMode =
        provider.getMetric<String>(constants.topicVCMode) ?? 'standard';
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return SetChargeModeDialog(
          currentMode: currentMode,
          onSet: (newMode) {
            _executeOvmsCommand(
                'charge mode ${newMode.toLowerCase()}',
                l10n.commands_setChargeMode);
          },
        );
      },
    );
  }

  Widget _buildDefaultCommandButton({
    Key? key,
    required String actionId,
    required String defaultLabel,
    required String defaultCommandString,
    required Widget defaultIcon,
    String? defaultIconHexName,
    bool defaultNeedsPin = false,
    Color? defaultColor,
  }) {
    final ovmsProvider = context.read<OvmsDataProvider>();
    final customization = ovmsProvider.predefinedCommandCustomizations[actionId];
    
    final label = customization?.nameOverride ?? defaultLabel;
    final needsPin = defaultNeedsPin; // Predefined commands have fixed pin requirements
    final icon = _iconFromHex(customization?.iconCodepointHex) ?? defaultIcon;
    final color = colorFromHex(customization?.colorHex) ?? defaultColor;

    return _CommandButton(
      key: key,
      label: label,
      icon: icon,
      color: color,
      onPressed: () => _executeOvmsCommand(defaultCommandString, label, needsPin: needsPin),
      onLongPress: () => showPredefinedCommandCustomizationDialog(
        context,
        ovmsProvider,
        actionId,
        defaultLabel,
      ),
      onCreateShortcut: () => _createShortcut(
        commandLabel: label,
        commandString: defaultCommandString,
        needsPin: needsPin,
        iconCodepoint: customization?.iconCodepointHex ?? (defaultIconHexName != null ? _symbolHex(defaultIconHexName) : null),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ovmsProvider = context.watchCommandCatalog();
    final customCommands = ovmsProvider.customCommands;
    final userCustomCommands = customCommands.where((cmd) => !cmd.id.startsWith('default_')).toList();
    final theme = Theme.of(context);

    final scaffold = Scaffold(
      appBar: AppBar(
        title:
            Text(l10n.commands_title, style: theme.appBarTheme.titleTextStyle),
        actions: [
          IconButton(
            key: _dashboardConfigKey,
            icon: const Icon(Icons.dashboard_customize_outlined),
            tooltip: l10n.commands_configDashboard,
            onPressed: () =>
                showOverallDashboardConfigDialog(context, ovmsProvider),
          ),
          IconButton(
            key: _addCustomKey,
            icon: const Icon(Icons.add_circle_outline),
            tooltip: l10n.commands_addCustom,
            onPressed: () => _showAddEditCustomCommandDialog(),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: withBottomSystemInset(context, const EdgeInsets.fromLTRB(8, 8, 8, 8)),
              children: <Widget>[
                _buildCommandSection(context,
                    title: l10n.commands_standard,
                    icon: _symbolIcon('settings'),
                    children: [
                      _buildDefaultCommandButton(
                        key: _firstCommandKey,
                        actionId: DashboardScreen.predefinedActionLock,
                        defaultLabel: l10n.commands_lock,
                        defaultCommandString: 'lock',
                        defaultIcon: _symbolIcon('lock'),
                        defaultIconHexName: 'lock',
                        defaultNeedsPin: true,
                      ),
                      _buildDefaultCommandButton(
                        actionId: 'predefined_action_unlock',
                        defaultLabel: l10n.commands_unlock,
                        defaultCommandString: 'unlock',
                        defaultIcon: _symbolIcon('lock_open'),
                        defaultIconHexName: 'lock_open',
                        defaultNeedsPin: true,
                      ),
                      _buildDefaultCommandButton(
                        actionId: 'predefined_action_climate_on',
                        defaultLabel: l10n.commands_startClimate,
                        defaultCommandString: 'climatecontrol on',
                        defaultIcon: _symbolIcon('ac_unit'),
                        defaultIconHexName: 'ac_unit',
                      ),
                      _buildDefaultCommandButton(
                        actionId: 'predefined_action_climate_off',
                        defaultLabel: l10n.commands_stopClimate,
                        defaultCommandString: 'climatecontrol off',
                        defaultIcon: _symbolIcon('power_settings_new'),
                        defaultIconHexName: 'power_settings_new',
                        defaultColor: AppColors.danger.withValues(alpha: 0.8),
                      ),
                      _buildDefaultCommandButton(
                        actionId: DashboardScreen.predefinedActionWakeup,
                        defaultLabel: l10n.commands_wakeup,
                        defaultCommandString: 'wakeup',
                        defaultIcon: _symbolIcon('flash_on'),
                        defaultIconHexName: 'flash_on',
                      ),
                    ]),
                _buildCommandSection(context,
                    title: l10n.commands_charge,
                    icon: _symbolIcon('power'),
                    children: [
                      _CommandButton(
                          label: l10n.commands_setChargeCurrent,
                          icon: _symbolIcon('speed'),
                          onPressed: _showSetChargeCurrentDialog),
                      _CommandButton(
                          label: l10n.commands_setChargeMode,
                          icon: _symbolIcon('tune'),
                          onPressed: _showSetChargeModeDialog),
                      _buildDefaultCommandButton(
                        actionId: DashboardScreen.predefinedActionChargeStart,
                        defaultLabel: l10n.commands_chargeStart,
                        defaultCommandString: 'charge start',
                        defaultIcon: _symbolIcon('play_arrow'),
                        defaultIconHexName: 'play_arrow',
                      ),
                      _buildDefaultCommandButton(
                        actionId: DashboardScreen.predefinedActionChargeStop,
                        defaultLabel: l10n.commands_chargeStop,
                        defaultCommandString: 'charge stop',
                        defaultIcon: _symbolIcon('stop'),
                        defaultIconHexName: 'stop',
                        defaultColor: AppColors.danger.withValues(alpha: 0.8),
                      ),
                      _buildDefaultCommandButton(
                        actionId: DashboardScreen.predefinedActionChargeCooldown,
                        defaultLabel: l10n.commands_chargeCooldown,
                        defaultCommandString: 'charge cooldown',
                        defaultIcon: _symbolIcon('ac_unit'),
                        defaultIconHexName: 'ac_unit',
                      ),
                    ]),
                _buildCommandSection(context,
                    title: l10n.commands_valetSecurity,
                    icon: const Icon(Icons.local_parking),
                    children: [
                      _buildDefaultCommandButton(
                        actionId: 'predefined_action_valet_on',
                        defaultLabel: l10n.commands_valetOn,
                        defaultCommandString: 'valet',
                        defaultIcon: const Icon(Icons.local_parking),
                        defaultIconHexName: 'local_parking',
                        defaultNeedsPin: true,
                      ),
                      _buildDefaultCommandButton(
                        actionId: 'predefined_action_valet_off',
                        defaultLabel: l10n.commands_valetOff,
                        defaultCommandString: 'unvalet',
                        defaultIcon: const Icon(Icons.no_transfer),
                        defaultIconHexName: 'no_transfer',
                        defaultNeedsPin: true,
                      ),
                    ]),
                _buildCommandSection(
                  context,
                  title: l10n.commands_homelink,
                  icon: _symbolIcon('home_work'),
                  children: List.generate(3, (index) {
                    final homelinkNumber = index + 1;
                    return _buildDefaultCommandButton(
                      actionId: 'predefined_action_homelink_$homelinkNumber',
                      defaultLabel: l10n.commands_triggerHomelink(homelinkNumber),
                      defaultCommandString: 'homelink $homelinkNumber',
                      defaultIcon: _symbolIcon('garage'),
                      defaultIconHexName: 'garage',
                    );
                  }),
                ),
                if (userCustomCommands.isNotEmpty)
                  _buildCommandSection(
                    context,
                    title: l10n.commands_custom,
                    icon: _symbolIcon('tune'),
                    children: userCustomCommands.map((cmd) {
                      final defaultIcon = cmd.needsPin
                          ? _symbolIcon('key')
                          : _symbolIcon('send');
                      final displayIcon = _iconFromHex(cmd.iconCodepointHex) ?? defaultIcon;
                      final customColor = colorFromHex(cmd.colorHex);
                      return ListTile(
                        leading: IconTheme(data: IconThemeData(color: customColor ?? AppColors.iconSecondary), child: displayIcon),
                        title: Text(cmd.name),
                        subtitle: Text(cmd.commandString,
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textTertiary)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (Platform.isAndroid)
                              IconButton(
                                icon: Icon(Icons.add_to_home_screen, size: 20),
                                tooltip: l10n.shortcuts_add_to_home,
                                onPressed: () => _createShortcut(
                                  commandLabel: cmd.name,
                                  commandString: cmd.commandString,
                                  customCommandName: cmd.name,
                                  needsPin: cmd.needsPin,
                                  iconCodepoint: cmd.iconCodepointHex,
                                ),
                                color: AppColors.iconDefault
                                    .withValues(alpha: 0.8),
                              ),
                            IconButton(
                              icon: Icon(Icons.edit_outlined,
                                  size: 20,
                                  color: AppColors.iconDefault
                                      .withValues(alpha: 0.8)),
                              tooltip: l10n.commands_dialog_editTitle,
                              onPressed: () => _showAddEditCustomCommandDialog(
                                  existingCommand: cmd),
                            ),
                            IconButton(
                              icon: Icon(Icons.delete_outline,
                                  size: 20,
                                  color: AppColors.danger
                                      .withValues(alpha: 0.7)),
                              tooltip: l10n.vehicleManagement_delete,
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(l10n
                                        .commands_dialog_deleteConfirmTitle),
                                    content: Text(l10n
                                        .commands_dialog_deleteConfirmMessage(
                                            cmd.name)),
                                    actions: [
                                      TextButton(
                                          child:
                                              Text(l10n.serverSettings_cancel),
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(false)),
                                      TextButton(
                                          child: Text(
                                              l10n.vehicleManagement_delete,
                                              style: TextStyle(
                                                  color: AppColors.danger)),
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(true)),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await ovmsProvider
                                      .deleteCustomCommand(cmd.id);
                                }
                              },
                            ),
                          ],
                        ),
                        onTap: () => _executeOvmsCommand(
                            cmd.commandString, cmd.name,
                            needsPin: cmd.needsPin),
                      );
                    }).toList(),
                  ),
                if (customCommands.isEmpty)
                if (userCustomCommands.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20.0),
                    child: Center(
                        child: Column(
                      children: [
                        Text(l10n.commands_noCustom,
                            style: TextStyle(color: AppColors.textTertiary)),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add_outlined),
                          label: Text(l10n.commands_addFirst),
                          onPressed: () => _showAddEditCustomCommandDialog(),
                        )
                      ],
                    )),
                  ),
              ],
            ),
    );

    // The scaffold is always a child of this stack, hint or no hint.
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

  Widget _buildCommandSection(BuildContext context,
      {required String title, Widget? icon, required List<Widget> children}) {
    final theme = Theme.of(context);
    return Card(
      elevation: theme.cardTheme.elevation,
      margin: theme.cardTheme.margin,
      shape: theme.cardTheme.shape,
      child: ExpansionTile(
        key: PageStorageKey(title),
        initiallyExpanded: true,
        leading: icon != null ? IconTheme(data: IconThemeData(color: AppColors.accentPrimary), child: icon) : null,
        title: Text(title,
            style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.accentPrimary, fontWeight: FontWeight.w600)),
        childrenPadding:
            const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0)
                .copyWith(top: 0),
        tilePadding:
            const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
        iconColor: AppColors.accentPrimary.withValues(alpha: 0.7),
        collapsedIconColor: AppColors.textTertiary,
        children: children,
      ),
    );
  }
}

class _CommandButton extends StatelessWidget {
  final String label;
  final Widget icon;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final Color? color;
  final VoidCallback? onCreateShortcut;

  const _CommandButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.onLongPress,
    this.color,
    this.onCreateShortcut,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: IconTheme(data: IconThemeData(color: color ?? AppColors.iconSecondary), child: icon),
      title: Text(label),
      trailing: (onCreateShortcut != null && Platform.isAndroid)
          ? IconButton(
              icon: Icon(Icons.add_to_home_screen, size: 20),
              tooltip: AppLocalizations.of(context)!.shortcuts_add_to_home,
              onPressed: onCreateShortcut,
              color: AppColors.iconDefault.withValues(alpha: 0.8),
            )
          : null,
      onTap: onPressed,
          onLongPress: onLongPress,
      dense: true,
    );
  }
}

class SetChargeCurrentDialog extends StatefulWidget {
  final double currentLimit;
  final Function(int) onSet;

  const SetChargeCurrentDialog(
      {super.key, required this.currentLimit, required this.onSet});

  @override
  State<SetChargeCurrentDialog> createState() => _SetChargeCurrentDialogState();
}

class _SetChargeCurrentDialogState extends State<SetChargeCurrentDialog> {
  late double _selectedLimit;

  @override
  void initState() {
    super.initState();
    _selectedLimit = widget.currentLimit.clamp(6.0, 32.0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.commands_dialog_setChargeCurrentTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.commands_dialog_currentChargeLimit(
              widget.currentLimit.toStringAsFixed(0))),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: _selectedLimit,
                  min: 6,
                  max: 32,
                  divisions: 26,
                  label: '${_selectedLimit.round()}A',
                  onChanged: (double value) {
                    setState(() {
                      _selectedLimit = value;
                    });
                  },
                ),
              ),
              Text('${_selectedLimit.round()}A',
                  style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          child: Text(l10n.serverSettings_cancel),
          onPressed: () => Navigator.of(context).pop(),
        ),
        ElevatedButton(
          child: Text(l10n.commands_dialog_set),
          onPressed: () {
            widget.onSet(_selectedLimit.round());
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

class SetChargeModeDialog extends StatefulWidget {
  final String currentMode;
  final Function(String) onSet;

  const SetChargeModeDialog(
      {super.key, required this.currentMode, required this.onSet});

  @override
  State<SetChargeModeDialog> createState() => _SetChargeModeDialogState();
}

class _SetChargeModeDialogState extends State<SetChargeModeDialog> {
  late String _selectedMode;
  final List<String> modes = ['Standard', 'Range', 'Performance', 'Storage'];

  @override
  void initState() {
    super.initState();
    _selectedMode = modes.firstWhere(
      (m) => m.toLowerCase() == widget.currentMode.toLowerCase(),
      orElse: () => 'Standard',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final Map<String, String> modeTranslations = {
      'Standard': l10n.commands_dialog_chargeMode_standard,
      'Range': l10n.commands_dialog_chargeMode_range,
      'Performance': l10n.commands_dialog_chargeMode_performance,
      'Storage': l10n.commands_dialog_chargeMode_storage,
    };

    return AlertDialog(
      title: Text(l10n.commands_dialog_setChargeModeTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.commands_dialog_currentChargeMode(widget.currentMode)),
          const SizedBox(height: 10),
          RadioGroup<String>(
            groupValue: _selectedMode,
            onChanged: (String? value) {
              if (value != null) {
                setState(() {
                  _selectedMode = value;
                });
              }
            },
            child: Column(
              children: modes
                  .map((mode) => RadioListTile<String>(
                        title: Text(modeTranslations[mode] ?? mode),
                        value: mode,
                      ))
                  .toList(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          child: Text(l10n.serverSettings_cancel),
          onPressed: () => Navigator.of(context).pop(),
        ),
        ElevatedButton(
          child: Text(l10n.commands_dialog_set),
          onPressed: () {
            widget.onSet(_selectedMode);
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

class _CustomCommandDialog extends StatefulWidget {
  final CustomCommand? existingCommand;

  const _CustomCommandDialog({this.existingCommand});

  @override
  __CustomCommandDialogState createState() => __CustomCommandDialogState();
}

class __CustomCommandDialogState extends State<_CustomCommandDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _commandController;
  late bool _needsPin;
  String? _selectedIconCodepointHex;
  Color? _selectedColor;
  final FocusNode _nameFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _nameController =
        TextEditingController(text: widget.existingCommand?.name ?? '');
    _commandController = TextEditingController(
        text: widget.existingCommand?.commandString ?? '');
    _needsPin = widget.existingCommand?.needsPin ?? false;
    _selectedIconCodepointHex = widget.existingCommand?.iconCodepointHex;
    _selectedColor = colorFromHex(widget.existingCommand?.colorHex);

    if (widget.existingCommand == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          FocusScope.of(context).requestFocus(_nameFocusNode);
        }
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _commandController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  Future<void> _saveCommand() async {
    if (_formKey.currentState?.validate() ?? false) {
      final provider = context.read<OvmsDataProvider>();
      if (widget.existingCommand == null || widget.existingCommand!.id.isEmpty) {
        await provider.addCustomCommand(
          _nameController.text.trim(),
          _commandController.text.trim(),
          needsPin: _needsPin,
          iconCodepointHex: _selectedIconCodepointHex,
          colorHex: _selectedColor != null ? colorToHex(_selectedColor!) : null,
        );
      } else {
        await provider.updateCustomCommand(CustomCommand(
          id: widget.existingCommand!.id,
          name: _nameController.text.trim(),
          commandString: _commandController.text.trim(),
          needsPin: _needsPin,
          iconCodepointHex: _selectedIconCodepointHex,
          colorHex: _selectedColor != null ? colorToHex(_selectedColor!) : null,
        ));
      }
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final Widget? displayIcon = _iconFromHex(_selectedIconCodepointHex);

    return AlertDialog(
      title: Text(widget.existingCommand == null
          ? l10n.commands_dialog_addTitle
          : l10n.commands_dialog_editTitle),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _nameController,
                        focusNode: _nameFocusNode,
                        decoration: InputDecoration(
                            labelText: l10n.commands_dialog_displayName),
                        validator: (value) =>
                            (value == null || value.trim().isEmpty)
                                ? l10n.commands_dialog_displayNameValidator
                                : null,
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: displayIcon ?? const Icon(Icons.add_photo_alternate_outlined),
                      tooltip: l10n.iconPicker_chooseIcon,
                      onPressed: () async {
                        final selectedIconHex = await showIconPickerDialog(
                            context,
                            initialIconCodepoint: _selectedIconCodepointHex);
                        if (selectedIconHex != null) {
                          setState(() {
                            _selectedIconCodepointHex = selectedIconHex;
                          });
                        }
                      },
                    )
                  ],
                ),
                const SizedBox(height: 12),
                ColorPickerTile(
                  label: l10n.commands_dialog_iconColor,
                  color: _selectedColor ?? AppColors.iconSecondary,
                  onColorChanged: (color) {
                    setState(() {
                      _selectedColor = color;
                    });
                  },
                ),
                if (_selectedColor != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _selectedColor = null;
                        });
                      },
                      icon: const Icon(Icons.refresh),
                      label: Text(l10n.commands_dialog_iconColorReset),
                    ),
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _commandController,
                  decoration: InputDecoration(
                      labelText: l10n.commands_dialog_commandString,
                      hintText: l10n.commands_dialog_commandStringHint),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? l10n.commands_dialog_commandStringValidator
                      : null,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _saveCommand(),
                  onChanged: (_) => setState(() {}),
                ),
                // A PIN in the command text lands in plain preferences and in every
                // backup; "Requires PIN" asks each time and stores nothing.
                if (!_needsPin && CustomCommand.looksLikeEmbeddedPin(_commandController.text))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      l10n.commands_dialog_pinHint,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.warning),
                    ),
                  ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: Text(l10n.commands_dialog_needsPin),
                  value: _needsPin,
                  onChanged: (bool value) {
                    setState(() {
                      _needsPin = value;
                    });
                  },
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.switchActive,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          child: Text(l10n.serverSettings_cancel),
          onPressed: () => Navigator.of(context).pop(),
        ),
        ElevatedButton(
          onPressed: _saveCommand,
          child: Text(widget.existingCommand == null
              ? l10n.commands_dialog_add
              : l10n.commands_dialog_edit),
        ),
      ],
    );
  }
}

class _ShortcutCustomization {
  final String name;
  final String? iconCodepoint;

  _ShortcutCustomization({
    required this.name,
    this.iconCodepoint,
  });
}

/// Asks for the shortcut's name and icon before it is created.
class _CustomizeShortcutNameDialog extends StatefulWidget {
  final String defaultName;
  final String commandLabel;
  final String? initialIconCodepoint;

  const _CustomizeShortcutNameDialog({
    required this.defaultName,
    required this.commandLabel,
    this.initialIconCodepoint,
  });

  @override
  State<_CustomizeShortcutNameDialog> createState() =>
      _CustomizeShortcutNameDialogState();
}

class _CustomizeShortcutNameDialogState
    extends State<_CustomizeShortcutNameDialog> {
  late TextEditingController _nameController;
  String? _selectedIconCodepoint;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.defaultName);
    _selectedIconCodepoint = widget.initialIconCodepoint;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _createShortcut() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      return;
    }
    Navigator.of(context).pop(_ShortcutCustomization(
      name: name,
      iconCodepoint: _selectedIconCodepoint,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      title: Text(l10n.shortcuts_create_title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.shortcuts_create_message(widget.commandLabel)),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: l10n.shortcuts_custom_name_label,
                hintText: widget.defaultName,
                border: const OutlineInputBorder(),
                helperText: l10n.shortcuts_custom_name_hint,
                helperMaxLines: 2,
              ),
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => _createShortcut(),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  l10n.shortcuts_custom_icon_label,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const Spacer(),
                if (_selectedIconCodepoint != null)
                  (() {
                    final iconWidget = _iconFromHex(_selectedIconCodepoint);
                    if (iconWidget == null) return const SizedBox.shrink();
                    return IconTheme(data: const IconThemeData(size: 32), child: iconWidget);
                  }()),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit),
                  label: Text(_selectedIconCodepoint == null
                      ? l10n.shortcuts_custom_icon_choose
                      : l10n.shortcuts_custom_icon_change),
                  onPressed: () async {
                    final selectedIconHex = await showIconPickerDialog(context,
                        initialIconCodepoint: _selectedIconCodepoint);
                    if (selectedIconHex != null) {
                      setState(() {
                        _selectedIconCodepoint = selectedIconHex;
                      });
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          child: Text(l10n.serverSettings_cancel),
          onPressed: () => Navigator.of(context).pop(),
        ),
        ElevatedButton(
          onPressed: _createShortcut,
          child: Text(l10n.shortcuts_create_button),
        ),
      ],
    );
  }
}
