import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/api/pyovms_config_api_service.dart';
import 'package:ovms_connect/core/models/pyovms_config_models.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/pyovms_crash_logs_screen.dart';
import 'package:ovms_connect/presentation/screens/pyovms_data_logs_screen.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';

/// The PyOVMS server's settings for the active vehicle: optional services,
/// notification targets and uploaded records, as in the server's web UI but
/// reached with the app's API key.
///
/// Only reachable while a PyOVMS server is configured, but the server may not
/// know the vehicle: a locally added id was never registered there.
class PyovmsConfigScreen extends StatefulWidget {
  const PyovmsConfigScreen({super.key, this.api});

  /// Replaces the server connection in tests.
  @visibleForTesting
  final PyovmsConfigApiService? api;

  @override
  State<PyovmsConfigScreen> createState() => _PyovmsConfigScreenState();
}

class _PyovmsConfigScreenState extends State<PyovmsConfigScreen> {
  late final PyovmsConfigApiService _api =
      widget.api ?? PyovmsConfigApiService();

  bool _loading = true;
  Object? _loadError;

  /// Null while loading and when the server has no such vehicle; [_loading]
  /// tells the two apart.
  PyovmsVehicleConfig? _config;

  List<PushSubscriptionInfo> _subscriptions = const [];

  /// The module id the screen was loaded for, shown in the error message.
  String? _vehicleId;

  /// This installation's push registration id, as `NotificationService` registers
  /// it; marks its own row in the target list.
  String? _deviceId;

  /// Set while a write is in flight, so a second tap cannot race it.
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final vehicleId = context.read<OvmsDataProvider>().activeVehicle?.id;
    setState(() {
      _loading = true;
      _loadError = null;
      _vehicleId = vehicleId;
    });

    if (vehicleId == null || vehicleId.isEmpty) {
      setState(() {
        _loading = false;
        _config = null;
      });
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final config = await _api.fetchVehicle(vehicleId);
      // A failed subscription request must not hide the vehicle settings.
      List<PushSubscriptionInfo> subscriptions = const [];
      if (config != null) {
        try {
          subscriptions = await _api.fetchPushSubscriptions(config.vehicleId);
        } on OvmsApiException {
          subscriptions = const [];
        }
      }
      if (!mounted) return;
      setState(() {
        _deviceId = prefs.getString('persistent_mqtt_client_id');
        _config = config;
        _subscriptions = subscriptions;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e;
        _loading = false;
      });
    }
  }

  /// Sends one field and adopts the server's answer as the new state.
  ///
  /// Partial on purpose: posting the whole config would overwrite fields this
  /// screen does not show, the stored ntfy credentials among them.
  Future<void> _patch(Map<String, dynamic> changes) async {
    final config = _config;
    if (config == null || _saving) return;

    setState(() => _saving = true);
    try {
      final updated = await _api.updateVehicle(config.dbId, changes);
      if (!mounted) return;
      setState(() {
        _config = updated;
        _saving = false;
      });
      _toast(AppLocalizations.of(context)!.pyovmsConfig_saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final l10n = AppLocalizations.of(context)!;
      _toast('${l10n.pyovmsConfig_saveFailed} ${localizeApiError(l10n, e)}');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _removeSubscription(
    PushSubscriptionInfo subscription, {
    required bool isThisDevice,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final config = _config;
    if (config == null || _saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.pyovmsConfig_removeTarget),
        // Own wording for this device's row: removing it silences this phone
        // until the next connect registers it again
        // (ConnectionLifecycleMixin).
        content: Text(isThisDevice
            ? l10n.pyovmsConfig_removeTargetConfirmThisDevice
            : l10n.pyovmsConfig_removeTargetConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.common_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.pyovmsConfig_removeTarget),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      await _api.deletePushSubscription(config.vehicleId, subscription.id);
      if (!mounted) return;
      setState(() {
        _subscriptions =
            _subscriptions.where((s) => s.id != subscription.id).toList();
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final localized = AppLocalizations.of(context)!;
      _toast('${localized.pyovmsConfig_removeTargetError} '
          '${localizeApiError(localized, e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.pyovmsConfig_title,
          style: theme.appBarTheme.titleTextStyle,
        ),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      // No SafeArea: the list pads itself with withBottomSystemInset, so content
      // scrolls behind a translucent navigation bar.
      body: _buildBody(context, l10n),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return ApiErrorView(error: _loadError, onRetry: _load);
    }

    final config = _config;
    if (config == null) {
      final vehicleId = _vehicleId;
      return _buildMessage(
        context,
        vehicleId == null || vehicleId.isEmpty
            ? l10n.pyovmsConfig_noVehicle
            : l10n.pyovmsConfig_vehicleUnknown(vehicleId),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
        children: [
          _buildTrackingSection(context, l10n, config),
          _buildNotificationSection(context, l10n, config),
          _buildLogsSection(context, l10n, config),
        ],
      ),
    );
  }

  Widget _buildMessage(BuildContext context, String message) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.directions_car_outlined,
                size: 44, color: AppColors.textTertiary),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection({
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleLarge
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(subtitle, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildTrackingSection(
    BuildContext context,
    AppLocalizations l10n,
    PyovmsVehicleConfig config,
  ) {
    return _buildSection(
      title: l10n.pyovmsConfig_sectionTracking,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.pyovmsConfig_tripTracking),
          subtitle: Text(l10n.pyovmsConfig_tripTrackingDesc),
          value: config.enableTripTracking,
          onChanged: _saving
              ? null
              : (value) => _patch({'enable_trip_tracking': value}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.pyovmsConfig_chargeLogging),
          subtitle: Text(l10n.pyovmsConfig_chargeLoggingDesc),
          value: config.enableChargeLogging,
          onChanged: _saving
              ? null
              : (value) => _patch({'enable_charge_logging': value}),
        ),
        if (config.enableMetricHistory != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.pyovmsConfig_metricHistory),
            subtitle: Text(l10n.pyovmsConfig_metricHistoryDesc),
            value: config.enableMetricHistory!,
            onChanged: _saving
                ? null
                : (value) => _patch({'enable_metric_history': value}),
          ),
      ],
    );
  }

  Widget _buildNotificationSection(
    BuildContext context,
    AppLocalizations l10n,
    PyovmsVehicleConfig config,
  ) {
    final theme = Theme.of(context);
    return _buildSection(
      title: l10n.pyovmsConfig_sectionNotifications,
      children: [
        // Only meaningful while both protocols carry this vehicle.
        if (config.usesBothProtocols) ...[
          Text(
            l10n.pyovmsConfig_notificationSource,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.pyovmsConfig_notificationSourceDesc,
            style: theme.textTheme.bodySmall,
          ),
          RadioGroup<String>(
            groupValue: config.notificationPreference ?? 'v3',
            onChanged: (value) {
              if (value != null) {
                _patch({'notification_preference': value});
              }
            },
            // RadioGroup has no disabled state, so the tiles carry it: _patch drops
            // taps during an in-flight write, which must be visible.
            child: Column(
              children: [
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.pyovmsConfig_preferV3),
                  value: 'v3',
                  enabled: !_saving,
                ),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.pyovmsConfig_preferV2),
                  value: 'v2',
                  enabled: !_saving,
                ),
              ],
            ),
          ),
          const Divider(),
        ],
        // The registered targets are the configuration: the server delivers to
        // every push_subscriptions row of a type. The vehicle's enable_* flags and
        // its single ntfy topic / e-mail address are a legacy fallback for a type
        // without rows, so they are not offered as switches.
        Text(l10n.pyovmsConfig_targets, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(l10n.pyovmsConfig_targetsDesc, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (_subscriptions.isEmpty)
          Text(
            l10n.pyovmsConfig_noTargets,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: AppColors.textSecondary),
          )
        else
          ..._subscriptions.map((s) => _buildSubscriptionTile(l10n, s)),
        const SizedBox(height: 8),
        // Phones register themselves for push, so only the other two kinds can be
        // added here.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _saving ? null : _addNtfyTarget,
              icon: const Icon(Icons.campaign_outlined, size: 18),
              label: Text(l10n.pyovmsConfig_addNtfy),
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : _addEmailRecipient,
              icon: const Icon(Icons.mail_outline, size: 18),
              label: Text(l10n.pyovmsConfig_addEmail),
            ),
          ],
        ),
      ],
    );
  }

  /// Asks for a topic (and optional server plus credentials) and registers it.
  ///
  /// Only an empty topic and a malformed URL are caught here. The server does the
  /// real check: it fetches the URL itself, so it refuses loopback, link-local
  /// and private addresses.
  Future<void> _addNtfyTarget() async {
    final l10n = AppLocalizations.of(context)!;
    final config = _config;
    if (config == null || _saving) return;

    final result = await showDialog<_NtfyTargetDraft>(
      context: context,
      builder: (_) => const _NtfyTargetDialog(),
    );
    if (result == null || !mounted) return;

    setState(() => _saving = true);
    try {
      final subscription = await _api.addNtfyRecipient(
        config.vehicleId,
        topic: result.topic,
        serverUrl: result.serverUrl,
        authMethod: result.authMethod,
        authToken: result.authToken,
        authUser: result.authUser,
        authPassword: result.authPassword,
        authQueryParamName: result.authQueryParamName,
      );
      if (!mounted) return;
      setState(() {
        _subscriptions = [
          subscription,
          ..._subscriptions.where((s) => s.id != subscription.id),
        ];
        _saving = false;
      });
      _toast(l10n.pyovmsConfig_saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final localized = AppLocalizations.of(context)!;
      _toast('${localized.pyovmsConfig_addNtfyError} '
          '${localizeApiError(localized, e)}');
    }
  }

  /// Asks for an address and registers it as a notification target.
  ///
  /// Only typos are caught here. The server does the real check, because the
  /// address ends up in an SMTP header.
  Future<void> _addEmailRecipient() async {
    final l10n = AppLocalizations.of(context)!;
    final config = _config;
    if (config == null || _saving) return;

    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.pyovmsConfig_addEmail),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: l10n.pyovmsConfig_notificationEmail,
              border: const OutlineInputBorder(),
            ),
            validator: (value) {
              final text = (value ?? '').trim();
              final looksLikeAddress =
                  RegExp(r'^[^@\s,;]+@[^@\s,;]+\.[^@\s,;]{2,}$')
                      .hasMatch(text);
              return looksLikeAddress
                  ? null
                  : l10n.pyovmsConfig_addEmailInvalid;
            },
            onFieldSubmitted: (_) {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.common_cancel),
          ),
          TextButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: Text(l10n.pyovmsConfig_add),
          ),
        ],
      ),
    );
    controller.dispose();

    if (email == null || email.isEmpty || !mounted) return;
    await _submitEmailRecipient(email);
  }

  /// Registers [email], or has its confirmation link sent again when it is a
  /// target already: the server takes both as the same request.
  Future<void> _submitEmailRecipient(String email) async {
    final config = _config;
    if (config == null || _saving) return;

    setState(() => _saving = true);
    try {
      final subscription =
          await _api.addEmailRecipient(config.vehicleId, email);
      if (!mounted) return;
      setState(() {
        // Adding an existing address updates its row, so replace by id.
        _subscriptions = [
          subscription,
          ..._subscriptions.where((s) => s.id != subscription.id),
        ];
        _saving = false;
      });
      final l10n = AppLocalizations.of(context)!;
      _toast(subscription.confirmed
          ? l10n.pyovmsConfig_saved
          : l10n.pyovmsConfig_emailConfirmationSent(email));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final localized = AppLocalizations.of(context)!;
      final tooMany = e is OvmsApiException && e.statusCode == 429;
      _toast(tooMany
          ? localized.pyovmsConfig_emailConfirmationTooMany
          : '${localized.pyovmsConfig_addEmailError} '
              '${localizeApiError(localized, e)}');
    }
  }

  Widget _buildSubscriptionTile(
    AppLocalizations l10n,
    PushSubscriptionInfo subscription,
  ) {
    final theme = Theme.of(context);
    final isThisDevice =
        _deviceId != null && _deviceId == subscription.deviceId;

    // fcm/apns carry a push token and `up` a distributor URL that itself
    // authorises notifying the device. The server returns none of them, so
    // only the fact of a registration can be shown.
    final detail = subscription.endpoint ??
        (subscription.hasOpaqueEndpoint ? l10n.pyovmsConfig_tokenRegistered : '');

    final label = switch (subscription.pushType) {
      'fcm' => l10n.pyovmsConfig_channelFcm,
      'apns' => l10n.pyovmsConfig_channelApns,
      'up' => l10n.pyovmsConfig_channelUnifiedPush,
      'ntfy' => l10n.pyovmsConfig_channelNtfy,
      'email' => l10n.pyovmsConfig_channelEmail,
      _ => subscription.pushType,
    };

    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(
        switch (subscription.pushType) {
          'email' => Icons.mail_outline,
          'ntfy' => Icons.campaign_outlined,
          _ => Icons.phone_iphone,
        },
        color: AppColors.accentPrimary.withValues(alpha: 0.8),
      ),
      title: Row(
        children: [
          Flexible(child: Text(label, style: theme.textTheme.bodyMedium)),
          if (isThisDevice) ...[
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                l10n.pyovmsConfig_thisDevice,
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
            ),
          ],
        ],
      ),
      subtitle: detail.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subscription.ntfyServerUrl != null
                      ? '${subscription.ntfyServerUrl}/$detail'
                      : detail,
                  style: theme.textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (!subscription.confirmed)
                  Text(
                    l10n.pyovmsConfig_emailUnconfirmed,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.warning),
                  ),
              ],
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!subscription.confirmed && subscription.endpoint != null)
            IconButton(
              tooltip: l10n.pyovmsConfig_emailResend,
              icon: const Icon(Icons.forward_to_inbox_outlined),
              onPressed: _saving
                  ? null
                  : () => _submitEmailRecipient(subscription.endpoint!),
            ),
          IconButton(
            tooltip: l10n.pyovmsConfig_removeTarget,
            icon: Icon(Icons.delete_outline,
                color: _saving ? AppColors.textTertiary : AppColors.danger),
            onPressed: _saving
                ? null
                : () => _removeSubscription(subscription,
                    isThisDevice: isThisDevice),
          ),
        ],
      ),
    );
  }

  Widget _buildLogsSection(
    BuildContext context,
    AppLocalizations l10n,
    PyovmsVehicleConfig config,
  ) {
    return _buildSection(
      title: l10n.pyovmsConfig_sectionLogs,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.table_chart_outlined,
              color: AppColors.accentPrimary.withValues(alpha: 0.8)),
          title: Text(l10n.pyovmsConfig_dataLogs),
          subtitle: Text(l10n.pyovmsConfig_dataLogsDesc),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PyovmsDataLogsScreen(vehicleId: config.vehicleId),
            ),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.bug_report_outlined,
              color: AppColors.accentPrimary.withValues(alpha: 0.8)),
          title: Text(l10n.pyovmsConfig_crashLogs),
          subtitle: Text(l10n.pyovmsConfig_crashLogsDesc),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  PyovmsCrashLogsScreen(vehicleId: config.vehicleId),
            ),
          ),
        ),
      ],
    );
  }
}

/// What [_NtfyTargetDialog] collected. Empty optional fields are null, so the
/// request body carries only what was filled in.
class _NtfyTargetDraft {
  const _NtfyTargetDraft({
    required this.topic,
    this.serverUrl,
    this.authMethod,
    this.authToken,
    this.authUser,
    this.authPassword,
    this.authQueryParamName,
  });

  final String topic;
  final String? serverUrl;
  final String? authMethod;
  final String? authToken;
  final String? authUser;
  final String? authPassword;
  final String? authQueryParamName;
}

/// The ntfy form as a dialog; like the server's web form, it shows only the
/// credential fields of the chosen auth method.
class _NtfyTargetDialog extends StatefulWidget {
  const _NtfyTargetDialog();

  @override
  State<_NtfyTargetDialog> createState() => _NtfyTargetDialogState();
}

class _NtfyTargetDialogState extends State<_NtfyTargetDialog> {
  final _formKey = GlobalKey<FormState>();
  final _topic = TextEditingController();
  final _server = TextEditingController();
  final _token = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  final _queryParam = TextEditingController();

  /// Null means "no authentication", the value the server expects for it.
  String? _authMethod;

  @override
  void dispose() {
    _topic.dispose();
    _server.dispose();
    _token.dispose();
    _user.dispose();
    _password.dispose();
    _queryParam.dispose();
    super.dispose();
  }

  String? _trimmedOrNull(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(_NtfyTargetDraft(
      topic: _topic.text.trim(),
      serverUrl: _trimmedOrNull(_server),
      authMethod: _authMethod,
      authToken: _authMethod == 'bearer' || _authMethod == 'query'
          ? _trimmedOrNull(_token)
          : null,
      authUser: _authMethod == 'basic' ? _trimmedOrNull(_user) : null,
      authPassword: _authMethod == 'basic' ? _trimmedOrNull(_password) : null,
      authQueryParamName:
          _authMethod == 'query' ? _trimmedOrNull(_queryParam) : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      title: Text(l10n.pyovmsConfig_addNtfy),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _topic,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.pyovmsConfig_ntfyTopic,
                  border: const OutlineInputBorder(),
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? l10n.pyovmsConfig_ntfyTopicRequired
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _server,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: l10n.pyovmsConfig_ntfyServer,
                  hintText: 'https://ntfy.sh',
                  border: const OutlineInputBorder(),
                ),
                validator: (value) {
                  final text = (value ?? '').trim();
                  if (text.isEmpty) return null;
                  final uri = Uri.tryParse(text);
                  final usable = uri != null &&
                      (uri.scheme == 'http' || uri.scheme == 'https') &&
                      (uri.host.isNotEmpty);
                  return usable ? null : l10n.pyovmsConfig_ntfyServerInvalid;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _authMethod,
                decoration: InputDecoration(
                  labelText: l10n.pyovmsConfig_authMethod,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(
                      value: null,
                      child: Text(l10n.pyovmsConfig_authNone, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(
                      value: 'bearer',
                      child: Text(l10n.pyovmsConfig_authBearer, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(
                      value: 'basic',
                      child: Text(l10n.pyovmsConfig_authBasic, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(
                      value: 'query',
                      child: Text(l10n.pyovmsConfig_authQuery, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (value) => setState(() => _authMethod = value),
              ),
              if (_authMethod == 'bearer' || _authMethod == 'query') ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _token,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: l10n.pyovmsConfig_authToken,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (_authMethod == 'query') ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _queryParam,
                  decoration: InputDecoration(
                    labelText: l10n.pyovmsConfig_authQueryParam,
                    hintText: 'token',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (_authMethod == 'basic') ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _user,
                  decoration: InputDecoration(
                    labelText: l10n.pyovmsConfig_authUser,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: l10n.pyovmsConfig_authPassword,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.common_cancel),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(l10n.pyovmsConfig_add),
        ),
      ],
    );
  }
}
