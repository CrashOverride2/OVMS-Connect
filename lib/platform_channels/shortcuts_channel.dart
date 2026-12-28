import 'package:flutter/services.dart';
import 'package:ovms_connect/core/services/command_execution_service.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/presentation/widgets/command_execution_progress_dialog.dart';

/// Puts a progress indicator on screen for a command that is starting. Returns
/// null when there is no visible surface: a dialog pushed in the background
/// would only be found on the next launch.
typedef CommandProgressPresenter = CommandProgressController? Function({
  String? vehicleId,
  required String commandLabel,
});

/// Platform channel for iOS Shortcuts and Android Intents
class ShortcutsChannel {
  static const MethodChannel _channel = MethodChannel('com.ovms.connect/shortcuts');

  static CommandExecutionService? _commandService;
  static OvmsDataProvider? _provider;
  static FlutterLocalNotificationsPlugin? _notificationsPlugin;
  static Future<String?> Function()? _onPinRequired;
  static CommandProgressPresenter? _onCommandStarted;

  /// Initializes the shortcuts channel.
  ///
  /// [onPinRequired] is asked for the PIN when a PIN-protected command arrives
  /// without one, so a Siri phrase or shortcut need not store it.
  /// [onCommandStarted] is asked for a progress indicator. Both may return
  /// null, e.g. in the background.
  static Future<void> initialize({
    required OvmsDataProvider provider,
    required FlutterLocalNotificationsPlugin notificationsPlugin,
    Future<String?> Function()? onPinRequired,
    CommandProgressPresenter? onCommandStarted,
  }) async {
    _commandService = CommandExecutionService(provider);
    _provider = provider;
    _notificationsPlugin = notificationsPlugin;
    _onPinRequired = onPinRequired;
    _onCommandStarted = onCommandStarted;

    _channel.setMethodCallHandler(_handleMethodCall);

    appLog('ShortcutsChannel: Initialized');
  }

  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    appLog('ShortcutsChannel: Received method call: ${call.method}');

    try {
      switch (call.method) {
        case 'executeCommand':
          return await _handleExecuteCommand(call.arguments);

        case 'getVehicleList':
          return await _handleGetVehicleList();

        case 'getCustomCommandList':
          return await _handleGetCustomCommandList();

        case 'getActiveVehicle':
          return await _handleGetActiveVehicle();

        default:
          throw PlatformException(
            code: 'UNKNOWN_METHOD',
            message: 'Unknown method: ${call.method}',
          );
      }
    } catch (e) {
      appLog('ShortcutsChannel: Error handling method call: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> _handleExecuteCommand(dynamic arguments) async {
    if (_commandService == null) {
      throw PlatformException(
        code: 'NOT_INITIALIZED',
        message: 'ShortcutsChannel not initialized',
      );
    }

    final args = arguments as Map<dynamic, dynamic>;
    final vehicleId = args['vehicleId'] as String?;
    final commandName = args['commandName'] as String?;
    final commandString = args['commandString'] as String?;
    final pin = args['pin'] as String?;

    appLog('ShortcutsChannel: Executing command - vehicle: $vehicleId, '
        'name: $commandName, string: '
        '${commandString == null ? null : redactShellCommand(commandString)}, '
        'pin: ${pin == null || pin.isEmpty ? 'none' : 'given'}');

    final progress = _onCommandStarted?.call(
      vehicleId: vehicleId,
      commandLabel: commandName ?? commandString ?? '',
    );

    final result = await _commandService!.executeCommand(
      vehicleId: vehicleId,
      commandName: commandName,
      commandString: commandString,
      pin: pin,
      onPinRequired: _onPinRequired,
      onProgress: progress?.report,
    );
    progress?.finish(result);

    await _showResultNotification(result);

    return {
      'success': result.success,
      'message': result.message,
      'response': result.response,
    };
  }

  /// Vehicles for the native shortcuts picker.
  static Future<List<Map<String, String>>> _handleGetVehicleList() async {
    if (_provider == null) {
      throw PlatformException(
        code: 'NOT_INITIALIZED',
        message: 'ShortcutsChannel not initialized',
      );
    }

    appLog('ShortcutsChannel: Getting vehicle list');

    final vehicles = _provider!.savedVehicles;
    final vehicleList = vehicles.map((vehicle) {
      return {
        'id': vehicle.id,
        'name': vehicle.friendlyName ?? vehicle.id,
      };
    }).toList();

    appLog('ShortcutsChannel: Returning ${vehicleList.length} vehicles');
    return vehicleList;
  }

  /// Custom commands for the native shortcuts picker.
  static Future<List<Map<String, String>>> _handleGetCustomCommandList() async {
    if (_provider == null) {
      throw PlatformException(
        code: 'NOT_INITIALIZED',
        message: 'ShortcutsChannel not initialized',
      );
    }

    appLog('ShortcutsChannel: Getting custom command list');

    final commands = _provider!.customCommands;
    final commandList = commands.map((command) {
      return {
        'id': command.id,
        'name': command.name,
        'commandString': command.commandString,
        'needsPin': command.needsPin.toString(),
      };
    }).toList();

    appLog('ShortcutsChannel: Returning ${commandList.length} custom commands');
    return commandList;
  }

  static Future<String?> _handleGetActiveVehicle() async {
    if (_provider == null) {
      throw PlatformException(
        code: 'NOT_INITIALIZED',
        message: 'ShortcutsChannel not initialized',
      );
    }

    appLog('ShortcutsChannel: Getting active vehicle');

    final activeVehicleId = _provider!.activeVehicle?.id;
    appLog('ShortcutsChannel: Active vehicle: $activeVehicleId');

    return activeVehicleId;
  }

  static Future<void> _showResultNotification(CommandExecutionResult result) async {
    if (_notificationsPlugin == null) return;

    const androidDetails = AndroidNotificationDetails(
      'ovms_shortcuts',
      'Shortcuts & Automations',
      channelDescription: 'Notifications for command execution from shortcuts and automations',
      importance: Importance.high,
      priority: Priority.high,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: false,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final title = result.success ? 'Command Executed' : 'Command Failed';
    final body = result.response ?? result.message;

    // The command has already run: a notification that cannot be shown must not
    // become an error, or the caller would send it again.
    try {
      await _notificationsPlugin!.show(
        id: DateTime.now().millisecondsSinceEpoch % 100000, // Generate unique ID
        title: title,
        body: body,
        notificationDetails: notificationDetails,
      );
    } catch (e) {
      appLog('ShortcutsChannel: Showing the result failed: $e');
      return;
    }

    appLog('ShortcutsChannel: Showed notification - $title: $body');
  }

  /// Executes a command from a deep link, i.e. not via the MethodChannel.
  static Future<CommandExecutionResult> executeCommandFromDeepLink({
    String? vehicleId,
    String? commandName,
    String? commandString,
    String? pin,
    Future<String?> Function()? onPinRequired,
    void Function(CommandExecutionStage stage)? onProgress,
  }) async {
    if (_commandService == null) {
      return CommandExecutionResult(
        success: false,
        message: 'ShortcutsChannel not initialized',
      );
    }

    final result = await _commandService!.executeCommand(
      vehicleId: vehicleId,
      commandName: commandName,
      commandString: commandString,
      pin: pin,
      onPinRequired: onPinRequired,
      onProgress: onProgress,
    );

    await _showResultNotification(result);

    return result;
  }
}
