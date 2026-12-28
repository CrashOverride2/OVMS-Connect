import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/api/charge_log_api_service.dart';
import 'package:ovms_connect/core/api/karto_api_service.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// Background of a row swiped away to delete, shared by the trip list, the
/// charge log list and the timeline. [margin] matches the card above it.
class DeleteSwipeBackground extends StatelessWidget {
  const DeleteSwipeBackground({
    super.key,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 20),
      margin: margin,
      decoration: BoxDecoration(
        color: scheme.error,
        borderRadius: BorderRadius.circular(12),
      ),
      // The scheme's own pairing stays legible on a custom danger color.
      child: Icon(Icons.delete_outline, color: scheme.onError, size: 28),
    );
  }
}

/// Asks before a swiped row is deleted. True only for an explicit yes.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.serverSettings_cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error),
          child: Text(l10n.vehicleManagement_delete),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// How the delete behind a swipe ended.
enum SwipeDeleteOutcome {
  /// Deleted, or already gone (deleted on another device or list). Only a 404
  /// whose `detail` is the handler's own counts as gone: an unrouted path or a
  /// proxy answers 404 too.
  deleted,

  /// Refused (409): the server is still recording this charge.
  recording,

  /// Anything else; the row goes back.
  failed,
}

/// Sends [request], the delete of a row the swipe has already removed, and
/// says how it ended.
///
/// Any outcome but [SwipeDeleteOutcome.deleted] has awaited
/// [untilSwipedRowRemoved], so the row can be put back at once. [what] names
/// the row in the log; [goneDetails] are the server's "not there" `detail`s
/// ([KartoApiService.tripGoneDetails], [ChargeLogApiService.chargeGoneDetails]).
Future<SwipeDeleteOutcome> deleteSwipedRow(
    String what, Future<void> Function() request,
    {required Set<String> goneDetails}) async {
  try {
    await request();
    return SwipeDeleteOutcome.deleted;
  } catch (e) {
    appLog('$what could not be deleted: $e');
    final outcome = switch (e) {
      OvmsApiException(kind: OvmsApiErrorKind.notFound, :final detail)
          when goneDetails.contains(detail) =>
        SwipeDeleteOutcome.deleted,
      OvmsApiException(statusCode: 409) => SwipeDeleteOutcome.recording,
      _ => SwipeDeleteOutcome.failed,
    };
    if (outcome != SwipeDeleteOutcome.deleted) await untilSwipedRowRemoved();
    return outcome;
  }
}

/// Waits for the frame that removes a swiped row before a failed delete puts
/// it back. `onDismissed` runs in an animation tick, so a delete failing at
/// once would restore the row in the same frame, under the same key as its
/// dismissed [Dismissible]: an assertion in debug, a collapsed row in release.
///
/// Does not wait in the background, where no frame is drawn until the app
/// returns; the swipe's own frame was built before the app could leave.
Future<void> untilSwipedRowRemoved() {
  final binding = WidgetsBinding.instance;
  return binding.framesEnabled ? binding.endOfFrame : Future<void>.value();
}
