import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/models/config_backup.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/config_restore_dialogs.dart';

/// Offers the account's saved configurations during a PyOVMS setup, before the
/// vehicle list. Returns the chosen one, or null for "later".
Future<ConfigBackupSummary?> showRestoreOfferSheet(
  BuildContext context, {
  required List<ConfigBackupSummary> backups,
}) {
  return showModalBottomSheet<ConfigBackupSummary>(
    context: context,
    isScrollControlled: true,
    builder: (_) => RestoreOfferSheet(backups: backups),
  );
}

class RestoreOfferSheet extends StatefulWidget {
  const RestoreOfferSheet({super.key, required this.backups});

  /// Newest first; the first is preselected.
  final List<ConfigBackupSummary> backups;

  @override
  State<RestoreOfferSheet> createState() => _RestoreOfferSheetState();
}

class _RestoreOfferSheetState extends State<RestoreOfferSheet> {
  late ConfigBackupSummary _selected = widget.backups.first;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.backup_offerTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(l10n.backup_offerBody(widget.backups.length)),
            const SizedBox(height: 12),
            Flexible(
              child: RadioGroup<ConfigBackupSummary>(
                groupValue: _selected,
                onChanged: (value) => setState(() => _selected = value ?? _selected),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final backup in widget.backups)
                      RadioListTile<ConfigBackupSummary>(
                        contentPadding: EdgeInsets.zero,
                        value: backup,
                        title: Text(formatBackupDate(context, backup.createdAt)),
                        subtitle: Text(_describe(l10n, backup),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(l10n.backup_offerHint,
                style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textTertiary)),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(null),
                  child: Text(l10n.backup_offerLater),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(_selected),
                  child: Text(l10n.backup_restoreAction),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _describe(AppLocalizations l10n, ConfigBackupSummary backup) {
    final parts = <String>[
      backup.kind == ConfigBackupKind.auto ? l10n.backup_kindAuto : l10n.backup_kindManual,
      if (backup.label != null && backup.label!.isNotEmpty) backup.label!,
      backup.isThisDevice
          ? l10n.backup_thisDevice
          : (backup.deviceName ?? l10n.backup_unknownDevice),
      if (backup.appVersion != null) l10n.backup_appVersion(backup.appVersion!),
    ];
    return parts.join(' · ');
  }
}
