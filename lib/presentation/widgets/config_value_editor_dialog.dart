import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

import 'package:ovms_connect/core/theme/app_colors.dart';

class ConfigValueEditorDialog extends StatefulWidget {
  final String title;
  final String? initialKey;
  final String? initialValue;
  final bool keyEditable;
  final String? description;

  /// Warning shown under [description]: a stored key the module's firmware
  /// line does not read.
  final String? firmwareNote;

  const ConfigValueEditorDialog({
    super.key,
    required this.title,
    this.initialKey,
    this.initialValue,
    this.keyEditable = false,
    this.description,
    this.firmwareNote,
  });

  @override
  State<ConfigValueEditorDialog> createState() => _ConfigValueEditorDialogState();
}

class _ConfigValueEditorDialogState extends State<ConfigValueEditorDialog> {
  late TextEditingController _keyController;
  late TextEditingController _valueController;
  bool _isBooleanValue = false;
  bool _booleanValue = false;

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(text: widget.initialKey ?? '');
    _valueController = TextEditingController(text: widget.initialValue ?? '');

    _detectValueType();
  }

  @override
  void dispose() {
    _keyController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  void _detectValueType() {
    final value = _valueController.text.toLowerCase().trim();
    if (value == 'yes' || value == 'no') {
      _isBooleanValue = true;
      _booleanValue = value == 'yes';
    } else {
      _isBooleanValue = false;
    }
  }

  void _toggleBooleanMode() {
    setState(() {
      if (_isBooleanValue) {
        _isBooleanValue = false;
        _valueController.text = _booleanValue ? 'yes' : 'no';
      } else {
        _detectValueType();
        if (!_isBooleanValue) {
          // Not a boolean value: start at 'no'.
          _isBooleanValue = true;
          _booleanValue = false;
        }
      }
    });
  }

  void _setQuickValue(String value) {
    setState(() {
      _valueController.text = value;
      _detectValueType();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.title),
          if (widget.description != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                widget.description!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
          if (widget.firmwareNote != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ConfigFirmwareNote(widget.firmwareNote!),
            ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _keyController,
              enabled: widget.keyEditable,
              decoration: InputDecoration(
                labelText: l10n.ovmsConfig_key,
                hintText: l10n.ovmsConfig_keyHint,
                border: const OutlineInputBorder(),
              ),
              style: const TextStyle(fontFamily: 'DroidSansMono'),
            ),
            const SizedBox(height: 16),

            Text(
              l10n.ovmsConfig_value,
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 8),

            // yes/no shortcuts, only outside boolean mode.
            if (!_isBooleanValue) ...[
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: Text(l10n.ovmsConfig_quickYes),
                    onPressed: () => _setQuickValue('yes'),
                    backgroundColor: _valueController.text == 'yes'
                        ? AppColors.accentPrimary.withValues(alpha: 0.3)
                        : null,
                  ),
                  ActionChip(
                    label: Text(l10n.ovmsConfig_quickNo),
                    onPressed: () => _setQuickValue('no'),
                    backgroundColor: _valueController.text == 'no'
                        ? AppColors.accentPrimary.withValues(alpha: 0.3)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            if (_isBooleanValue) ...[
              SwitchListTile(
                title: Text(_booleanValue ? l10n.ovmsConfig_quickYes : l10n.ovmsConfig_quickNo),
                value: _booleanValue,
                onChanged: (value) {
                  setState(() {
                    _booleanValue = value;
                    _valueController.text = value ? 'yes' : 'no';
                  });
                },
                activeTrackColor: AppColors.accentPrimary,
              ),
              TextButton.icon(
                onPressed: _toggleBooleanMode,
                icon: const Icon(Icons.edit),
                label: Text(AppLocalizations.of(context)!.ovmsConfig_switchToText),
              ),
            ] else ...[
              TextField(
                controller: _valueController,
                decoration: InputDecoration(
                  hintText: l10n.ovmsConfig_valueHint,
                  border: const OutlineInputBorder(),
                ),
                style: const TextStyle(fontFamily: 'DroidSansMono'),
                keyboardType: _isNumeric(_valueController.text)
                    ? TextInputType.number
                    : TextInputType.text,
                onChanged: (value) {
                  setState(() {
                    _detectValueType();
                  });
                },
              ),
              if (_valueController.text.toLowerCase().trim() == 'yes' ||
                  _valueController.text.toLowerCase().trim() == 'no')
                TextButton.icon(
                  onPressed: _toggleBooleanMode,
                  icon: const Icon(Icons.toggle_on),
                  label: Text(AppLocalizations.of(context)!.ovmsConfig_switchToToggle),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.ovmsConfig_cancel),
        ),
        ElevatedButton(
          onPressed: () {
            final key = _keyController.text.trim();
            final value = _isBooleanValue
                ? (_booleanValue ? 'yes' : 'no')
                : _valueController.text.trim();

            if (key.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(l10n.ovmsConfig_keyHint),
                  backgroundColor: AppColors.warning,
                ),
              );
              return;
            }

            Navigator.pop(context, {
              'key': key,
              'value': value,
            });
          },
          child: Text(l10n.ovmsConfig_save),
        ),
      ],
    );
  }

  bool _isNumeric(String value) {
    if (value.isEmpty) return false;
    return double.tryParse(value) != null;
  }
}

/// A warning about the module's firmware line: a stored key it does not read
/// (see [OvmsParamInstance.only]), or a line the module did not state.
class ConfigFirmwareNote extends StatelessWidget {
  const ConfigFirmwareNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: AppColors.warning);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1, right: 6),
          child: Icon(Icons.info_outline, size: 14, color: AppColors.warning),
        ),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}
