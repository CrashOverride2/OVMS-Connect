import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/models/ovms_notification.dart';
import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _didMark = false;

  /// The vehicle the list is narrowed to, or null for *All*. Offered with more
  /// than one saved vehicle; not persisted.
  String? _vehicleFilter;

  /// Whether the one-off hint is up. It needs a notification to point at, so an
  /// empty list leaves it for a later open.
  bool _showHint = false;
  final GlobalKey _firstRowKey = GlobalKey();
  final GlobalKey _clearAllKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _maybeShowHint();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didMark) {
      _didMark = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<OvmsDataProvider>().markNotificationsAsRead();
        }
      });
    }
  }

  /// Marked as seen when shown, not when dismissed, so a killed app does not
  /// show it again.
  Future<void> _maybeShowHint() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.notifications)) return;
    if (context.read<OvmsDataProvider>().notifications.isEmpty) return;
    setState(() => _showHint = true);
    await FeatureHintStore.markSeen(prefs, FeatureHint.notifications);
  }

  List<FeatureHintStep> _hintSteps(AppLocalizations l10n) => [
        FeatureHintStep(
          target: _firstRowKey,
          title: l10n.notifications_title,
          text: l10n.notificationsHint_row,
        ),
        FeatureHintStep(
          target: _clearAllKey,
          title: l10n.notifications_clearAll,
          text: l10n.notificationsHint_clear,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watchNotifications();
    // The vehicle list: the filter chips and the name on each row.
    context.watchVehicleChrome();
    final settingsProvider = context.watch<AppSettingsProvider>();
    final allNotifications = provider.notifications;
    final vehicles = provider.savedVehicles;
    final theme = Theme.of(context);
    final DateFormat dateTimeFormat = DateFormat.yMMMd(settingsProvider.localeCode).add_jm();

    final showVehicles = vehicles.length > 1;
    // A filter whose vehicle is gone falls back to *All*.
    final filterVehicle = showVehicles && _vehicleFilter != null
        ? vehicles.where((v) => v.id == _vehicleFilter).firstOrNull
        : null;
    final notifications = filterVehicle == null
        ? allNotifications
        : allNotifications.where((n) => n.belongsTo(filterVehicle.id)).toList();

    /// The name a row carries under *All*: the saved vehicle's name, the bare id
    /// for an unsaved one, null for an old entry without a vehicle.
    String? vehicleLabel(OvmsNotification n) {
      final id = n.vehicleId;
      if (!showVehicles || filterVehicle != null || id == null) return null;
      for (final v in vehicles) {
        if (n.belongsTo(v.id)) return v.displayName;
      }
      return id;
    }

    final Widget list = notifications.isEmpty
        ? Center(
      child: Text(
        l10n.notifications_noNotifications,
        style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textTertiary),
      ),
    )
        : SafeArea(
      child: Scrollbar(
        child: ListView.separated(
          padding: const EdgeInsets.all(8.0),
          itemCount: notifications.length,
          itemBuilder: (context, index) {
            final notification = notifications[index];
            IconData typeIcon;
            Color typeColor;

            switch (notification.type.toLowerCase()) {
              case 'alert':
              case 'warn':
                typeIcon = Icons.warning_amber_rounded;
                typeColor = AppColors.warning;
                break;
              case 'error':
                typeIcon = Icons.error_outline;
                typeColor = AppColors.danger;
                break;
              case 'info':
                typeIcon = Icons.info_outline;
                typeColor = AppColors.info;
                break;
              case 'push':
                typeIcon = Icons.notifications_active_outlined;
                typeColor = AppColors.accentSecondary;
                break;
              default:
                typeIcon = Icons.notifications_active_outlined;
                typeColor = AppColors.accentPrimary;
            }

            return Card(
              key: index == 0 ? _firstRowKey : null,
              elevation: notification.isRead ? 0.2 : 0.8,
              color: notification.isRead ? theme.cardTheme.color?.withAlpha(200) : theme.cardTheme.color,
              shape: theme.cardTheme.shape,
              child: ListTile(
                leading: Icon(typeIcon, color: typeColor, size: 28),
                title: Text(
                  notification.message,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: notification.isRead ? FontWeight.normal : FontWeight.w600,
                    color: notification.isRead ? AppColors.textSecondary : AppColors.textPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    if (vehicleLabel(notification) case final name?) name,
                    "${notification.type.toUpperCase()} - ${dateTimeFormat.format(notification.timestamp.toLocal())}",
                  ].join(' · '),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: notification.isRead ? AppColors.textTertiary.withValues(alpha:0.7) : AppColors.textTertiary,
                  ),
                ),
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (BuildContext context) {
                      return AlertDialog(
                        title: Text(notification.type.toUpperCase()),
                        content: SingleChildScrollView(
                          child: SelectableText(notification.message),
                        ),
                        actions: <Widget>[
                          TextButton(
                            child: Text(l10n.widget_dashboardConfig_close),
                            onPressed: () {
                              Navigator.of(context).pop();
                            },
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            );
          },
          separatorBuilder: (context, index) => const SizedBox(height: 2),
        ),
      ),
    );

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(l10n.notifications_title, style: theme.appBarTheme.titleTextStyle),
        actions: [
          if (notifications.isNotEmpty)
            IconButton(
              key: _clearAllKey,
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: l10n.notifications_clearAll,
              onPressed: () {
                showDialog(
                    context: context,
                    builder: (BuildContext ctx) {
                      final dialogTheme = Theme.of(ctx);
                      return AlertDialog(
                        title: Text(l10n.notifications_clearConfirmTitle, style: dialogTheme.dialogTheme.titleTextStyle),
                        content: Text(
                            filterVehicle == null
                                ? l10n.notifications_clearConfirmMessage
                                : l10n.notifications_clearVehicleConfirmMessage(filterVehicle.displayName),
                            style: dialogTheme.dialogTheme.contentTextStyle),
                        actions: [
                          TextButton(
                            child: Text(l10n.serverSettings_cancel),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                            child: Text(l10n.notifications_clearAll),
                            onPressed: () {
                              final data = Provider.of<OvmsDataProvider>(context, listen: false);
                              // Clears only what the filter shows.
                              if (filterVehicle == null) {
                                data.clearAllNotifications();
                              } else {
                                data.removeNotificationsForVehicle(filterVehicle.id);
                              }
                              Navigator.of(ctx).pop();
                            },
                          ),
                        ],
                      );
                    });
              },
            )
        ],
      ),
      body: Column(
        children: [
          if (showVehicles)
            _VehicleFilterChips(
              vehicles: vehicles,
              selected: filterVehicle?.id,
              allLabel: l10n.notifications_filterAll,
              onSelected: (id) => setState(() => _vehicleFilter = id),
            ),
          Expanded(child: list),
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
}

/// *All* and one chip per saved vehicle, in one sideways-scrolling row.
class _VehicleFilterChips extends StatelessWidget {
  const _VehicleFilterChips({
    required this.vehicles,
    required this.selected,
    required this.allLabel,
    required this.onSelected,
  });

  final List<Vehicle> vehicles;

  /// The id of the vehicle shown, null for *All*.
  final String? selected;
  final String allLabel;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, String? id) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(label),
            selected: selected == id,
            onSelected: (_) => onSelected(id),
          ),
        );
    return SafeArea(
      top: false,
      bottom: false,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(8, 8, 0, 0),
        child: Row(
          children: [
            chip(allLabel, null),
            for (final vehicle in vehicles) chip(vehicle.displayName, vehicle.id),
          ],
        ),
      ),
    );
  }
}
