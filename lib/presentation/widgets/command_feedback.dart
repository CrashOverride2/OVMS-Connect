import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/command_execution_service.dart';
import 'package:ovms_connect/core/services/ovms_command_channel.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// Waits for the module's answer to a command and reports it when the command
/// was not carried out (a lock refused for a wrong PIN); silent on success.
///
/// Call it in the same step `sendCommand` returned [requestId] in, or the
/// answer can arrive before anyone listens. [messenger] is taken beforehand
/// because the sending screen may be gone by then.
Future<void> reportCommandOutcome({
  required ScaffoldMessengerState messenger,
  required AppLocalizations l10n,
  required OvmsDataProvider provider,
  required String requestId,
  required String commandName,
}) async {
  final reply = await OvmsCommandChannel(
    send: provider.sendCommand,
    responses: provider.consoleResponses,
    logLabel: 'CommandFeedback',
  ).awaitResponse(requestId);
  if (reply != null && !CommandExecutionService.isRefusal(reply)) return;
  if (!messenger.mounted) return;
  messenger.showSnackBar(SnackBar(
    content: Text(reply == null
        ? l10n.commands_snackbar_noReply(commandName)
        : l10n.commands_snackbar_refused(
            commandName, reply.trim().split('\n').first.trim())),
    backgroundColor: reply == null ? AppColors.warning : AppColors.danger,
    duration: const Duration(seconds: 6),
  ));
}
