import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// Consent gate for a command that arrived over `ovmsconnect://execute`.
///
/// The intent filter is `BROWSABLE`, so any app or web page can open the link,
/// and the raw-command form bypasses the PIN check of custom commands. Users
/// with unattended automations can turn the prompt off in settings. Shortcuts
/// signed by the app skip this dialog (`ShortcutTokenService`).
///
/// Must show the whole command: the dialog scrolls instead of truncating, and
/// control characters are drawn visibly ([visibleControlCharacters]).
class DeepLinkCommandDialog extends StatelessWidget {
  final String? vehicleId;
  final String commandLabel;

  const DeepLinkCommandDialog({
    super.key,
    required this.vehicleId,
    required this.commandLabel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return AlertDialog(
      icon: Icon(Icons.link_off_outlined, color: AppColors.warning),
      title: Text(l10n.deepLink_confirmTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.deepLink_confirmBody, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
          if (vehicleId != null && vehicleId!.isNotEmpty)
            _DetailRow(
                label: l10n.deepLink_confirmVehicle,
                value: visibleControlCharacters(vehicleId!)),
          _DetailRow(
              label: l10n.deepLink_confirmCommand,
              value: visibleControlCharacters(commandLabel)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.deepLink_confirmCancel),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.deepLink_confirmRun),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: AppColors.textTertiary),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontFamily: 'RobotoMono'),
            ),
          ),
        ],
      ),
    );
  }
}

/// [text] with control characters drawn as their Unicode symbols (line feed as
/// `␊`, DEL as `␡`) and invisible formatting or direction marks as `<U+xxxx>`,
/// so a confirmation shows all of what runs.
String visibleControlCharacters(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    if (rune < 0x20) {
      out.writeCharCode(0x2400 + rune);
    } else if (rune == 0x7F) {
      out.writeCharCode(0x2421);
    } else if ((rune >= 0x80 && rune < 0xA0) ||
        (rune >= 0x200B && rune <= 0x200F) ||
        (rune >= 0x202A && rune <= 0x202E) ||
        (rune >= 0x2060 && rune <= 0x2069) ||
        rune == 0xFEFF) {
      out.write('<U+${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}>');
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// True when the user approved the command; dismissing counts as refusal.
Future<bool> showDeepLinkCommandDialog(
  BuildContext context, {
  required String? vehicleId,
  required String commandLabel,
}) async {
  final approved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DeepLinkCommandDialog(
      vehicleId: vehicleId,
      commandLabel: commandLabel,
    ),
  );
  return approved ?? false;
}
