import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/models/predefined_command_customization.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/presentation/screens/dashboard_screen.dart'
    show DashboardScreen;
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/more_views.dart';
import 'package:ovms_connect/presentation/widgets/dashboard_slot_grid.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/dashboard_common.dart'
    show reportDashboardSaveFailure;
import 'package:ovms_connect/core/utils/icon_utils.dart';
import 'package:ovms_connect/core/utils/color_utils.dart';
import 'package:ovms_connect/presentation/widgets/color_picker_tile.dart';
import 'package:ovms_connect/presentation/widgets/icon_picker_dialog.dart'
    show showIconPickerDialog;

IconData _getIconForPredefinedAction(String actionId) {
  switch (actionId) {
    case DashboardScreen.predefinedActionLock:
    case 'predefined_action_unlock':
      return actionId == 'predefined_action_unlock'
          ? Icons.lock_open_outlined
          : Icons.lock_person_outlined;
    case DashboardScreen.predefinedActionWakeup:
      return Icons.power_settings_new_outlined;
    case DashboardScreen.predefinedActionClimateToggle:
    case 'predefined_action_climate_on':
    case 'predefined_action_climate_off':
    case DashboardScreen.predefinedActionChargeCooldown:
      if (actionId == 'predefined_action_climate_off') {
        return Icons.power_settings_new;
      }
      return Icons.ac_unit_outlined;
    case DashboardScreen.predefinedActionHomelink:
    case 'predefined_action_homelink_1':
    case 'predefined_action_homelink_2':
    case 'predefined_action_homelink_3':
      if (actionId.startsWith('predefined_action_homelink_')) {
        return Icons.garage_outlined;
      }
      return Icons.home_work_outlined;
    case DashboardScreen.predefinedActionValetMode:
    case 'predefined_action_valet_on':
    case 'predefined_action_valet_off':
      return Icons.local_parking_rounded;
    case DashboardScreen.predefinedActionChargeStart:
      return Icons.play_arrow_outlined;
    case DashboardScreen.predefinedActionChargeStop:
      return Icons.stop_outlined;
    case DashboardScreen.predefinedActionChargeMenu:
      return Icons.power_outlined;
    default:
      return Icons.settings_input_component_outlined;
  }
}

/// The names of the predefined actions, by id.
Map<String, String> _predefinedActionNames(AppLocalizations l10n) => {
      DashboardScreen.predefinedActionLock:
          l10n.widget_dashboardConfig_predefined_lockUnlock,
      DashboardScreen.predefinedActionWakeup:
          l10n.widget_dashboardConfig_predefined_wakeup,
      DashboardScreen.predefinedActionClimateToggle:
          l10n.widget_dashboardConfig_predefined_climate,
      DashboardScreen.predefinedActionHomelink:
          l10n.widget_dashboardConfig_predefined_homelink,
      DashboardScreen.predefinedActionValetMode:
          l10n.widget_dashboardConfig_predefined_valet,
      DashboardScreen.predefinedActionChargeStart:
          l10n.widget_dashboardConfig_predefined_chargeStart,
      DashboardScreen.predefinedActionChargeStop:
          l10n.widget_dashboardConfig_predefined_chargeStop,
      DashboardScreen.predefinedActionChargeCooldown:
          l10n.widget_dashboardConfig_predefined_chargeCooldown,
      DashboardScreen.predefinedActionChargeMenu:
          l10n.widget_dashboardConfig_predefined_chargeMenu,
    };

/// A slot's name, icon and color with the user's customization applied.
class _SlotLook {
  final String name;
  final Widget icon;
  final Color? color;
  final bool known;

  /// A command the user wrote, as opposed to a predefined action or a view.
  final bool custom;
  const _SlotLook(this.name, this.icon, this.color,
      {this.known = true, this.custom = false});
}

_SlotLook _slotLook(
    AppLocalizations l10n, OvmsDataProvider provider, String identifier) {
  final customization = provider.predefinedCommandCustomizations[identifier];
  final predefined = _predefinedActionNames(l10n)[identifier];
  if (predefined != null) {
    return _SlotLook(
      customization?.nameOverride ?? predefined,
      materialSymbolIconFromHex(customization?.iconCodepointHex) ??
          Icon(_getIconForPredefinedAction(identifier)),
      colorFromHex(customization?.colorHex),
    );
  }
  if (isMoreViewSlot(identifier)) {
    final view = moreViewById(identifier);
    if (view != null) {
      return _SlotLook(
        customization?.nameOverride ?? view.title(l10n),
        materialSymbolIconFromHex(customization?.iconCodepointHex) ??
            Icon(view.icon),
        colorFromHex(customization?.colorHex),
      );
    }
  }
  final customCmd = provider.getCustomCommandById(identifier);
  if (customCmd != null) {
    return _SlotLook(
      customCmd.name,
      materialSymbolIconFromHex(customCmd.iconCodepointHex) ??
          Icon(customCmd.needsPin
              ? Icons.vpn_key_outlined
              : Icons.send_to_mobile_outlined),
      colorFromHex(customCmd.colorHex),
      custom: true,
    );
  }
  return _SlotLook(l10n.widget_actionChip_unknown,
      const Icon(Icons.error_outline), AppColors.textTertiary,
      known: false);
}

/// The dashboard's button grid as an editor: help line, the fixed 2×5 grid
/// (tap fills a cell, drag moves a button) and the spread switch.
///
/// Shared by the commands screen's dialog and the dashboard fields screen's
/// Buttons tab. Watches the command catalog (which carries the slot table)
/// itself, so the host need not rebuild it.
class DashboardButtonsEditor extends StatelessWidget {
  const DashboardButtonsEditor({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final provider = context.watchCommandCatalog();
    final currentSlots = provider.dashboardCommandSlots;
    final spread = context
        .select<AppSettingsProvider, bool>((s) => s.dashboardSpreadButtons);

    Future<void> select(int slot) =>
        showActionSelectionForSlotDialog(context, provider, slot);

    // The frame fills its cell, so a short name does not draw a narrower box.
    Widget cellFrame({required Widget child, required bool filled}) {
      return Container(
        constraints: const BoxConstraints.expand(),
        alignment: Alignment.center,
        margin: const EdgeInsets.all(2),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: filled
              ? AppColors.accentPrimary.withValues(alpha: 0.08)
              : Colors.transparent,
          border:
              Border.all(color: AppColors.cardBorder.withValues(alpha: 0.5)),
        ),
        child: child,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.widget_dashboardConfig_gridHelp,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: AppColors.textTertiary)),
        const SizedBox(height: 12),
        DashboardSlotGrid(
          occupied: currentSlots.keys.toSet(),
          rowGap: 4,
          minCellHeight: 64,
          // The move is drawn before the save; only a failed write is
          // reported.
          onMove: (from, to) => unawaited(reportDashboardSaveFailure(
              context, provider.moveDashboardSlot(from, to))),
          onPressInPlace: select,
          buildEmptyCell: (context, slot) => Semantics(
            button: true,
            label: l10n.widget_dashboardConfig_slotEmpty(slot + 1),
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => select(slot),
              child: cellFrame(
                filled: false,
                child: Center(
                  child: Icon(Icons.add, color: AppColors.textTertiary),
                ),
              ),
            ),
          ),
          buildCell: (context, slot) {
            final look = _slotLook(l10n, provider, currentSlots[slot]!);
            return Semantics(
              button: true,
              label: !look.known
                  ? l10n.widget_dashboardConfig_slotError(slot + 1)
                  : look.custom
                      ? l10n.widget_dashboardConfig_slotCustom(
                          slot + 1, look.name)
                      : l10n.widget_dashboardConfig_slotPredefined(
                          slot + 1, look.name),
              excludeSemantics: true,
              onLongPress: () => select(slot),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => select(slot),
                child: cellFrame(
                  filled: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconTheme(
                        data: IconThemeData(
                            size: 22,
                            color: look.color ?? AppColors.iconInteractive),
                        child: look.icon,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        look.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style:
                            theme.textTheme.labelSmall?.copyWith(fontSize: 9),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(l10n.widget_dashboardConfig_spread),
          subtitle: Text(l10n.widget_dashboardConfig_spreadHelp),
          value: spread,
          onChanged: (v) => reportDashboardSaveFailure(context,
              context.read<AppSettingsProvider>().setDashboardSpreadButtons(v)),
        ),
      ],
    );
  }
}

void showOverallDashboardConfigDialog(
    BuildContext context, OvmsDataProvider provider) {
  final l10n = AppLocalizations.of(context)!;

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.widget_dashboardConfig_title),
      content: const SizedBox(
        width: 420,
        child: SingleChildScrollView(child: DashboardButtonsEditor()),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.widget_dashboardConfig_close))
      ],
    ),
  );
}

Future<void> showActionSelectionForSlotDialog(BuildContext invokerContext,
    OvmsDataProvider provider, int slotIndex) async {
  final l10n = AppLocalizations.of(invokerContext)!;
  final theme = Theme.of(invokerContext);

  final predefinedActions = _predefinedActionNames(l10n);

  return showDialog<void>(
    context: invokerContext,
    builder: (dialogContext) {
      return StatefulBuilder(builder: (context, setState) {
        final customCmds = provider.customCommands;

        List<Widget> buildActionItems(BuildContext dialogContextForPop) {
          List<Widget> items = [];
          items.add(ListTile(
            leading: Icon(Icons.clear_rounded,
                color: AppColors.danger.withValues(alpha: 0.8)),
            title: Text(l10n.widget_dashboardConfig_unassign,
                style: TextStyle(color: AppColors.danger)),
            onTap: () {
              unawaited(reportDashboardSaveFailure(
                  invokerContext, provider.clearDashboardSlot(slotIndex)));
              Navigator.of(dialogContextForPop).pop();
            },
          ));
          items.add(const Divider(height: 1));

          items.add(Padding(
            padding: const EdgeInsets.all(12.0),
            child: Text(l10n.widget_dashboardConfig_assignPredefined,
                style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold, color: AppColors.accentPrimary)),
          ));
          predefinedActions.forEach((id, name) {
            final customization = provider.predefinedCommandCustomizations[id];
            final displayName = customization?.nameOverride ?? name;
            final displayIcon = materialSymbolIconFromHex(
                    customization?.iconCodepointHex) ??
                Icon(_getIconForPredefinedAction(id));
            final displayColor = colorFromHex(customization?.colorHex) ??
                AppColors.iconDefault;

            items.add(ListTile(
              leading: IconTheme(data: IconThemeData(color: displayColor), child: displayIcon),
              title: Text(displayName),
              trailing: IconButton(
                icon: Icon(Icons.tune_outlined,
                    size: 20, color: AppColors.textTertiary),
                tooltip: l10n.widget_dashboardConfig_customize_title,
                onPressed: () async {
                  await showPredefinedCommandCustomizationDialog(
                      invokerContext, provider, id, name);
                  setState(() {});
                },
              ),
              onTap: () {
                unawaited(reportDashboardSaveFailure(invokerContext,
                    provider.assignCommandToDashboardSlot(slotIndex, id)));
                Navigator.of(dialogContextForPop).pop();
              },
            ));
          });

          // Views of the "More" tab, unavailable ones included: a slot belongs
          // to the vehicle, not to the server it is reached through.
          items.add(const Divider());
          items.add(Padding(
            padding: const EdgeInsets.all(12.0),
            child: Text(l10n.widget_dashboardConfig_assignView,
                style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.accentPrimary)),
          ));
          for (final view in moreViews) {
            final customization =
                provider.predefinedCommandCustomizations[view.id];
            final available = view.isAvailable(provider);
            items.add(ListTile(
              leading: IconTheme(
                  data: IconThemeData(
                      color: colorFromHex(customization?.colorHex) ??
                          AppColors.iconDefault),
                  child: materialSymbolIconFromHex(
                          customization?.iconCodepointHex) ??
                      Icon(view.icon)),
              title: Text(customization?.nameOverride ?? view.title(l10n)),
              subtitle: available
                  ? null
                  : Text(l10n.dashboardView_unavailable,
                      style: TextStyle(
                          fontSize: 11, color: AppColors.textTertiary)),
              trailing: IconButton(
                icon: Icon(Icons.tune_outlined,
                    size: 20, color: AppColors.textTertiary),
                tooltip: l10n.widget_dashboardConfig_customize_title,
                onPressed: () async {
                  await showPredefinedCommandCustomizationDialog(
                      invokerContext, provider, view.id, view.title(l10n));
                  setState(() {});
                },
              ),
              onTap: () {
                unawaited(reportDashboardSaveFailure(invokerContext,
                    provider.assignCommandToDashboardSlot(slotIndex, view.id)));
                Navigator.of(dialogContextForPop).pop();
              },
            ));
          }

          if (customCmds.isNotEmpty) {
            items.add(const Divider());
            items.add(Padding(
              padding: const EdgeInsets.all(12.0),
              child: Text(l10n.widget_dashboardConfig_assignCustom,
                  style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold, color: AppColors.accentPrimary)),
            ));
            for (var cmd in customCmds) {
              final fallbackIcon = cmd.needsPin
                  ? Icons.vpn_key_outlined
                  : Icons.send_to_mobile_outlined;
              final cmdIcon = materialSymbolIconFromHex(cmd.iconCodepointHex) ??
                  Icon(fallbackIcon);
              final customColor = colorFromHex(cmd.colorHex);
              items.add(ListTile(
                leading: IconTheme(data: IconThemeData(color: customColor ?? AppColors.iconDefault), child: cmdIcon),
                title: Text(cmd.name),
                subtitle: Text(cmd.commandString,
                    style: TextStyle(
                        fontSize: 11, color: AppColors.textTertiary)),
                onTap: () {
                  unawaited(reportDashboardSaveFailure(invokerContext,
                      provider.assignCommandToDashboardSlot(slotIndex, cmd.id)));
                  Navigator.of(dialogContextForPop).pop();
                },
              ));
            }
          }
          return items;
        }

        // Wider than the default dialog, or nearly every action name wraps.
        return AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
          contentPadding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
          title: Text(l10n.widget_dashboardConfig_selectActionTitle(slotIndex + 1)),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: buildActionItems(dialogContext),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.widget_dashboardConfig_cancel)),
          ],
        );
      });
    },
  );
}

Future<void> showPredefinedCommandCustomizationDialog(
    BuildContext context,
    OvmsDataProvider provider,
    String actionId,
    String defaultName) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _PredefinedCustomizationDialog(
      provider: provider,
      actionId: actionId,
      defaultName: defaultName,
    ),
  );
}

class _PredefinedCustomizationDialog extends StatefulWidget {
  final OvmsDataProvider provider;
  final String actionId;
  final String defaultName;

  const _PredefinedCustomizationDialog({
    required this.provider,
    required this.actionId,
    required this.defaultName,
  });

  @override
  State<_PredefinedCustomizationDialog> createState() =>
      _PredefinedCustomizationDialogState();
}

class _PredefinedCustomizationDialogState
    extends State<_PredefinedCustomizationDialog> {
  late final TextEditingController _nameController;
  String? _selectedIconCodepointHex;
  Color? _selectedColor;

  @override
  void initState() {
    super.initState();
    final existing =
        widget.provider.predefinedCommandCustomizations[widget.actionId];
    _nameController =
        TextEditingController(text: existing?.nameOverride ?? '');
    _selectedIconCodepointHex = existing?.iconCodepointHex;
    _selectedColor = colorFromHex(existing?.colorHex);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final colorHex =
        _selectedColor != null ? colorToHex(_selectedColor!) : null;
    final save = name.isEmpty && _selectedIconCodepointHex == null && colorHex == null
        ? widget.provider.clearPredefinedCommandCustomization(widget.actionId)
        : widget.provider.updatePredefinedCommandCustomization(
            PredefinedCommandCustomization(
              actionId: widget.actionId,
              nameOverride: name.isEmpty ? null : name,
              iconCodepointHex: _selectedIconCodepointHex,
              colorHex: colorHex,
            ),
          );
    await reportDashboardSaveFailure(context, save);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final Widget? displayIcon =
        materialSymbolIconFromHex(_selectedIconCodepointHex);

    return AlertDialog(
      title: Text(l10n.widget_dashboardConfig_customize_title),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      decoration: InputDecoration(
                        labelText:
                            l10n.widget_dashboardConfig_customize_nameLabel,
                        hintText: widget.defaultName,
                      ),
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
                  ),
                  if (_selectedIconCodepointHex != null)
                    IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: l10n.commands_dialog_iconColorReset,
                      onPressed: () =>
                          setState(() => _selectedIconCodepointHex = null),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ColorPickerTile(
                label: l10n.commands_dialog_iconColor,
                color: _selectedColor ?? AppColors.iconSecondary,
                onColorChanged: (color) =>
                    setState(() => _selectedColor = color),
              ),
              if (_selectedColor != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _selectedColor = null),
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.commands_dialog_iconColorReset),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final navigator = Navigator.of(context);
            await reportDashboardSaveFailure(context,
                widget.provider.clearPredefinedCommandCustomization(widget.actionId));
            if (mounted) navigator.pop();
          },
          child: Text(l10n.widget_dashboardConfig_customize_reset),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.widget_dashboardConfig_cancel),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(l10n.widget_dashboardConfig_customize_save),
        ),
      ],
    );
  }
}
