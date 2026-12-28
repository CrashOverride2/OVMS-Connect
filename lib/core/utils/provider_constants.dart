const String prefsKeyCustomCommands = 'custom_ovms_commands';
/// The console's quick-fire list: raw command strings in the order added. Global,
/// not per vehicle.
const String prefsKeyConsoleFavorites = 'console_favorites';
const String prefsKeyDashboardCommandSlotsBase = 'dashboard_command_slots';
const String prefsKeyNotifications = 'ovms_notifications_history';
/// Prefix of the background inbox (`notification_inbox.dart`): one key per push
/// shown while no provider was running, `<prefix><uuid>`. The app imports them into
/// [prefsKeyNotifications] and removes them.
const String prefsKeyPendingNotificationPrefix = 'pending_notification_';
const String prefsKeyPredefinedCommandCustomizations = 'predefined_command_customizations';
const int maxNotifications = 100;
const int numDashboardSlots = 10;