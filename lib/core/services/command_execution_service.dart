import 'dart:async';
import 'package:ovms_connect/core/models/custom_command.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart'
    show containsShellControlCharacter, looksLikeShellError;
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/services/ovms_command_channel.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/services/shortcut_token_service.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// The step [CommandExecutionService.executeCommand] is on, reported because a
/// run can take close to a minute (three connection attempts, a vehicle switch,
/// a 30 s response wait); shown by `CommandExecutionProgressDialog`.
enum CommandExecutionStage {
  preparing,

  connecting,

  /// Switching to the vehicle named by the caller and resubscribing.
  switchingVehicle,

  sending,

  /// Command is out, waiting for the module to answer.
  awaitingResponse,
}

/// Result of a command run from a shortcut or automation.
class CommandExecutionResult {
  final bool success;
  final String message;
  final String? response;

  CommandExecutionResult({
    required this.success,
    required this.message,
    this.response,
  });
}

/// Executes OVMS commands without UI context, for iOS Shortcuts, Android
/// intents and deep links.
class CommandExecutionService {
  final OvmsDataProvider _provider;

  CommandExecutionService(this._provider);

  /// How long the module may take to answer. Given to the sender too, which
  /// otherwise drops the reply after its own shorter default.
  static const Duration replyTimeout = Duration(seconds: 30);

  late final OvmsCommandChannel _channel = OvmsCommandChannel(
    responses: _provider.consoleResponses,
    send: _provider.sendCommand,
    activeVehicleId: () => _provider.activeVehicle?.id,
    logLabel: 'CommandExecutionService',
  );

  /// Runs the custom command [commandName], or the raw [commandString].
  ///
  /// [vehicleId] defaults to the active vehicle. [onPinRequired] asks for a
  /// missing [pin], so no caller has to embed it in a deep-link URL (browser
  /// history, system logs); null fails the command. [onProgress] is called on
  /// every [CommandExecutionStage] change.
  Future<CommandExecutionResult> executeCommand({
    String? vehicleId,
    String? commandName,
    String? commandString,
    String? pin,
    Future<String?> Function()? onPinRequired,
    void Function(CommandExecutionStage stage)? onProgress,
  }) async {
    try {
      if (commandName == null && commandString == null) {
        return CommandExecutionResult(
          success: false,
          message: 'Either commandName or commandString must be provided',
        );
      }

      // The module's line editor reads `\n` as Enter, inside quotes too: a
      // command or PIN with a line break would run further, unseen commands.
      if (containsShellControlCharacter(commandString ?? '') ||
          containsShellControlCharacter(pin ?? '')) {
        appLog('CommandExecutionService: refused a command with a control character');
        return CommandExecutionResult(
          success: false,
          message: controlCharacterRefusal,
        );
      }

      // On a cold start vehicles, account name and custom commands are still
      // loading; without this wait a run fails as "not configured" or "not
      // found". Bounded, so a hanging start still ends in an answer.
      await _provider.initializationComplete
          .timeout(const Duration(seconds: 10), onTimeout: () {});
      // Extra settling time for cold starts from external automation apps.
      await Future.delayed(const Duration(milliseconds: 500));

      // A command that names no car is for the one active now; the user may
      // pick another during the connect, and the check before sending refuses.
      final askedForVehicleId = _provider.activeVehicle?.id;

      if (_provider.connectionStatus != OvmsMqttState.connected) {
        onProgress?.call(CommandExecutionStage.connecting);
      }
      final connectionResult = await _ensureConnection();
      if (!connectionResult.success) {
        return connectionResult;
      }

      if (vehicleId != null && vehicleId.isNotEmpty) {
        onProgress?.call(CommandExecutionStage.switchingVehicle);
        final switchResult = await _switchVehicle(vehicleId);
        if (!switchResult.success) {
          return switchResult;
        }

        // Critical: the old vehicle's topics must be unsubscribed and the new
        // one's subscribed before the command goes out.
        appLog('CommandExecutionService: Waiting for MQTT topics to update after vehicle switch...');
        await Future.delayed(const Duration(milliseconds: 2000));
      }

      if (_provider.activeVehicle == null || _provider.activeVehicle!.id.isEmpty) {
        return CommandExecutionResult(
          success: false,
          message: 'No active vehicle selected',
        );
      }

      // The command is for the car named, or active when it was asked for,
      // never for whichever is active after the waits and the PIN prompt.
      final targetVehicleId = (vehicleId != null && vehicleId.isNotEmpty)
          ? vehicleId
          : (askedForVehicleId ?? _provider.activeVehicle!.id);

      String finalCommandString;
      bool needsPin = false;
      // The PIN appended below, kept apart so the logs can leave it out.
      String? appendedPin;

      if (commandName != null) {
        final customCommand = _findCustomCommandByName(commandName);
        if (customCommand == null) {
          return CommandExecutionResult(
            success: false,
            message: 'Custom command "$commandName" not found',
          );
        }
        finalCommandString = customCommand.commandString;
        needsPin = customCommand.needsPin;
      } else {
        finalCommandString = commandString!;
        // Lock/Unlock/Valet shortcuts and the iOS intents pass the bare verb;
        // the module does nothing without the PIN.
        needsPin = isPinCommand(finalCommandString);
      }

      if (needsPin) {
        var effectivePin = pin;
        if ((effectivePin == null || effectivePin.isEmpty) &&
            onPinRequired != null) {
          effectivePin = await onPinRequired();
        }
        if (effectivePin == null || effectivePin.isEmpty) {
          // Nobody could be asked (app not on screen). The message says what to
          // do: it is all the user gets to see.
          return CommandExecutionResult(
            success: false,
            message: 'This command requires a PIN. Add the PIN to the '
                'shortcut, or run it with the app open.',
          );
        }
        // One argument only: neither the shortcut's signature nor the
        // confirmation covers the PIN.
        effectivePin = effectivePin.trim();
        if (effectivePin.isEmpty || effectivePin.contains(RegExp(r'\s'))) {
          return CommandExecutionResult(
            success: false,
            message: 'The PIN must not contain spaces; nothing was sent.',
          );
        }
        finalCommandString = '$finalCommandString $effectivePin';
        appendedPin = effectivePin;
      }

      // Checked again on the final text: a custom command or a prompted PIN
      // may contain one too.
      if (containsShellControlCharacter(finalCommandString)) {
        appLog('CommandExecutionService: refused a command with a control character');
        return CommandExecutionResult(
          success: false,
          message: controlCharacterRefusal,
        );
      }

      if (_provider.activeVehicle?.id != targetVehicleId) {
        return CommandExecutionResult(
          success: false,
          message: 'The active vehicle changed before the command was sent; '
              'nothing was sent.',
        );
      }

      appLog('CommandExecutionService: Executing command "${redactShellCommand(finalCommandString, pin: appendedPin)}" on vehicle $targetVehicleId');

      onProgress?.call(CommandExecutionStage.sending);
      final requestId =
          await _provider.sendCommand(finalCommandString,
              pin: appendedPin, timeout: replyTimeout);

      if (requestId == null) {
        return CommandExecutionResult(
          success: false,
          message: 'Failed to send command',
        );
      }

      onProgress?.call(CommandExecutionStage.awaitingResponse);
      final response = await _waitForResponse(requestId);

      // Siri, the notification and the progress dialog report "done" on success
      // alone, so silence and a refusal must fail here, or a car is reported
      // locked that is not.
      if (response == null) {
        return CommandExecutionResult(
          success: false,
          message: 'Command timed out - the vehicle may not have responded. '
              'Please try again.',
        );
      }
      if (isRefusal(response)) {
        // The module's own words: Siri reads the message out.
        return CommandExecutionResult(
          success: false,
          message: response.trim(),
          response: response.trim(),
        );
      }
      return CommandExecutionResult(
        success: true,
        message: 'Command executed successfully',
        response: response.isEmpty ? 'No response' : response,
      );

    } catch (e) {
      appLog('CommandExecutionService: Error executing command: $e');
      return CommandExecutionResult(
        success: false,
        message: 'Error executing command: $e',
      );
    }
  }

  /// Connects if needed, with up to three attempts.
  Future<CommandExecutionResult> _ensureConnection() async {
    if (_provider.connectionStatus == OvmsMqttState.connected) {
      appLog('CommandExecutionService: Already connected');
      return CommandExecutionResult(success: true, message: 'Already connected');
    }

    // The account name is needed for MQTT topics only: not on a V2 server, nor
    // for a car with its own topic path.
    if (_provider.ovmsUsername.isEmpty &&
        ServerProfile.kind.value != ServerKind.v2 &&
        (_provider.activeVehicle?.customTopicPath ?? '').isEmpty) {
      return CommandExecutionResult(
        success: false,
        message: 'MQTT connection not configured. Please open the app and configure connection settings.',
      );
    }

    appLog('CommandExecutionService: Not connected, attempting to connect...');

    for (int attempt = 1; attempt <= 3; attempt++) {
      appLog('CommandExecutionService: Connection attempt $attempt/3');

      try {
        if (_provider.connectionStatus == OvmsMqttState.connecting) {
          appLog('CommandExecutionService: Already connecting, waiting...');
        } else {
          await _provider.connectFromSavedSettings();
        }

        final timeout = Duration(seconds: 10 + (attempt * 5)); // 15s, 20s, 25s
        appLog('CommandExecutionService: Waiting for connection (timeout: ${timeout.inSeconds}s)...');

        final connected = await _waitForConnection(timeout: timeout);

        if (connected) {
          appLog('CommandExecutionService: Connected successfully on attempt $attempt');
          return CommandExecutionResult(success: true, message: 'Connected successfully');
        } else {
          appLog('CommandExecutionService: Connection timeout on attempt $attempt');

          if (attempt < 3) {
            await Future.delayed(Duration(seconds: 2));
          }
        }
      } catch (e) {
        appLog('CommandExecutionService: Connection error on attempt $attempt: $e');

        if (attempt < 3) {
          await Future.delayed(Duration(seconds: 2));
        }
      }
    }

    return CommandExecutionResult(
      success: false,
      message: 'Connection failed after 3 attempts. Please check your network and try again.',
    );
  }

  Future<bool> _waitForConnection({Duration timeout = const Duration(seconds: 10)}) async {
    final completer = Completer<bool>();
    Timer? timeoutTimer;

    void checkConnection() {
      if (_provider.connectionStatus == OvmsMqttState.connected) {
        if (!completer.isCompleted) {
          timeoutTimer?.cancel();
          completer.complete(true);
        }
      }
    }

    _provider.addListener(checkConnection);

    timeoutTimer = Timer(timeout, () {
      if (!completer.isCompleted) {
        _provider.removeListener(checkConnection);
        completer.complete(false);
      }
    });

    // It may already be connected, and then no change is notified.
    checkConnection();

    final result = await completer.future;
    _provider.removeListener(checkConnection);
    return result;
  }

  Future<CommandExecutionResult> _switchVehicle(String vehicleId) async {
    final vehicle = _provider.savedVehicles.where((v) => v.id == vehicleId).firstOrNull;

    if (vehicle == null) {
      return CommandExecutionResult(
        success: false,
        message: 'Vehicle "$vehicleId" not found in your vehicle list',
      );
    }

    // A newer switch (a tap in the app meanwhile) replaces this one and returns
    // normally: fail then, or the command and its PIN go to the other car.
    appLog('CommandExecutionService: Switching to vehicle $vehicleId');
    final switched = await _provider.setActiveVehicle(vehicle);
    if (!switched || _provider.activeVehicle?.id != vehicleId) {
      return CommandExecutionResult(
        success: false,
        message: 'Could not switch to vehicle "$vehicleId": another vehicle '
            'was selected meanwhile',
      );
    }

    return CommandExecutionResult(success: true, message: 'Switched to vehicle $vehicleId');
  }

  /// Message for a command refused by [containsShellControlCharacter].
  static const String controlCharacterRefusal =
      'The command contains a line break or another control character; '
      'nothing was sent.';

  CustomCommand? _findCustomCommandByName(String name) =>
      findCustomCommandByName(_provider.customCommands, name);

  /// Finds a custom command by name: case-insensitive, first match. The only
  /// lookup, so the command a shortcut's signature is checked against is the
  /// one that runs.
  static CustomCommand? findCustomCommandByName(
      Iterable<CustomCommand> commands, String name) {
    final wanted = name.toLowerCase();
    for (final command in commands) {
      if (command.name.toLowerCase() == wanted) return command;
    }
    return null;
  }

  /// The command text a link would run, as [executeCommand] picks it, without
  /// the PIN; null when no custom command has that name.
  static String? commandTextForLink({
    required String? commandName,
    required String? commandString,
    required Iterable<CustomCommand> customCommands,
  }) {
    if (commandName != null) {
      return findCustomCommandByName(customCommands, commandName)
          ?.commandString;
    }
    return commandString;
  }

  /// Whether an `ovmsconnect://execute` link's [params] carry this install's
  /// signature over vehicle, command name and command text, and may run without
  /// confirmation. A bare shortcut token (`token=`) proves nothing.
  static Future<bool> isSignedLink(
    Map<String, String> params,
    Iterable<CustomCommand> customCommands,
  ) async {
    final signature = params[ShortcutTokenService.signatureParameter];
    if (signature == null || signature.isEmpty) return false;
    final commandName = params['commandName'];
    final command = commandTextForLink(
      commandName: commandName,
      commandString: params['command'],
      customCommands: customCommands,
    );
    if (command == null) return false;
    return ShortcutTokenService.verify(
      signature,
      vehicleId: params['vehicle'],
      commandName: commandName,
      command: command,
    );
  }

  /// Verbs that need a PIN, exactly as the app's buttons send them. Text that
  /// already has an argument is left alone.
  static const Set<String> _pinCommands = {
    'lock',
    'unlock',
    'valet',
    'valet on',
    'valet off',
    'unvalet',
  };

  /// Whether [command] is a bare lock, unlock or valet verb, which the module
  /// only carries out with a PIN.
  static bool isPinCommand(String command) => _pinCommands.contains(
      command.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' '));

  /// Whether the module's [reply] is an error line or the usage text. Only the
  /// first line counts: later lines may be output that contains "Error".
  static bool isRefusal(String reply) {
    final first = reply.trimLeft().split('\n').first;
    return looksLikeShellError(first) || first.startsWith('Usage:');
  }

  /// Waits for the command's response; null when none came.
  Future<String?> _waitForResponse(String requestId, {Duration timeout = replyTimeout}) async {
    appLog('CommandExecutionService: Waiting for response to request $requestId (timeout: ${timeout.inSeconds}s)');

    final response = await _channel.awaitResponse(requestId, timeout: timeout);
    if (response != null) {
      appLog('CommandExecutionService: Received response for request $requestId');
    }
    return response;
  }
}
