import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/presentation/screens/notifications_screen.dart'; 
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

class NotificationBellIcon extends StatelessWidget {
  const NotificationBellIcon({super.key});

  @override
  Widget build(BuildContext context) {
    // Only the badge count: this icon is in every app bar and must not repaint
    // on MQTT traffic.
    final unreadCount =
        context.select<OvmsDataProvider, int>((p) => p.unreadNotificationCount);
    final theme = Theme.of(context);

    return IconButton(
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.notifications_none_outlined, color: theme.appBarTheme.iconTheme?.color ?? AppColors.appBarIcons),
          if (unreadCount > 0)
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.appBarTheme.backgroundColor ?? AppColors.surfaceElevated, width: 1.5)
                ),
                constraints: const BoxConstraints(
                  minWidth: 17,
                  minHeight: 17,
                ),
                child: Text(
                  '$unreadCount',
                  style: TextStyle(
                    // Must be legible on the filled danger badge.
                    color: AppColors.onFill(AppColors.danger),
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
      // Doubles as the button's semantic label.
      tooltip: AppLocalizations.of(context)!
          .notifications_bellTooltip(unreadCount),
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const NotificationsScreen()),
        );
        if (context.mounted) {
          Provider.of<OvmsDataProvider>(context, listen: false).markNotificationsAsRead();
        }
      },
    );
  }
}