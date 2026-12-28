import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// The firmware's minimum (`HandleCfgPassword`).
const int kModulePasswordMinLength = 8;

/// `password module`: the login of the module's web interface and shell, and
/// the `apikey` of this app's direct link. The old password is not asked for:
/// the shell is already authenticated.
///
/// As on the firmware's page (`HandleCfgPassword`), access points that had the
/// same password can follow. The app cannot read them, so it offers all of
/// `wifi.ap`, ticked where the vehicle's stored passwords match. The access
/// point is written last, since a phone on it loses the link and the answer.
/// The vehicle's stored `moduleApiKey` and `wifiApPassword` are updated too.
class ModulePasswordScreen extends StatefulWidget {
  const ModulePasswordScreen({super.key, @visibleForTesting this.shell});

  final ModuleShell? shell;

  @override
  State<ModulePasswordScreen> createState() => _ModulePasswordScreenState();
}

class _ModulePasswordScreenState extends State<ModulePasswordScreen> {
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());
  final TextEditingController _new = TextEditingController();
  final TextEditingController _repeat = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _newError;
  String? _repeatError;

  /// Access point names from `wifi.ap`; null until the module answered.
  List<String>? _accessPoints;
  final Set<String> _alsoFor = {};

  @override
  void initState() {
    super.initState();
    _loadAccessPoints();
  }

  @override
  void dispose() {
    _new.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _loadAccessPoints() async {
    final names = await _shell.configNames('wifi.ap');
    if (!mounted || names == null) return;
    final vehicle = context.read<OvmsDataProvider>().activeVehicle;
    setState(() {
      _accessPoints = names;
      _alsoFor
        ..clear()
        ..addAll([
          for (final ssid in names)
            if (vehicle != null &&
                vehicle.wifiApSsid == ssid &&
                (vehicle.wifiApPassword?.isNotEmpty ?? false) &&
                vehicle.wifiApPassword == vehicle.moduleApiKey)
              ssid
        ]);
    });
  }

  void _say(String message, Color color) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));

  /// Applies [change] to [vehicle] (active when the save began) and to its
  /// entry in the saved list, which may be a different object: the list is
  /// persisted, the active one supplies the direct link's key.
  void _updateStored(OvmsDataProvider provider, Vehicle? vehicle,
      void Function(Vehicle) change) {
    if (vehicle == null) return;
    change(vehicle);
    for (final v in provider.savedVehicles) {
      if (v.id == vehicle.id && !identical(v, vehicle)) change(v);
    }
  }

  String _problemOf(AppLocalizations l10n, ModuleWrite result) => result.silent
      ? l10n.moduleForm_noAnswer
      : result.unquotable
          ? l10n.moduleForm_unquotable
          : l10n.moduleForm_rejected(result.output.isEmpty ? '—' : result.output);

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    // Not trimmed, like every secret in the forms.
    final password = _new.text;
    final newProblem = password.length < kModulePasswordMinLength
        ? l10n.modulePassword_tooShort
        : !isShellExpressible(password)
            ? l10n.moduleForm_unquotable
            : null;
    final repeatProblem =
        newProblem == null && _repeat.text != password
            ? l10n.modulePassword_mismatch
            : null;
    setState(() {
      _newError = newProblem;
      _repeatError = repeatProblem;
    });
    if (newProblem != null || repeatProblem != null) return;

    final provider = context.read<OvmsDataProvider>();
    // Held across the writes: after a vehicle switch the new password must not
    // go to the other vehicle.
    final vehicle = provider.activeVehicle;
    final accessPoints = [..._alsoFor];
    setState(() => _busy = true);
    final result = await _shell.configSet('password', 'module', password);
    if (!result.ok) {
      if (!mounted) return;
      setState(() => _busy = false);
      _say(_problemOf(l10n, result), AppColors.danger);
      return;
    }
    // The module has the new password now, so run to the end even if the page is
    // closed; otherwise the direct link keeps sending the old one.
    _updateStored(provider, vehicle, (v) => v.moduleApiKey = password);

    String? apProblem;
    for (final ssid in accessPoints) {
      final ap = await _shell.configSet('wifi.ap', ssid, password);
      // A phone on that access point loses it, and the answer, as the write is
      // applied: no answer is the likely success.
      if (ap.maybeDone) {
        if (vehicle != null && vehicle.wifiApSsid == ssid) {
          _updateStored(provider, vehicle, (v) => v.wifiApPassword = password);
        }
        if (ap.silent) apProblem ??= l10n.modulePassword_apSilent;
      } else {
        apProblem ??= l10n.modulePassword_apFailed(_problemOf(l10n, ap));
      }
    }
    // Once, after the module's writes; the in-memory vehicle is already in use.
    await provider.saveVehiclesToPrefs();
    if (!mounted) return;
    setState(() => _busy = false);
    _new.clear();
    _repeat.clear();
    if (apProblem != null) {
      _say(apProblem, AppColors.warning);
    } else {
      _say(l10n.modulePassword_saved, AppColors.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final enabled = connected && !_busy;
    final accessPoints = _accessPoints ?? const <String>[];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.modulePassword_title)),
      body: ListView(
        padding: withBottomSystemInset(
            context, const EdgeInsets.fromLTRB(16, 12, 16, 16)),
        children: [
          Text(l10n.modulePassword_intro,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          TextField(
            controller: _new,
            enabled: enabled,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: l10n.modulePassword_new,
              helperText: l10n.modulePassword_tooShort,
              errorText: _newError,
              suffixIcon: IconButton(
                icon: Icon(_obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _repeat,
            enabled: enabled,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: l10n.modulePassword_repeat,
              errorText: _repeatError,
            ),
            onSubmitted: (_) => enabled ? _save() : null,
          ),
          const SizedBox(height: 8),
          for (final ssid in accessPoints)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _alsoFor.contains(ssid),
              onChanged: enabled
                  ? (v) => setState(() =>
                      v == true ? _alsoFor.add(ssid) : _alsoFor.remove(ssid))
                  : null,
              title: Text(l10n.modulePassword_alsoAp(ssid)),
              subtitle: Text(l10n.modulePassword_alsoApHelp,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.textTertiary)),
            ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: enabled ? _save : null,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.lock_reset),
              label: Text(l10n.modulePassword_save),
            ),
          ),
        ],
      ),
    );
  }
}
