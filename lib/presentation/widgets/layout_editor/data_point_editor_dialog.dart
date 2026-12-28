/// Edits one metric read-out placed on the vehicle image.
library;
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_editor_shared.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/icon_picker_dialog.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_editor_controls.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/metric_picker_dialog.dart';

class DataPointEditorDialog extends StatefulWidget {
  final OvmsDataProvider provider;
  final DataPoint? dataPoint;
  final Function(DataPoint) onSave;
  final Function(String) onRemove;

  const DataPointEditorDialog(
      {super.key,
      required this.provider,
      this.dataPoint,
      required this.onSave,
      required this.onRemove});

  @override
  State<DataPointEditorDialog> createState() => _DataPointEditorDialogState();
}

class _DataPointEditorDialogState extends State<DataPointEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _labelController;
  late TextEditingController _topicController;
  late TextEditingController _unitController;
  String? _selectedIconCodepointHex;
  late double _widthPercent;
  late double _fontSize;

  @override
  void initState() {
    super.initState();
    _labelController =
        TextEditingController(text: widget.dataPoint?.label ?? '');
    _topicController =
        TextEditingController(text: widget.dataPoint?.mqttTopic ?? '');
    _unitController = TextEditingController(text: widget.dataPoint?.unit ?? '');
    _selectedIconCodepointHex = widget.dataPoint?.iconCodepoint;
    _widthPercent = widget.dataPoint?.widthPercent ?? 0.20;
    _fontSize = widget.dataPoint?.fontSize ?? 12.0;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _topicController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      final newPoint = DataPoint(
        id: widget.dataPoint?.id,
        xPercent: widget.dataPoint?.xPercent ?? 0.5,
        yPercent: widget.dataPoint?.yPercent ?? 0.5,
        label: _labelController.text.trim(),
        mqttTopic: _topicController.text.trim(),
        unit: _unitController.text.trim().isNotEmpty
            ? _unitController.text.trim()
            : null,
        iconCodepoint: _selectedIconCodepointHex,
        widthPercent: _widthPercent,
        // Height follows the content automatically; keep any stored value.
        heightPercent: widget.dataPoint?.heightPercent,
        fontSize: _fontSize,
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
    final displayIcon = iconDataFromHex(_selectedIconCodepointHex);

    return AlertDialog(
      title: Text(widget.dataPoint == null
          ? l10n.layoutEditor_addDataPoint
          : l10n.layoutEditor_edit),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _labelController,
                  decoration:
                      InputDecoration(labelText: l10n.layoutEditor_label),
                  validator: (val) =>
                      val!.isEmpty ? l10n.layoutEditor_labelRequired : null,
                ),
                const SizedBox(height: 16),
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
                TextFormField(
                  controller: _unitController,
                  decoration:
                      InputDecoration(labelText: l10n.layoutEditor_unitHint),
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: IconTheme(
                    data: const IconThemeData(size: 32),
                    child: displayIcon ?? const Icon(Icons.add_photo_alternate_outlined),
                  ),
                  title: Text(l10n.layoutEditor_icon),
                  subtitle: Text(l10n.layoutEditor_iconSubtitle),
                  onTap: () async {
                    final selectedIconHex = await showIconPickerDialog(
                      context,
                      initialIconCodepoint: _selectedIconCodepointHex,
                    );
                    if (selectedIconHex != null && mounted) {
                      setState(
                          () => _selectedIconCodepointHex = selectedIconHex);
                    }
                  },
                ),
                const SizedBox(height: 16),
                SliderControl(
                  label: l10n.layoutEditor_width,
                  value: _widthPercent,
                  min: 0.1,
                  max: 0.5,
                  divisions: 8,
                  displayValue: '${(_widthPercent * 100).toStringAsFixed(0)}%',
                  onChanged: (val) => setState(() => _widthPercent = val),
                ),
                const SizedBox(height: 8),
                SliderControl(
                  label: l10n.layoutEditor_fontSize,
                  value: _fontSize,
                  min: 8.0,
                  max: 24.0,
                  divisions: 16,
                  displayValue: _fontSize.toStringAsFixed(0),
                  onChanged: (val) => setState(() => _fontSize = val),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        if (widget.dataPoint != null)
          TextButton(
            onPressed: () {
              widget.onRemove(widget.dataPoint!.id);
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
