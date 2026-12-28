import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// The least distance (logical pixels) before the end of a paged list at which
/// its next page is asked for.
const double kLoadMoreMinExtent = 600;

/// Whether a paged list is close enough to its end to ask for the next page:
/// within one and a half screens, and never less than [kLoadMoreMinExtent], so
/// a fling does not run into the end and wait.
bool nearPagedListEnd(ScrollPosition position) =>
    position.extentAfter <
    math.max(kLoadMoreMinExtent, position.viewportDimension * 1.5);

/// The row under a paged list whose next page could not be read. Retried only
/// by its button; retrying on scroll would ask on every scroll event.
class LoadMoreFailedRow extends StatelessWidget {
  const LoadMoreFailedRow({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              l10n.timeline_loadMoreFailed,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: palette.textSecondary),
            ),
          ),
          TextButton(onPressed: onRetry, child: Text(l10n.apiError_retry)),
        ],
      ),
    );
  }
}
