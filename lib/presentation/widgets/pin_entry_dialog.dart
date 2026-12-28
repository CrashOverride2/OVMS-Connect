import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';

class PinEntryDialog extends StatefulWidget {
  final String title;
  final String message;

  const PinEntryDialog({
    super.key,
    this.title = "Enter PIN",
    this.message = "Please enter your vehicle PIN to proceed.",
  });

  @override
  State<PinEntryDialog> createState() => _PinEntryDialogState();
}

class _PinEntryDialogState extends State<PinEntryDialog> {
  final _pinController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscureText = true;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _submitPin() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop(_pinController.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(widget.message, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 20),
              TextFormField(
                controller: _pinController,
                obscureText: _obscureText,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: TextStyle(color: AppColors.textPrimary, fontFamily: 'monospace', letterSpacing: 2.0, fontSize: 18),
                decoration: InputDecoration( 
                  labelText: 'PIN',
                  suffixIcon: IconButton(
                    tooltip: _obscureText
                        ? AppLocalizations.of(context)!.a11y_showPassword
                        : AppLocalizations.of(context)!.a11y_hidePassword,
                    icon: Icon(
                      _obscureText ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      color: AppColors.textTertiary,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscureText = !_obscureText;
                      });
                    },
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'PIN cannot be empty';
                  }
                  if (value.trim().length < 4) {
                    return 'PIN must be at least 4 digits';
                  }
                  return null;
                },
                autofocus: true,
                onFieldSubmitted: (_) => _submitPin(),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          child: Text(AppLocalizations.of(context)!.common_cancel),
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
        ElevatedButton(
          onPressed: _submitPin,
          child: Text(AppLocalizations.of(context)!.common_submit),
        ),
      ],
    );
  }
}

Future<String?> showPinEntryDialog(BuildContext context, {String? title, String? message}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) {
      return PinEntryDialog(
        title: title ?? "Enter PIN",
        message: message ?? "Please enter your vehicle PIN to proceed.",
      );
    },
  );
}