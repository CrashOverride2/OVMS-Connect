/// Edits an overlay icon that changes with a boolean metric (door open/closed).
library;
import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/icon_picker_dialog.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_editor_controls.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/metric_picker_dialog.dart';

class StatefulIconEditorDialog extends StatefulWidget {
  final OvmsDataProvider provider;
  final StatefulIconPoint? iconPoint;
  final Function(StatefulIconPoint) onSave;
  final Function(String) onRemove;

  const StatefulIconEditorDialog(
      {super.key,
      required this.provider,
      this.iconPoint,
      required this.onSave,
      required this.onRemove});

  @override
  State<StatefulIconEditorDialog> createState() =>
      _StatefulIconEditorDialogState();
}

class _StatefulIconEditorDialogState extends State<StatefulIconEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _topicController;
  String? _iconForTrue;
  String? _iconForFalse;

  @override
  void initState() {
    super.initState();
    _topicController =
        TextEditingController(text: widget.iconPoint?.mqttTopic ?? '');
    _iconForTrue = widget.iconPoint?.iconForTrue;
    _iconForFalse = widget.iconPoint?.iconForFalse;
  }

  @override
  void dispose() {
    _topicController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      if (_iconForTrue == null || _iconForFalse == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(AppLocalizations.of(context)!
                .vehicleDetail_selectIconBothStates)));
        return;
      }
      final newPoint = StatefulIconPoint(
        id: widget.iconPoint?.id,
        xPercent: widget.iconPoint?.xPercent ?? 0.5,
        yPercent: widget.iconPoint?.yPercent ?? 0.5,
        mqttTopic: _topicController.text.trim(),
        iconForTrue: _iconForTrue!,
        iconForFalse: _iconForFalse!,
      );
      widget.onSave(newPoint);
      Navigator.of(context).pop();
    }
  }

  Future<void> _showMetricPicker() async {
    final selectedTopic = await showDialog<String>(
      context: context,
      builder: (context) => MetricPickerDialog(provider: widget.provider),
    );
    if (selectedTopic != null && mounted) {
      setState(() {
        _topicController.text = selectedTopic;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(widget.iconPoint == null
          ? l10n.layoutEditor_addStatefulIcon
          : l10n.layoutEditor_edit),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _topicController,
                  readOnly: true,
                  onTap: _showMetricPicker,
                  decoration: InputDecoration(
                      labelText: l10n.layoutEditor_selectMetric,
                      suffixIcon: const Icon(Icons.arrow_drop_down)),
                  validator: (val) =>
                      val!.isEmpty ? l10n.layoutEditor_topicRequired : null,
                ),
                const SizedBox(height: 16),
                IconPickerTile(
                  label: l10n.layoutEditor_iconForTrue,
                  iconHex: _iconForTrue,
                  onTap: () async {
                    final selected = await showIconPickerDialog(
                      context,
                      initialIconCodepoint: _iconForTrue,
                    );
                    if (selected != null && mounted) {
                      setState(() => _iconForTrue = selected);
                    }
                  },
                ),
                IconPickerTile(
                  label: l10n.layoutEditor_iconForFalse,
                  iconHex: _iconForFalse,
                  onTap: () async {
                    final selected = await showIconPickerDialog(
                      context,
                      initialIconCodepoint: _iconForFalse,
                    );
                    if (selected != null && mounted) {
                      setState(() => _iconForFalse = selected);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        if (widget.iconPoint != null)
          TextButton(
            onPressed: () {
              widget.onRemove(widget.iconPoint!.id);
              Navigator.of(context).pop();
            },
            child: Text(l10n.layoutEditor_remove,
                style: TextStyle(color: AppColors.danger)),
          ),
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.serverSettings_cancel)),
        ElevatedButton(
            onPressed: _submit, child: Text(l10n.vehicleManagement_save)),
      ],
    );
  }
}
