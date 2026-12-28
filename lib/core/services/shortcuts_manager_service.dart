import 'dart:io';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import '../models/custom_command.dart';
import 'package:ovms_connect/core/services/command_execution_service.dart';
import 'package:ovms_connect/core/services/shortcut_token_service.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Creates Android home screen shortcuts and re-signs old ones.
class ShortcutsManagerService {
  static const MethodChannel _channel =
      MethodChannel('com.ovms.connect/shortcuts_manager');

  /// Whether this platform has home screen shortcuts. Replaceable for tests.
  @visibleForTesting
  static bool Function() isAndroid = () => Platform.isAndroid;

  /// The app's custom commands: a shortcut is signed over the command's text,
  /// not only its name (see [ShortcutTokenService]). Set by the app once the
  /// provider exists.
  static Iterable<CustomCommand> Function()? customCommandSource;

  /// Creates a home screen shortcut on Android. Fails on iOS, which has no
  /// programmatic shortcut creation; users add them in the Shortcuts app.
  static Future<ShortcutCreationResult> createHomeScreenShortcut({
    required String commandName,
    required String vehicleId,
    String? vehicleName,
    String? commandString,
    String? customCommandName,
    String? customCommandText,
    String? pin,
    String? iconCodepoint,
  }) async {
    if (!isAndroid()) {
      return ShortcutCreationResult(
        success: false,
        failure: ShortcutCreationFailure.unsupportedPlatform,
      );
    }

    try {
      // The vehicle name goes into both labels, so it is visible on the icon.
      final String labelWithVehicle = vehicleName != null && vehicleName.isNotEmpty
          ? '$commandName ($vehicleName)'
          : commandName;

      final Map<String, String> commandData = {
        'shortLabel': labelWithVehicle,
        'longLabel': labelWithVehicle,
        'vehicleId': vehicleId,
      };

      if (vehicleName != null && vehicleName.isNotEmpty) {
        commandData['vehicleName'] = vehicleName;
      }

      if (commandString != null && commandString.isNotEmpty) {
        commandData['commandString'] = commandString;
      }
      if (customCommandName != null && customCommandName.isNotEmpty) {
        commandData['commandName'] = customCommandName;
      }

      if (pin != null && pin.isNotEmpty) {
        commandData['pin'] = pin;
      }
      if (iconCodepoint != null && iconCodepoint.isNotEmpty) {
        commandData['iconCodepoint'] = iconCodepoint;
      }

      // The signature lets the shortcut run without confirmation. A custom
      // command whose text is unknown here gets none, and its shortcut asks.
      final custom = customCommandName != null && customCommandName.isNotEmpty;
      final signedCommand = custom
          ? customCommandText ?? _customCommandText(customCommandName)
          : commandData['commandString'];
      if (signedCommand != null) {
        commandData[ShortcutTokenService.signatureParameter] =
            await ShortcutTokenService.sign(
          vehicleId: vehicleId,
          commandName: custom ? customCommandName : null,
          command: signedCommand,
        );
      }

      final bool? result = await _channel.invokeMethod(
        'createHomeScreenShortcut',
        commandData,
      );

      if (result == true) {
        return ShortcutCreationResult(success: true);
      } else {
        return ShortcutCreationResult(
          success: false,
          failure: ShortcutCreationFailure.unknown,
        );
      }
    } on PlatformException catch (e) {
      appLog('Error creating home screen shortcut: ${e.code} ${e.message}');
      return ShortcutCreationResult(
        success: false,
        failure: switch (e.code) {
          'NOT_SUPPORTED' => ShortcutCreationFailure.deviceUnsupported,
          'INVALID_ARGUMENTS' => ShortcutCreationFailure.invalidArguments,
          _ => ShortcutCreationFailure.unknown,
        },
      );
    } catch (e) {
      appLog('Unexpected error creating shortcut: $e');
      return ShortcutCreationResult(
        success: false,
        failure: ShortcutCreationFailure.unknown,
      );
    }
  }

  /// Creates a shortcut from a [CustomCommand].
  static Future<ShortcutCreationResult> createShortcutFromCustomCommand({
    required CustomCommand command,
    required String vehicleId,
    String? vehicleName,
    String? pin,
  }) async {
    return createHomeScreenShortcut(
      commandName: command.name,
      vehicleId: vehicleId,
      vehicleName: vehicleName,
      customCommandName: command.name,
      customCommandText: command.commandString,
      commandString: null, // Custom commands use commandName, not commandString
      pin: pin ?? (command.needsPin ? '' : null), // Empty string prompts for PIN
      iconCodepoint: command.iconCodepointHex,
    );
  }

  /// Creates a shortcut from a predefined command.
  static Future<ShortcutCreationResult> createShortcutFromPredefinedCommand({
    required String commandLabel,
    required String commandString,
    required String vehicleId,
    String? vehicleName,
    String? pin,
    String? iconCodepoint,
  }) async {
    return createHomeScreenShortcut(
      commandName: commandLabel,
      vehicleId: vehicleId,
      vehicleName: vehicleName,
      commandString: commandString,
      customCommandName: null,
      pin: pin,
      iconCodepoint: iconCodepoint,
    );
  }

  /// Whether this platform has home screen shortcuts. Android below 8.0 has no
  /// pinned shortcuts and fails with
  /// [ShortcutCreationFailure.deviceUnsupported] on creation.
  static bool isSupported() {
    return Platform.isAndroid;
  }

  static String? _customCommandText(String name) {
    final commands = customCommandSource?.call();
    if (commands == null) return null;
    return CommandExecutionService.findCustomCommandByName(commands, name)
        ?.commandString;
  }

  /// Re-signs the command shortcuts made with the bare shortcut token, which no
  /// longer runs a link unasked.
  ///
  /// A link with this install's token gets a signature over its content; one
  /// with another token, or for a deleted custom command, only loses the token
  /// and asks from then on. Run on start, once [customCommands] are loaded.
  /// Returns how many links were rewritten.
  static Future<int> upgradeLegacyShortcuts(
      Iterable<CustomCommand> customCommands) async {
    if (!isAndroid()) return 0;
    final shortcuts = await _channel
        .invokeListMethod<Map<dynamic, dynamic>>('getShortcutLinks');
    if (shortcuts == null || shortcuts.isEmpty) return 0;

    final updates = <String, String>{};
    for (final shortcut in shortcuts) {
      final id = shortcut['id'];
      final link = shortcut['link'];
      if (id is! String || link is! String) continue;
      final uri = Uri.tryParse(link);
      if (uri == null) continue;
      final params = Map<String, String>.of(uri.queryParameters);
      final token = params.remove(ShortcutTokenService.legacyTokenParameter);
      if (token == null) continue;
      params.remove(ShortcutTokenService.signatureParameter);

      if (await ShortcutTokenService.isLegacyToken(token)) {
        final vehicleId = params['vehicle'];
        final commandName = params['commandName'];
        final command = CommandExecutionService.commandTextForLink(
          commandName: commandName,
          commandString: params['command'],
          customCommands: customCommands,
        );
        if (command != null) {
          params[ShortcutTokenService.signatureParameter] =
              await ShortcutTokenService.sign(
            vehicleId: vehicleId,
            commandName: commandName,
            command: command,
          );
        }
      }
      updates[id] = uri.replace(queryParameters: params).toString();
    }
    if (updates.isEmpty) return 0;

    await _channel.invokeMethod<int>('updateShortcutLinks', updates);
    appLog('ShortcutsManagerService: re-signed ${updates.length} shortcut link(s)');
    return updates.length;
  }
}

/// Why a shortcut was not created, for the screen to word. The platform's own
/// message goes to the log only.
enum ShortcutCreationFailure {
  /// Not Android: iOS has no programmatic home screen shortcuts.
  unsupportedPlatform,

  /// Android below 8.0, which has no pinned shortcuts.
  deviceUnsupported,
  invalidArguments,
  unknown,
}

class ShortcutCreationResult {
  final bool success;
  final ShortcutCreationFailure? failure;

  ShortcutCreationResult({
    required this.success,
    this.failure,
  });

  @override
  String toString() {
    if (success) {
      return 'ShortcutCreationResult(success: true)';
    } else {
      return 'ShortcutCreationResult(success: false, failure: $failure)';
    }
  }
}
