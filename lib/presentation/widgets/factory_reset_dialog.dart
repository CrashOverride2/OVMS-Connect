import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/app_restart.dart';
import 'package:ovms_connect/core/services/factory_reset_service.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/restart_notice.dart';

/// Asks, then wipes the app and terminates the process. The progress dialog
/// cannot be dismissed: the wipe writes five stores in a fixed order, and
/// leaving midway would give a half-reset app.
Future<void> confirmAndRunFactoryReset(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.factoryReset_confirmTitle),
      content: Text(l10n.factoryReset_confirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.common_cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: AppColors.textPrimary,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.factoryReset_confirmAction),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final provider = context.read<OvmsDataProvider>();
  final notifications = context.read<NotificationService>();
  final prefs = await SharedPreferences.getInstance();
  if (!context.mounted) return;

  // Not awaited: this dialog never pops on its own; `exitProcess` below takes
  // it down.
  BuildContext? progressContext;
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      progressContext = dialogContext;
      return PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(
                  width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 16),
              Expanded(child: Text(l10n.factoryReset_running)),
            ],
          ),
        ),
      );
    },
  ));

  await FactoryResetService.run(
    provider: provider,
    notifications: notifications,
    prefs: prefs,
    // Three seconds of closing notice before the process ends; the stores are
    // already wiped by then.
    exitProcess: () async {
      final dialog = progressContext;
      if (dialog != null && dialog.mounted) Navigator.of(dialog).pop();
      if (!context.mounted) return AppRestart.quit();
      await quitAppWithNotice(context);
    },
  );
}
