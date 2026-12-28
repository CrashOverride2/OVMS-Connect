import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/services/app_restart.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// How long the notice stands before the process ends.
const Duration restartNoticeDuration = Duration(seconds: 3);

/// Ends the process after a non-dismissible notice of [restartNoticeDuration].
///
/// [AppRestart] ends the process at once, which on iOS looks like a crash. The
/// wording follows the platform: a relaunch, "open it again", or a plain
/// "closes now" for the factory reset. Shown on the root navigator to cover a
/// tablet pane too. [end] is the seam for tests.
Future<void> endProcessWithNotice(
  BuildContext context, {
  required bool quit,
  @visibleForTesting Future<void> Function()? end,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final message = quit
      ? l10n.restart_noticeClose
      : AppRestart.supportsRelaunch
          ? l10n.restart_noticeRestart
          : l10n.restart_noticeQuitIos;

  // Not awaited: the process ends under it, so it never pops.
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 16),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  ));

  await Future<void>.delayed(restartNoticeDuration);
  await (end ?? (quit ? AppRestart.quit : AppRestart.restart))();
}

/// Restarts the app after the notice; see [endProcessWithNotice].
Future<void> restartAppWithNotice(BuildContext context) =>
    endProcessWithNotice(context, quit: false);

/// Ends the app after the notice; see [endProcessWithNotice].
Future<void> quitAppWithNotice(BuildContext context) =>
    endProcessWithNotice(context, quit: true);
