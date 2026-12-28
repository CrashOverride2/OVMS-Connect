import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/models/ovms_known_params.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/presentation/screens/detail_info/module_line_resolution.dart';
import 'package:ovms_connect/presentation/widgets/config_value_editor_dialog.dart';

/// Short localized label for a value type, used by the type chips in the
/// picker and on the config detail screen.
String ovmsValueTypeLabel(AppLocalizations l10n, OvmsValueType type) =>
    switch (type) {
      OvmsValueType.boolean => l10n.ovmsConfig_typeBoolean,
      OvmsValueType.integer => l10n.ovmsConfig_typeInteger,
      OvmsValueType.decimal => l10n.ovmsConfig_typeDecimal,
      OvmsValueType.password => l10n.ovmsConfig_typePassword,
      OvmsValueType.options => l10n.ovmsConfig_typeOptions,
      OvmsValueType.text => l10n.ovmsConfig_typeText,
    };

/// Shows the add-parameter dialog for a config file: a searchable picker of
/// its known parameters plus a custom key, or only the custom entry when none
/// are known.
///
/// [firmware] is the line the module confirmed, null when it did not say.
/// Never pass a guess: the row's default is filled in as the value to write.
/// Null offers only the rows both lines share ([knownInstancesOn]) and says so.
Future<Map<String, String>?> showConfigAddItemDialog(
  BuildContext context, {
  required String configFileName,
  required Set<String> existingKeys,
  required ModuleFirmware? firmware,
}) {
  final known = OvmsKnownParams.forName(configFileName);
  // Rows left out because the line is unknown: the dialog says so.
  final withheld = firmware == null && known != null && hasPerLineRows(known);

  if (known == null || knownInstancesOn(known, firmware).isEmpty) {
    return _showCustomEntryDialog(context, firmwareUnknown: withheld);
  }

  return showDialog<Map<String, String>>(
    context: context,
    builder: (ctx) => _PickerDialog(
      configFileName: configFileName,
      knownParam: known,
      existingKeys: existingKeys,
      firmware: firmware,
      firmwareUnknown: withheld,
    ),
  );
}

class _PickerDialog extends StatefulWidget {
  final String configFileName;
  final OvmsKnownParam knownParam;
  final Set<String> existingKeys;

  const _PickerDialog({
    required this.configFileName,
    required this.knownParam,
    required this.existingKeys,
    required this.firmware,
    required this.firmwareUnknown,
  });

  /// Only keys of this firmware line are offered; null means the module did
  /// not state it ([knownInstancesOn]).
  final ModuleFirmware? firmware;

  /// Rows were withheld because the line is unknown; noted above the list.
  final bool firmwareUnknown;

  @override
  State<_PickerDialog> createState() => _PickerDialogState();
}

class _PickerDialogState extends State<_PickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _localeCode => Localizations.localeOf(context).languageCode;

  List<OvmsParamInstance> get _filtered {
    final all = knownInstancesOn(widget.knownParam, widget.firmware);
    if (_searchQuery.isEmpty) return all;
    final q = _searchQuery.toLowerCase();
    return all
        .where((i) =>
            i.key.toLowerCase().contains(q) ||
            i.description(_localeCode).toLowerCase().contains(q))
        .toList();
  }

  Future<void> _selectInstance(OvmsParamInstance instance) async {
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => _ValueEntryDialog(instance: instance),
    );
    if (value != null && mounted) {
      Navigator.pop(context, {'key': instance.key, 'value': value});
    }
  }

  Future<void> _customEntry() async {
    final result = await _showCustomEntryDialog(context);
    if (result != null && mounted) {
      Navigator.pop(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _filtered;

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(AppLocalizations.of(context)!.ovmsConfig_addParameter,
              style: theme.textTheme.titleLarge),
          Text(
            widget.configFileName,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.accentPrimary,
              fontFamily: 'DroidSansMono',
            ),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.firmwareUnknown)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: ConfigFirmwareNote(
                    AppLocalizations.of(context)!.ovmsConfig_firmwareUnknown),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _searchController,
                autofocus: false,
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(context)!
                      .ovmsConfig_searchParametersHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip:
                              AppLocalizations.of(context)!.a11y_clearSearch,
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
            ),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  AppLocalizations.of(context)!.ovmsConfig_noMatchingParameters,
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else
              // Flexible: a short screen or the unknown-line note shrinks the
              // list instead of overflowing it.
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, indent: 16, endIndent: 16),
                    itemBuilder: (_, i) {
                      final inst = filtered[i];
                      final alreadySet = widget.existingKeys.contains(inst.key);
                      return _InstanceTile(
                        instance: inst,
                        alreadySet: alreadySet,
                        onTap: () => _selectInstance(inst),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context)!.common_cancel),
        ),
        TextButton(
          onPressed: _customEntry,
          child: Text(AppLocalizations.of(context)!.ovmsConfig_customKey),
        ),
      ],
    );
  }
}

class _InstanceTile extends StatelessWidget {
  final OvmsParamInstance instance;
  final bool alreadySet;
  final VoidCallback onTap;

  const _InstanceTile({
    required this.instance,
    required this.alreadySet,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      onTap: onTap,
      title: Row(
        children: [
          Expanded(
            child: Text(
              instance.key,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: 'DroidSansMono',
                color: alreadySet
                    ? AppColors.accentPrimary.withValues(alpha: 0.55)
                    : AppColors.accentPrimary,
              ),
            ),
          ),
          if (alreadySet)
            _chip(
              context,
              AppLocalizations.of(context)!.ovmsConfig_configuredBadge,
              theme.colorScheme.surfaceContainerHighest,
              theme.colorScheme.onSurfaceVariant,
            ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            instance.description(Localizations.localeOf(context).languageCode),
            style: theme.textTheme.bodySmall?.copyWith(
              color: alreadySet
                  ? theme.colorScheme.onSurface.withValues(alpha: 0.5)
                  : null,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              _typeChip(context),
              if (instance.defaultValue != null) ...[
                const SizedBox(width: 6),
                _chip(
                  context,
                  AppLocalizations.of(context)!
                      .ovmsConfig_defaultBadge(instance.defaultValue!),
                  theme.colorScheme.surfaceContainerHighest,
                  null,
                ),
              ],
            ],
          ),
        ],
      ),
      trailing: Icon(
        alreadySet ? Icons.edit_outlined : Icons.chevron_right,
        size: 18,
        color: alreadySet ? theme.colorScheme.onSurfaceVariant : null,
      ),
    );
  }

  Widget _typeChip(BuildContext context) {
    final label =
        ovmsValueTypeLabel(AppLocalizations.of(context)!, instance.type);
    return _chip(
        context, label, AppColors.accentPrimary.withValues(alpha: 0.15), null);
  }

  Widget _chip(BuildContext context, String label, Color bg, Color? fg) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(color: fg),
      ),
    );
  }
}

class _ValueEntryDialog extends StatefulWidget {
  final OvmsParamInstance instance;

  const _ValueEntryDialog({required this.instance});

  @override
  State<_ValueEntryDialog> createState() => _ValueEntryDialogState();
}

class _ValueEntryDialogState extends State<_ValueEntryDialog> {
  late final TextEditingController _valueController;
  late bool _boolValue;
  late String? _selectedOption;

  @override
  void initState() {
    super.initState();
    final def = widget.instance.defaultValue;
    _valueController = TextEditingController(text: def ?? '');
    _boolValue = def == 'yes';
    _selectedOption = def;
  }

  @override
  void dispose() {
    _valueController.dispose();
    super.dispose();
  }

  String get _currentValue => switch (widget.instance.type) {
        OvmsValueType.boolean => _boolValue ? 'yes' : 'no',
        OvmsValueType.options => _selectedOption ?? '',
        _ => _valueController.text.trim(),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inst = widget.instance;

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            inst.key,
            style: theme.textTheme.titleMedium?.copyWith(
              fontFamily: 'DroidSansMono',
              color: AppColors.accentPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            inst.description(Localizations.localeOf(context).languageCode),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: _buildInput(inst, theme),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context)!.common_cancel),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _currentValue),
          child: Text(AppLocalizations.of(context)!.common_save),
        ),
      ],
    );
  }

  Widget _buildInput(OvmsParamInstance inst, ThemeData theme) {
    switch (inst.type) {
      case OvmsValueType.boolean:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(_boolValue
              ? AppLocalizations.of(context)!.ovmsConfig_booleanEnabled
              : AppLocalizations.of(context)!.ovmsConfig_booleanDisabled),
          value: _boolValue,
          onChanged: (v) => setState(() => _boolValue = v),
          activeTrackColor: AppColors.accentPrimary,
        );

      case OvmsValueType.options:
        if (inst.allowedValues == null) {
          return _textField(inst);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppLocalizations.of(context)!.ovmsConfig_selectValue,
                style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: inst.allowedValues!.map((opt) {
                final selected = _selectedOption == opt;
                return ChoiceChip(
                  label: Text(
                    opt,
                    style: const TextStyle(fontFamily: 'DroidSansMono'),
                  ),
                  selected: selected,
                  selectedColor:
                      AppColors.accentPrimary.withValues(alpha: 0.25),
                  checkmarkColor: AppColors.accentPrimary,
                  onSelected: (_) => setState(() => _selectedOption = opt),
                );
              }).toList(),
            ),
          ],
        );

      default:
        return _textField(inst);
    }
  }

  Widget _textField(OvmsParamInstance inst) {
    final l10n = AppLocalizations.of(context)!;
    return TextField(
      controller: _valueController,
      obscureText: inst.type == OvmsValueType.password,
      keyboardType: switch (inst.type) {
        OvmsValueType.integer => TextInputType.number,
        OvmsValueType.decimal =>
          const TextInputType.numberWithOptions(decimal: true),
        _ => TextInputType.text,
      },
      decoration: InputDecoration(
        labelText: l10n.ovmsConfig_value,
        hintText: inst.defaultValue != null
            ? l10n.ovmsConfig_defaultValueHint(inst.defaultValue!)
            : l10n.ovmsConfig_valueHint,
        border: const OutlineInputBorder(),
      ),
      style: const TextStyle(fontFamily: 'DroidSansMono'),
      autofocus: true,
    );
  }
}

Future<Map<String, String>?> _showCustomEntryDialog(BuildContext context,
    {bool firmwareUnknown = false}) {
  return showDialog<Map<String, String>>(
    context: context,
    builder: (ctx) => _CustomEntryDialog(firmwareUnknown: firmwareUnknown),
  );
}

class _CustomEntryDialog extends StatefulWidget {
  const _CustomEntryDialog({this.firmwareUnknown = false});

  final bool firmwareUnknown;

  @override
  State<_CustomEntryDialog> createState() => _CustomEntryDialogState();
}

class _CustomEntryDialogState extends State<_CustomEntryDialog> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _valueController = TextEditingController();

  @override
  void dispose() {
    _keyController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.ovmsConfig_addCustomParameter),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.firmwareUnknown) ...[
            ConfigFirmwareNote(l10n.ovmsConfig_firmwareUnknown),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _keyController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.ovmsConfig_key,
              hintText: l10n.ovmsConfig_keyHint,
              border: const OutlineInputBorder(),
            ),
            style: const TextStyle(fontFamily: 'DroidSansMono'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _valueController,
            decoration: InputDecoration(
              labelText: l10n.ovmsConfig_value,
              hintText: l10n.ovmsConfig_valueHint,
              border: const OutlineInputBorder(),
            ),
            style: const TextStyle(fontFamily: 'DroidSansMono'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context)!.common_cancel),
        ),
        ElevatedButton(
          onPressed: () {
            final key = _keyController.text.trim();
            if (key.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content:
                      Text(AppLocalizations.of(context)!.ovmsConfig_keyEmpty),
                  backgroundColor: AppColors.warning,
                ),
              );
              return;
            }
            Navigator.pop(context, {
              'key': key,
              'value': _valueController.text.trim(),
            });
          },
          child: Text(AppLocalizations.of(context)!.common_save),
        ),
      ],
    );
  }
}
