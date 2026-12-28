import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/services/command_execution_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// Drives [CommandExecutionProgressDialog] from the code running the command.
///
/// The owner passes it to [showCommandExecutionProgressDialog], reports the
/// stages of [CommandExecutionService.executeCommand] and ends with [finish].
/// Mutators are no-ops after dispose, as a command can outlive its dialog.
class CommandProgressController extends ChangeNotifier {
  CommandExecutionStage _stage = CommandExecutionStage.preparing;
  CommandExecutionResult? _result;
  bool _closeRequested = false;
  bool _disposed = false;

  CommandExecutionStage get stage => _stage;

  /// Null while the command is still running.
  CommandExecutionResult? get result => _result;

  bool get closeRequested => _closeRequested;

  void report(CommandExecutionStage stage) {
    if (_disposed || _result != null || _stage == stage) return;
    _stage = stage;
    notifyListeners();
  }

  /// Replaces the spinner with the outcome.
  void finish(CommandExecutionResult result) {
    if (_disposed) return;
    _result = result;
    notifyListeners();
  }

  /// Asks the dialog to dismiss itself, for a caller that minimises the app
  /// right after (`background=true`).
  void close() {
    if (_disposed || _closeRequested) return;
    _closeRequested = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Progress of a command started by a shortcut, home screen widget or
/// automation: names the vehicle and the command and follows the run through
/// connecting, switching vehicle, sending and waiting.
class CommandExecutionProgressDialog extends StatefulWidget {
  final CommandProgressController controller;
  final String? vehicleId;
  final String commandLabel;

  const CommandExecutionProgressDialog({
    super.key,
    required this.controller,
    required this.vehicleId,
    required this.commandLabel,
  });

  @override
  State<CommandExecutionProgressDialog> createState() =>
      _CommandExecutionProgressDialogState();
}

class _CommandExecutionProgressDialogState
    extends State<CommandExecutionProgressDialog> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (widget.controller.closeRequested) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {});
  }

  String _stageLabel(AppLocalizations l10n) {
    switch (widget.controller.stage) {
      case CommandExecutionStage.preparing:
        return l10n.commandProgress_preparing;
      case CommandExecutionStage.connecting:
        return l10n.commandProgress_connecting;
      case CommandExecutionStage.switchingVehicle:
        return l10n.commandProgress_switchingVehicle;
      case CommandExecutionStage.sending:
        return l10n.commandProgress_sending;
      case CommandExecutionStage.awaitingResponse:
        return l10n.commandProgress_awaitingResponse;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final result = widget.controller.result;
    final done = result != null;

    // Back only works once there is an outcome.
    return PopScope(
      canPop: done,
      child: AlertDialog(
        icon: done
            ? Icon(
                result.success ? Icons.check_circle_outline : Icons.error_outline,
                color: result.success ? AppColors.success : AppColors.danger,
              )
            : SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: AppColors.accentPrimary,
                ),
              ),
        title: Text(
          done
              ? (result.success
                  ? l10n.commandProgress_successTitle
                  : l10n.commandProgress_failedTitle)
              : l10n.commandProgress_title,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.vehicleId != null && widget.vehicleId!.isNotEmpty)
              _DetailRow(
                label: l10n.deepLink_confirmVehicle,
                value: widget.vehicleId!,
              ),
            if (widget.commandLabel.isNotEmpty)
              _DetailRow(
                label: l10n.deepLink_confirmCommand,
                value: widget.commandLabel,
              ),
            const SizedBox(height: 12),
            if (!done)
              Text(
                _stageLabel(l10n),
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: AppColors.textSecondary),
              )
            else
              _ResultBody(result: result),
          ],
        ),
        actions: [
          if (done)
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commandProgress_dismiss),
            ),
        ],
      ),
    );
  }
}

/// The module's answer, or the reason there is none. Both come unlocalised
/// from [CommandExecutionService], as in the result notification.
class _ResultBody extends StatelessWidget {
  final CommandExecutionResult result;

  const _ResultBody({required this.result});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final response = result.response?.trim();
    final text = (response != null && response.isNotEmpty)
        ? response
        : (result.success ? l10n.commandProgress_noResponse : result.message);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SelectableText(
        text,
        style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'RobotoMono'),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: AppColors.textTertiary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontFamily: 'RobotoMono'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the progress dialog for a command that is about to run.
///
/// Completes when the dialog leaves the screen, by the user or by
/// [CommandProgressController.close]. Callers await the command, not this.
Future<void> showCommandExecutionProgressDialog(
  BuildContext context, {
  required CommandProgressController controller,
  required String? vehicleId,
  required String commandLabel,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => CommandExecutionProgressDialog(
      controller: controller,
      vehicleId: vehicleId,
      commandLabel: commandLabel,
    ),
  );
}
