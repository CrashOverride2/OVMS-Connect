import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

class NotificationsSettingsScreen extends StatefulWidget {
  static const notificationsSection = 'notifications';

  final String? initialSection;

  const NotificationsSettingsScreen({super.key, this.initialSection});

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> {
  final GlobalKey _scrollViewKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    NotificationsSettingsScreen.notificationsSection: GlobalKey(),
  };

  String? _highlightedSection;
  bool _initialFocusApplied = false;

  // Resolved once in initState (Android only).
  String? _detectedDistributorName;

  @override
  void initState() {
    super.initState();
    _scheduleInitialSectionFocus();
    if (Platform.isAndroid) {
      _detectDistributor();
    }
  }

  Future<void> _detectDistributor() async {
    final provider = context.read<OvmsDataProvider>();
    final name =
        await provider.notificationService.getInstalledUnifiedPushDistributorName();
    if (mounted) {
      setState(() {
        _detectedDistributorName = name;
      });
    }
  }

  void _tryFocusInitialSection() {
    final target = widget.initialSection;
    if (_initialFocusApplied || target == null) return;
    final key = _sectionKeys[target];
    if (key?.currentContext == null) return;
    _focusSection(target);
  }

  Future<void> _focusSection(String sectionId) async {
    final key = _sectionKeys[sectionId];
    final targetContext = key?.currentContext;
    if (targetContext == null) return;

    if (mounted) setState(() => _highlightedSection = sectionId);
    await _scrollToSection(targetContext);
    _initialFocusApplied = true;

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _highlightedSection == sectionId) {
        setState(() => _highlightedSection = null);
      }
    });
  }

  Future<void> _scrollToSection(BuildContext targetContext) async {
    if (!_scrollController.hasClients) return;
    final renderObject = targetContext.findRenderObject();
    if (renderObject == null) return;
    final viewport = RenderAbstractViewport.of(renderObject);
    final targetOffset =
        viewport.getOffsetToReveal(renderObject, 0.12).offset;
    final clampedOffset = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    await _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _scheduleInitialSectionFocus() {
    for (final delay in const [
      Duration(milliseconds: 0),
      Duration(milliseconds: 120),
      Duration(milliseconds: 320),
      Duration(milliseconds: 650),
      Duration(milliseconds: 1000),
      Duration(milliseconds: 1400),
    ]) {
      Future.delayed(delay, () {
        if (!mounted || _initialFocusApplied) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryFocusInitialSection();
        });
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialFocusApplied && widget.initialSection != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tryFocusInitialSection();
      });
    }
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.generalAppSettings_sectionNotificationsTitle,
          style: theme.appBarTheme.titleTextStyle,
        ),
      ),
      body: SafeArea(
        bottom: true,
        child: SingleChildScrollView(
          key: _scrollViewKey,
          controller: _scrollController,
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              children: [
                Selector2<AppSettingsProvider, OvmsDataProvider,
                    (bool, String, UpRegistrationStatus, UpRegistrationStatus)>(
                  selector: (_, settings, data) => (
                    settings.pushNotificationsEnabled,
                    data.activePushServiceName,
                    data.upRegistrationStatus,
                    data.fcmRegistrationStatus,
                  ),
                  builder: (ctx, values, _) =>
                      _buildNotificationSettingsSection(
                          ctx, values.$1, values.$2, values.$3, values.$4),
                ),
                const SizedBox(height: 280),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _wrapSectionCard({required String sectionId, required Widget child}) {
    final theme = Theme.of(context);
    final highlighted = _highlightedSection == sectionId;
    return AnimatedContainer(
      key: _sectionKeys[sectionId],
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: highlighted
            ? theme.colorScheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: highlighted
            ? Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.45),
                width: 1.3,
              )
            : null,
      ),
      child: child,
    );
  }

  Widget _buildNotificationSettingsSection(
      BuildContext context,
      bool enabled,
      String serviceName,
      UpRegistrationStatus upStatus,
      UpRegistrationStatus fcmStatus) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final settings = context.read<AppSettingsProvider>();
    final provider = context.read<OvmsDataProvider>();

    final bool hasUpDistributor = Platform.isAndroid &&
        (_detectedDistributorName != null ||
            upStatus != UpRegistrationStatus.unknown);

    // Prefer the live-detected name over the last registration's service name.
    final String distributorDisplayName =
        _detectedDistributorName ?? (hasUpDistributor ? serviceName : '');

    // UnifiedPush status when a distributor is active, FCM/APNs otherwise.
    final UpRegistrationStatus activeStatus =
        hasUpDistributor ? upStatus : fcmStatus;

    final bool registrationPending =
        upStatus == UpRegistrationStatus.pending ||
            fcmStatus == UpRegistrationStatus.pending;

    return _wrapSectionCard(
      sectionId: NotificationsSettingsScreen.notificationsSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.settings_pushNotifications_title,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.notifications_outlined),
                title: Text(l10n.settings_pushNotifications_enabled),
                subtitle:
                    Text(l10n.settings_pushNotifications_enabledDescription),
                value: enabled,
                onChanged: (value) =>
                    settings.setPushNotificationsEnabled(value),
              ),
              if (enabled) ...[
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cloud_outlined),
                  title: Text(l10n.settings_pushNotifications_service),
                  trailing:
                      Text(serviceName, style: theme.textTheme.bodyMedium),
                ),
                if (Platform.isAndroid && distributorDisplayName.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.hub_outlined),
                    title: Text(l10n.settings_pushNotifications_distributor),
                    trailing: Text(distributorDisplayName,
                        style: theme.textTheme.bodyMedium),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _registrationStatusIcon(activeStatus, theme),
                  title:
                      Text(l10n.settings_pushNotifications_registrationStatus),
                  trailing: Text(
                    _registrationStatusLabel(activeStatus, l10n),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: _registrationStatusColor(activeStatus, theme),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    icon: registrationPending
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.primary,
                            ),
                          )
                        : const Icon(Icons.refresh, size: 18),
                    label: Text(l10n.settings_pushNotifications_reregister),
                    onPressed: registrationPending
                        ? null
                        : () => provider.forceReregisterPush(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Icon _registrationStatusIcon(
      UpRegistrationStatus status, ThemeData theme) {
    switch (status) {
      case UpRegistrationStatus.registered:
        return Icon(Icons.check_circle_outline,
            color: theme.colorScheme.primary);
      case UpRegistrationStatus.failed:
        return Icon(Icons.error_outline, color: theme.colorScheme.error);
      case UpRegistrationStatus.pending:
        return Icon(Icons.hourglass_top_outlined,
            color: theme.colorScheme.tertiary);
      case UpRegistrationStatus.unknown:
        return Icon(Icons.help_outline,
            color: theme.colorScheme.onSurfaceVariant);
    }
  }

  Color _registrationStatusColor(
      UpRegistrationStatus status, ThemeData theme) {
    switch (status) {
      case UpRegistrationStatus.registered:
        return theme.colorScheme.primary;
      case UpRegistrationStatus.failed:
        return theme.colorScheme.error;
      case UpRegistrationStatus.pending:
        return theme.colorScheme.tertiary;
      case UpRegistrationStatus.unknown:
        return theme.colorScheme.onSurfaceVariant;
    }
  }

  String _registrationStatusLabel(
      UpRegistrationStatus status, AppLocalizations l10n) {
    switch (status) {
      case UpRegistrationStatus.registered:
        return l10n.settings_pushNotifications_statusRegistered;
      case UpRegistrationStatus.failed:
        return l10n.settings_pushNotifications_statusFailed;
      case UpRegistrationStatus.pending:
        return l10n.settings_pushNotifications_statusPending;
      case UpRegistrationStatus.unknown:
        return l10n.settings_pushNotifications_statusUnknown;
    }
  }
}
