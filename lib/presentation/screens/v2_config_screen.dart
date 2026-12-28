import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/ovms_param_texts.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/v2/ovms_v2_config_channel.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// The module settings a V2 server can reach, through the protocol's numbered
/// channel; see [V2ConfigChannel] for why it is safe on every firmware.
///
/// Not the generic editor: its answers come back `mp_encode`-d, on firmware up
/// to 3.3.006 (or with `[server.v2] workaround.legacy_field_enc` set) with every
/// comma irreversibly turned into a semicolon. The set of settings is fixed in
/// firmware, which the screen says at the top.
class V2ConfigScreen extends StatefulWidget {
  const V2ConfigScreen({super.key});

  @override
  State<V2ConfigScreen> createState() => _V2ConfigScreenState();
}

class _V2ConfigScreenState extends State<V2ConfigScreen> {
  late final V2ConfigChannel _channel =
      V2ConfigChannel(context.read<OvmsDataProvider>().v2Service);

  Map<int, String> _params = const {};
  Map<int, String> _features = const {};
  bool _loading = true;
  String? _error;

  /// The one failure with a message of its own, see [V2NotConnected].
  bool _notConnected = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _notConnected = false;
    });
    try {
      // Sequential: the module answers each command with 32 messages, which
      // would interleave.
      final params = await _channel.readParameters();
      final features = await _channel.readFeatures();
      if (!mounted) return;
      setState(() {
        _params = params;
        _features = features;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _notConnected = e is V2NotConnected;
        _error = _notConnected ? null : (e is StateError ? e.message : '$e');
        _loading = false;
      });
    }
  }

  String _label(AppLocalizations l10n, V2ParamGroup group) =>
      switch (group) {
        V2ParamGroup.vehicle => l10n.v2Config_groupVehicle,
        V2ParamGroup.modem => l10n.v2Config_groupModem,
        V2ParamGroup.network => l10n.v2Config_groupNetwork,
        V2ParamGroup.connection => l10n.v2Config_groupConnection,
      };

  /// The last path segment, which names the setting.
  String _title(String configPath) => configPath.split('/').last;

  Future<void> _edit({
    required String title,
    required String subtitle,
    required String current,
    required bool secret,
    required String? warning,
    required Future<V2WriteOutcome> Function(String value) write,
    V2ParamSlot? slot,
  }) async {
    // Captured before the dialog: a vehicle switch while it is open, or during
    // the write, must not file the password under the new vehicle.
    final vehicleId = context.read<OvmsDataProvider>().activeVehicle?.id;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => _ValueDialog(
        title: title,
        subtitle: subtitle,
        // Never seed a secret into the field, where a screenshot or a keyboard
        // suggestion could expose it.
        initial: secret ? '' : current,
        secret: secret,
        warning: warning,
      ),
    );
    if (value == null || !mounted) return;
    await _store(value,
        secret: secret, write: write, slot: slot, vehicleId: vehicleId);
  }

  /// Edits a feature slot that packs several settings, one switch each.
  Future<void> _editFlags(
      int index, String title, List<V2FeatureFlag> flags, int bits) async {
    final result = await showDialog<int>(
      context: context,
      builder: (context) =>
          _FlagsDialog(title: title, flags: flags, initial: bits),
    );
    if (result == null || result == bits || !mounted) return;
    await _store('$result',
        write: (value) => _channel.writeFeature(index, value));
  }

  Future<void> _store(
    String value, {
    required Future<V2WriteOutcome> Function(String value) write,
    bool secret = false,
    V2ParamSlot? slot,
    String? vehicleId,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    // Clearing a password is almost always a slip and can lock the module out
    // of its server.
    if (secret && value.isEmpty) {
      _say(l10n.v2Config_secretEmpty, AppColors.warning);
      return;
    }

    final outcome = await write(value);
    if (!mounted) return;

    // The vehicle's server password is also this app's login. Carry it over, or
    // the reconnect this write triggers spends its three attempts on the old
    // password and stops for good. Stored before anything is reported, so the
    // message cannot claim success for a store that failed.
    var carried = false;
    if (outcome.ok && (slot?.carriesAppCredential ?? false)) {
      if (vehicleId != null) {
        await SecureCredentialStore.writeV2Password(vehicleId, value);
        carried = true;
      }
      if (!mounted) return;
    }

    final String message;
    if (outcome.notConnected) {
      message = l10n.v2Config_notConnected;
    } else if (!outcome.ok) {
      message = outcome.message;
    } else {
      message = carried
          ? l10n.v2Config_serverPasswordCarried
          : l10n.v2Config_writeOk;
    }
    _say(message, outcome.ok ? AppColors.success : AppColors.danger);

    // A slot that cuts the connection already has; a re-read would only replace
    // the outcome with a failure.
    if (outcome.ok && !(slot?.breaksConnection ?? false)) await _load();
  }

  void _say(String message, Color color) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message), backgroundColor: color));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.v2Config_title),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: withBottomSystemInset(
                    context, const EdgeInsets.symmetric(vertical: 8)),
                children: [
                  _note(theme, l10n.v2Config_intro, AppColors.info),
                  if (_notConnected)
                    _note(theme, l10n.v2Config_notConnected, AppColors.danger)
                  else if (_error != null)
                    _note(theme, l10n.v2Config_loadFailed(_error!),
                        AppColors.danger),
                  for (final group in V2ParamGroup.values) ...[
                    _heading(theme, _label(l10n, group)),
                    ...kV2ParamSlots
                        .where((slot) => slot.group == group)
                        .map((slot) => _paramTile(l10n, slot)),
                  ],
                  _heading(theme, l10n.v2Config_features),
                  _note(theme, l10n.v2Config_featuresIntro, AppColors.info),
                  for (var i = 0; i < kV2FeatureCount; i++)
                    _featureTile(l10n, i),
                ],
              ),
            ),
    );
  }

  Widget _heading(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        child: Text(text,
            style: theme.textTheme.titleSmall
                ?.copyWith(color: AppColors.accentPrimary)),
      );

  Widget _note(ThemeData theme, String text, Color color) => Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
          ],
        ),
      );

  Widget _paramTile(AppLocalizations l10n, V2ParamSlot slot) {
    final raw = _params[slot.slot] ?? '';
    final shown = slot.secret
        ? (raw.isEmpty ? l10n.v2Config_unset : '••••••••')
        : (raw.isEmpty ? l10n.v2Config_unset : raw);
    final warnings = <String>[
      // It breaks the connection too, but the app carries the password over, so
      // the generic "update the server settings" warning would be wrong.
      if (slot.carriesAppCredential)
        l10n.v2Config_serverPasswordWarning
      else if (slot.breaksConnection)
        l10n.v2Config_breaksConnection,
      if (slot.needsServerRestart) l10n.v2Config_needsRestart,
    ];
    return ListTile(
      title: Text(_title(slot.configPath)),
      subtitle: Text(slot.configPath),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 160),
        child: Text(
          shown,
          textAlign: TextAlign.end,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: raw.isEmpty ? AppColors.textTertiary : null,
            fontStyle: raw.isEmpty ? FontStyle.italic : null,
          ),
        ),
      ),
      onTap: () => _edit(
        title: _title(slot.configPath),
        subtitle: slot.configPath,
        current: raw,
        secret: slot.secret,
        warning: warnings.isEmpty ? null : warnings.join('\n\n'),
        write: (value) => _channel.writeParameter(slot.slot, value),
        slot: slot,
      ),
    );
  }

  Widget _featureTile(AppLocalizations l10n, int index) {
    final value = _features[index] ?? '0';
    final title = l10n.v2Config_feature(index);
    final vehicleType = _params[kV2VehicleTypeSlot] ?? '';
    final flags = v2FeatureFlags(index, vehicleType);
    final bits = int.tryParse(value);
    if (flags.isNotEmpty && bits != null) {
      return ListTile(
        dense: true,
        title: Text(title),
        subtitle: Text([for (final f in flags) f.key].join(', ')),
        trailing: Text(value),
        onTap: () => _editFlags(index, title, flags, bits),
      );
    }
    final param = v2FeatureParam(index, vehicleType);
    return ListTile(
      dense: true,
      title: Text(title),
      subtitle: param == null ? null : Text(param),
      trailing: Text(value),
      onTap: () => _edit(
        title: title,
        subtitle: param ?? '',
        current: value,
        secret: false,
        warning: null,
        write: (v) => _channel.writeFeature(index, v),
      ),
    );
  }
}

/// One switch per setting of a feature slot; pops with the new slot value.
class _FlagsDialog extends StatefulWidget {
  const _FlagsDialog({
    required this.title,
    required this.flags,
    required this.initial,
  });

  final String title;
  final List<V2FeatureFlag> flags;
  final int initial;

  @override
  State<_FlagsDialog> createState() => _FlagsDialogState();
}

class _FlagsDialogState extends State<_FlagsDialog> {
  late int _bits = widget.initial;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).languageCode;
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final flag in widget.flags)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(flag.key),
              subtitle: Text(
                  OvmsParamTexts.instance(locale, flag.param, flag.key)),
              value: flag.isOn(_bits),
              onChanged: (on) =>
                  setState(() => _bits = flag.apply(_bits, on: on)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.common_cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _bits),
          child: Text(l10n.common_save),
        ),
      ],
    );
  }
}

/// Edits one value. Owns its text controller, which the field still uses while
/// the dialog animates out.
class _ValueDialog extends StatefulWidget {
  const _ValueDialog({
    required this.title,
    required this.subtitle,
    required this.initial,
    required this.secret,
    required this.warning,
  });

  final String title;
  final String subtitle;
  final String initial;
  final bool secret;
  final String? warning;

  @override
  State<_ValueDialog> createState() => _ValueDialogState();
}

class _ValueDialogState extends State<_ValueDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final small = Theme.of(context).textTheme.bodySmall;
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.subtitle, style: small),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: widget.secret,
            decoration: InputDecoration(
              helperText: widget.secret ? l10n.v2Config_secretHidden : null,
              helperMaxLines: 3,
            ),
          ),
          if (widget.warning case final warning?) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded,
                    size: 18, color: AppColors.warning),
                const SizedBox(width: 8),
                Expanded(child: Text(warning, style: small)),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.common_cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l10n.common_save),
        ),
      ],
    );
  }
}
