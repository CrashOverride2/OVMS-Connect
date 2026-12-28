import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// Localized, actionable text for a failed API call. Anything that is not an
/// [OvmsApiException] gets the generic bad-response text, so `e.toString()`
/// never reaches the UI.
String localizeApiError(AppLocalizations l10n, Object? error) {
  if (error is! OvmsApiException) return l10n.apiError_badResponse;
  return switch (error.kind) {
    OvmsApiErrorKind.notConfigured => l10n.apiError_notConfigured,
    OvmsApiErrorKind.network => l10n.apiError_network,
    OvmsApiErrorKind.timeout => l10n.apiError_timeout,
    OvmsApiErrorKind.unauthorized => l10n.apiError_unauthorized,
    OvmsApiErrorKind.notFound => l10n.apiError_notFound,
    OvmsApiErrorKind.server =>
      l10n.apiError_server(error.statusCode?.toString() ?? '—'),
    // Faults on our side: generic wording, the detail is in the log.
    OvmsApiErrorKind.badResponse ||
    OvmsApiErrorKind.unknown =>
      l10n.apiError_badResponse,
  };
}

/// Failure state for a screen backed by the OVMS REST APIs, distinct from its
/// empty state and with a retry.
class ApiErrorView extends StatelessWidget {
  const ApiErrorView({
    super.key,
    required this.error,
    this.onRetry,
  });

  final Object? error;

  /// Shown as a retry button. Omitted for failures that cannot resolve
  /// themselves, unless the caller passes one anyway.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isAuth =
        error is OvmsApiException &&
        (error as OvmsApiException).kind == OvmsApiErrorKind.unauthorized;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isAuth ? Icons.key_off_outlined : Icons.cloud_off_outlined,
              size: 44,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: 14),
            Text(
              localizeApiError(l10n, error),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(l10n.apiError_retry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
