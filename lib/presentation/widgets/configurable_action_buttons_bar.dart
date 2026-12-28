import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:ovms_connect/core/models/custom_command.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/presentation/widgets/pin_entry_dialog.dart';
import 'package:ovms_connect/presentation/screens/dashboard_screen.dart'
    show DashboardScreen;
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/presentation/widgets/dashboard_config_dialogs.dart';
import 'package:ovms_connect/presentation/widgets/dashboard_slot_grid.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/dashboard_common.dart'
    show reportDashboardSaveFailure;
import 'package:ovms_connect/presentation/screens/more_views.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/command_feedback.dart';
import 'package:ovms_connect/presentation/screens/commands_screen.dart'
    show SetChargeCurrentDialog, SetChargeModeDialog;
import 'package:ovms_connect/core/utils/icon_utils.dart';
import 'package:ovms_connect/core/utils/color_utils.dart';

class _DashboardActionChip extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final VoidCallback? onLongPress;

  const _DashboardActionChip({
    required this.icon,
    required this.label,
    this.onTap,
    this.color,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveColor = color ?? AppColors.iconInteractive;
    // The visible caption is 9pt and clipped to one line, so the full label is
    // announced as a button and the visuals are hidden. The grid owns the long
    // press (it starts the move, and returns a press let go in place as
    // [onLongPress]); a screen reader cannot drag and gets it directly.
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      onLongPress: onLongPress,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(4.0),
          child: SizedBox(
            width: 60,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconTheme(
                    data: IconThemeData(
                      size: 26,
                      color: onTap != null
                          ? effectiveColor
                          : effectiveColor.withValues(alpha: 0.4),
                    ),
                    child: icon),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: onTap != null
                        ? effectiveColor
                        : effectiveColor.withValues(alpha: 0.4),
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ConfigurableActionButtonsBar extends StatelessWidget {
  const ConfigurableActionButtonsBar({super.key});

  Future<void> _handleDashboardAction(BuildContext context,
      String commandFriendlyName, String pinDialogAction, String ovmsCommand,
      {bool needsPin = false}) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = Provider.of<OvmsDataProvider>(context, listen: false);
    final settingsProvider =
        Provider.of<AppSettingsProvider>(context, listen: false);
    String? pin;
    // The command is for the vehicle on screen now; a shortcut can switch
    // vehicles while the PIN dialog is open.
    final vehicleId = provider.activeVehicle?.id;

    if (needsPin) {
      pin = await showPinEntryDialog(
        context,
        title: l10n.widget_pin_title(pinDialogAction),
        message: l10n.widget_pin_message(pinDialogAction),
      );
      if (pin == null) {
        if (context.mounted) {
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
      if (pin.isEmpty) {
        if (context.mounted) {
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
    }

    String fullCommand = ovmsCommand;
    if (needsPin && pin != null && pin.isNotEmpty) {
      fullCommand = "$ovmsCommand $pin";
    }

    if (provider.activeVehicle?.id != vehicleId) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                l10n.commands_snackbar_vehicleChanged(commandFriendlyName)),
            backgroundColor: AppColors.danger));
      }
      return;
    }

    // The PIN is also passed separately so the provider logs only its length.
    final requestId = await provider.sendCommand(fullCommand,
        customRequestId: const Uuid().v4(),
        pin: needsPin ? pin : null);

    // Null: the command never went out, e.g. the link dropped during PIN
    // entry. Reporting "sent" would leave the car open unnoticed.
    if (requestId == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(l10n.commands_snackbar_notSent(commandFriendlyName)),
            backgroundColor: AppColors.danger));
      }
      return;
    }
    unawaited(reportCommandOutcome(
      messenger: messenger,
      l10n: l10n,
      provider: provider,
      requestId: requestId,
      commandName: commandFriendlyName,
    ));

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(l10n.commands_snackbar_sent(commandFriendlyName)),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 2)),
      );
      final delaySeconds = settingsProvider.postCommandDelaySeconds;
      if (delaySeconds > 0) {
        Future.delayed(Duration(seconds: delaySeconds), () {
          if (context.mounted) {
            provider.refreshMetricsForScreen();
          }
        });
      }
    }
  }

  Widget _buildButtonForSlot(BuildContext context, OvmsDataProvider provider,
      String? slotIdentifier, int slotIndex) {
    final l10n = AppLocalizations.of(context)!;
    final isConnected = provider.connectionStatus == OvmsMqttState.connected;
    final isLocked = provider.getMetric<bool>(constants.topicVELocked);
    final isHvacOn = provider.getMetric<bool>(constants.topicVEHvac) ?? false;
    final isValetMode = provider.getMetric<bool>(constants.topicVEValet);

    if (slotIdentifier == null) {
      // Fallback: empty slots are already filtered out.
      return const SizedBox(width: 60);
    }

    onLongPressAction() =>
        showActionSelectionForSlotDialog(context, provider, slotIndex);

    final customization =
        provider.predefinedCommandCustomizations[slotIdentifier];

    switch (slotIdentifier) {
      case DashboardScreen.predefinedActionLock:
        final defaultIcon = isLocked == true
            ? Icons.lock_outline
            : (isLocked == false
                ? Icons.lock_open_outlined
                : Icons.lock_clock_outlined);
        final defaultLabel = isLocked == true
            ? l10n.widget_actionChip_lock
            : (isLocked == false
                ? l10n.widget_actionChip_unlock
                : l10n.widget_actionChip_lock_question);
        final defaultColor = isLocked == true
            ? AppColors.warning
            : (isLocked == false
                ? AppColors.success
                : AppColors.iconInteractive);

        return _DashboardActionChip(
          icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
              Icon(defaultIcon),
          label: customization?.nameOverride ?? defaultLabel,
          onTap: (isLocked != null && isConnected)
              ? () => _handleDashboardAction(
                  context,
                  isLocked ? l10n.commands_unlock : l10n.commands_lock,
                  isLocked
                      ? l10n.widget_pin_action_unlock
                      : l10n.widget_pin_action_lock,
                  isLocked ? "unlock" : "lock",
                  needsPin: true)
              : null,
          color: colorFromHex(customization?.colorHex) ?? defaultColor,
          onLongPress: onLongPressAction,
        );
      case DashboardScreen.predefinedActionWakeup:
        return _DashboardActionChip(
            icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
                const Icon(Icons.power_settings_new_outlined),
            label: customization?.nameOverride ?? l10n.widget_actionChip_wakeup,
            onTap: isConnected
                ? () => _handleDashboardAction(context, l10n.commands_wakeup,
                    l10n.widget_pin_action_generic, "wakeup")
                : null,
            color: colorFromHex(customization?.colorHex) ?? AppColors.accentHighlight,
            onLongPress: onLongPressAction);
      case DashboardScreen.predefinedActionClimateToggle:
        final defaultIcon = isHvacOn ? Icons.ac_unit : Icons.ac_unit_outlined;
        final defaultLabel = isHvacOn
            ? l10n.widget_actionChip_climateOn
            : l10n.widget_actionChip_climateOff;
        final defaultColor =
            isHvacOn ? AppColors.success : AppColors.iconInteractive;

        return _DashboardActionChip(
          icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
              Icon(defaultIcon),
          label: customization?.nameOverride ?? defaultLabel,
          onTap: isConnected
              ? () => _handleDashboardAction(
                  context,
                  isHvacOn
                      ? l10n.commands_stopClimate
                      : l10n.commands_startClimate,
                  l10n.widget_pin_action_generic,
                  isHvacOn ? "climatecontrol off" : "climatecontrol on")
              : null,
          color: colorFromHex(customization?.colorHex) ?? defaultColor,
          onLongPress: onLongPressAction,
        );
      case DashboardScreen.predefinedActionHomelink:
        return Builder(builder: (buttonContext) {
          return _DashboardActionChip(
            icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
                const Icon(Icons.home_work_outlined),
            label:
                customization?.nameOverride ?? l10n.widget_actionChip_homelink,
            color:
                colorFromHex(customization?.colorHex) ?? AppColors.accentSecondary,
            onLongPress: onLongPressAction,
            onTap: isConnected
                ? () async {
                    final RenderBox button =
                        buttonContext.findRenderObject() as RenderBox;
                    final RenderBox overlay = Overlay.of(buttonContext)
                        .context
                        .findRenderObject() as RenderBox;
                    final RelativeRect position = RelativeRect.fromRect(
                      Rect.fromPoints(
                        button.localToGlobal(Offset.zero, ancestor: overlay),
                        button.localToGlobal(
                            button.size.bottomRight(Offset.zero),
                            ancestor: overlay),
                      ),
                      Offset.zero & overlay.size,
                    );

                    final String? selectedCommand = await showMenu<String>(
                      context: context,
                      position: position,
                      items: [
                        PopupMenuItem<String>(
                            value: "homelink 1",
                            child: Text(l10n.commands_triggerHomelink(1))),
                        PopupMenuItem<String>(
                            value: "homelink 2",
                            child: Text(l10n.commands_triggerHomelink(2))),
                        PopupMenuItem<String>(
                            value: "homelink 3",
                            child: Text(l10n.commands_triggerHomelink(3))),
                      ],
                    );
                    if (selectedCommand != null && context.mounted) {
                      await _handleDashboardAction(context, l10n.commands_homelink,
                          l10n.widget_pin_action_generic, selectedCommand);
                    }
                  }
                : null,
          );
        });
      case DashboardScreen.predefinedActionValetMode:
        final defaultIcon = isValetMode == true
            ? Icons.local_parking_rounded
            : Icons.local_parking_outlined;
        final defaultLabel = isValetMode == true
            ? l10n.widget_actionChip_valetOn
            : (isValetMode == false
                ? l10n.widget_actionChip_valetOff
                : l10n.widget_actionChip_valet_question);
        final defaultColor = isValetMode == true
            ? AppColors.danger
            : (isValetMode == false
                ? AppColors.info
                : AppColors.iconInteractive);

        return _DashboardActionChip(
          icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
              Icon(defaultIcon),
          label: customization?.nameOverride ?? defaultLabel,
          onTap: (isValetMode != null && isConnected)
              ? () => _handleDashboardAction(
                  context,
                  isValetMode
                      ? l10n.widget_actionChip_valetOff
                      : l10n.widget_actionChip_valetOn,
                  isValetMode
                      ? l10n.widget_pin_action_disableValet
                      : l10n.widget_pin_action_enableValet,
                  isValetMode ? "unvalet" : "valet",
                  needsPin: true)
              : null,
          color: colorFromHex(customization?.colorHex) ?? defaultColor,
          onLongPress: onLongPressAction,
        );
      case DashboardScreen.predefinedActionChargeStart:
        return _DashboardActionChip(
            icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
                const Icon(Icons.play_arrow_outlined),
            label: customization?.nameOverride ??
                l10n.widget_actionChip_chargeStart,
            onTap: isConnected
                ? () => _handleDashboardAction(
                    context,
                    l10n.commands_chargeStart,
                    l10n.widget_pin_action_generic,
                    "charge start")
                : null,
            color:
                colorFromHex(customization?.colorHex) ?? AppColors.success,
            onLongPress: onLongPressAction);
      case DashboardScreen.predefinedActionChargeStop:
        return _DashboardActionChip(
            icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
                const Icon(Icons.stop_outlined),
            label: customization?.nameOverride ??
                l10n.widget_actionChip_chargeStop,
            onTap: isConnected
                ? () => _handleDashboardAction(
                    context,
                    l10n.commands_chargeStop,
                    l10n.widget_pin_action_generic,
                    "charge stop")
                : null,
            color: colorFromHex(customization?.colorHex) ?? AppColors.danger,
            onLongPress: onLongPressAction);
      case DashboardScreen.predefinedActionChargeCooldown:
        return _DashboardActionChip(
            icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
                const Icon(Icons.ac_unit_outlined),
            label: customization?.nameOverride ??
                l10n.widget_actionChip_chargeCooldown,
            onTap: isConnected
                ? () => _handleDashboardAction(
                    context,
                    l10n.commands_chargeCooldown,
                    l10n.widget_pin_action_generic,
                    "charge cooldown")
                : null,
            color: colorFromHex(customization?.colorHex),
            onLongPress: onLongPressAction);
      case DashboardScreen.predefinedActionChargeMenu:
        return Builder(builder: (buttonContext) {
          return _DashboardActionChip(
            icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
                const Icon(Icons.power_outlined),
            label: customization?.nameOverride ??
                l10n.widget_actionChip_chargeMenu,
            color: colorFromHex(customization?.colorHex) ?? AppColors.accentPrimary,
            onLongPress: onLongPressAction,
            onTap: isConnected
                ? () async {
                    final RenderBox button =
                        buttonContext.findRenderObject() as RenderBox;
                    final RenderBox overlay = Overlay.of(buttonContext)
                        .context
                        .findRenderObject() as RenderBox;
                    final RelativeRect position = RelativeRect.fromRect(
                      Rect.fromPoints(
                        button.localToGlobal(Offset.zero, ancestor: overlay),
                        button.localToGlobal(
                            button.size.bottomRight(Offset.zero),
                            ancestor: overlay),
                      ),
                      Offset.zero & overlay.size,
                    );

                    final String? selectedCommand = await showMenu<String>(
                      context: context,
                      position: position,
                      items: [
                        PopupMenuItem<String>(
                            value: "set_current",
                            child: Text(l10n.commands_setChargeCurrent)),
                        PopupMenuItem<String>(
                            value: "set_mode",
                            child: Text(l10n.commands_setChargeMode)),
                      ],
                    );
                    if (selectedCommand != null && context.mounted) {
                      if (selectedCommand == 'set_current') {
                        final currentLimitRaw =
                            provider.getMetric(constants.topicVCClimit) ?? 13;
                        double currentLimit = 13.0;
                        if (currentLimitRaw is num) {
                          currentLimit = currentLimitRaw.toDouble();
                        } else if (currentLimitRaw is String) {
                          currentLimit =
                              double.tryParse(currentLimitRaw) ?? 13.0;
                        }
                        // The bar's context, not the dialog's: the dialog pops
                        // itself right after `onSet`, before the command is
                        // sent, and its context could not show the outcome.
                        await showDialog(
                          context: context,
                          builder: (BuildContext dialogContext) {
                            return SetChargeCurrentDialog(
                              currentLimit: currentLimit,
                              onSet: (newLimit) {
                                _handleDashboardAction(
                                    context,
                                    l10n.commands_setChargeCurrent,
                                    l10n.widget_pin_action_generic,
                                    'charge current $newLimit');
                              },
                            );
                          },
                        );
                      } else if (selectedCommand == 'set_mode') {
                        final currentMode = provider
                                .getMetric<String>(constants.topicVCMode) ??
                            'standard';
                        await showDialog(
                          context: context,
                          builder: (BuildContext dialogContext) {
                            return SetChargeModeDialog(
                              currentMode: currentMode,
                              onSet: (newMode) {
                                _handleDashboardAction(
                                    context,
                                    l10n.commands_setChargeMode,
                                    l10n.widget_pin_action_generic,
                                    'charge mode ${newMode.toLowerCase()}');
                              },
                            );
                          },
                        );
                      }
                    }
                  }
                : null,
          );
        });
    }

    if (isMoreViewSlot(slotIdentifier)) {
      final view = moreViewById(slotIdentifier);
      if (view != null) {
        final available = view.isAvailable(provider);
        final viewColor = colorFromHex(customization?.colorHex) ??
            AppColors.accentPrimary;
        return _DashboardActionChip(
          icon: materialSymbolIconFromHex(customization?.iconCodepointHex) ??
              Icon(view.icon),
          label: customization?.nameOverride ?? view.title(l10n),
          // A view needs no connection; it is unavailable only because of the
          // server kind or the vehicle, and says so.
          onTap: () {
            if (!available) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(l10n.dashboardView_unavailable),
                  duration: const Duration(seconds: 3)));
              return;
            }
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => view.builder(false, null)));
          },
          color: available ? viewColor : viewColor.withValues(alpha: 0.4),
          onLongPress: onLongPressAction,
        );
      }
    }

    final CustomCommand? customCmd =
        provider.getCustomCommandById(slotIdentifier);
    if (customCmd != null) {
      final fallbackIcon = customCmd.needsPin
          ? Icons.vpn_key_outlined
          : Icons.send_to_mobile_outlined;
      final displayIcon = materialSymbolIconFromHex(customCmd.iconCodepointHex) ??
          Icon(fallbackIcon);
      final customColor = colorFromHex(customCmd.colorHex);
      return _DashboardActionChip(
        icon: displayIcon,
        label: customCmd.name,
        onTap: isConnected
            ? () => _handleDashboardAction(context, customCmd.name,
                l10n.widget_pin_action_generic, customCmd.commandString,
                needsPin: customCmd.needsPin)
            : null,
        color: customColor ??
            (customCmd.needsPin
                ? AppColors.warning
                : AppColors.iconSecondary),
        onLongPress: onLongPressAction,
      );
    }

    return _DashboardActionChip(
        icon: const Icon(Icons.error_outline),
        label: l10n.widget_actionChip_unknown,
        onTap: () {
          showActionSelectionForSlotDialog(context, provider, slotIndex);
        },
        color: AppColors.textTertiary,
        onLongPress: onLongPressAction);
  }

  /// Metrics the buttons take their state from (lock, climate, ...).
  static const List<String> _metricTopics = [
    constants.topicVCClimit,
    constants.topicVCMode,
    constants.topicVEHvac,
    constants.topicVELocked,
    constants.topicVEValet,
    // Whether the generator's view can be opened.
    constants.topicVGMode,
  ];

  @override
  Widget build(BuildContext context) {
    // Two sources: the command per slot and the vehicle state. Watching the
    // whole provider would repaint the bar on every message.
    final ovmsProvider = context.watchCommandCatalog();
    context.watchMetrics(_metricTopics);
    final dashboardSlots = ovmsProvider.dashboardCommandSlots;
    final spread = context.select<AppSettingsProvider, bool>(
        (s) => s.dashboardSpreadButtons);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    if (dashboardSlots.isEmpty) {
      return Container(
        margin: theme.cardTheme.margin,
        padding: const EdgeInsets.symmetric(vertical: 20.0, horizontal: 16.0),
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.cardBorder.withValues(alpha: 0.2),
            width: 0.8,
            style: BorderStyle.solid,
          ),
        ),
        child: Column(
          children: [
            Text(
              l10n.configurableActionButtonsBar_noButtonsConfigured,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textTertiary),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () =>
                  showOverallDashboardConfigDialog(context, ovmsProvider),
              style: ElevatedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: Text(
                l10n.commands_configDashboard,
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: AppColors.surfaceBase),
              ),
            )
          ],
        ),
      );
    }

    return Container(
      margin: theme.cardTheme.margin,
      padding: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 6.0),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: AppColors.cardBorder.withValues(alpha: 0.4), width: 0.8),
      ),
      // The server kind decides which views a button can open; a switch
      // changes neither a metric nor the command catalog.
      child: ValueListenableBuilder<ServerKind>(
        valueListenable: ServerProfile.kind,
        builder: (context, kind, child) => DashboardSlotGrid(
          occupied: dashboardSlots.keys.toSet(),
          hideEmptyRows: true,
          spreadOccupied: spread,
          buildCell: (context, slot) => _buildButtonForSlot(
              context, ovmsProvider, dashboardSlots[slot], slot),
          // The move is drawn at once; only a failed write is reported.
          onMove: (from, to) => reportDashboardSaveFailure(
              context, ovmsProvider.moveDashboardSlot(from, to)),
          onPressInPlace: (slot) =>
              showActionSelectionForSlotDialog(context, ovmsProvider, slot),
        ),
      ),
    );
  }
}
