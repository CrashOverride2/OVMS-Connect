import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/timezone_regions.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// Opens the region picker as a bottom sheet.
///
/// Returns the region name, the empty string for the phone's own rule, or null
/// when dismissed. Do not collapse the last two: a cancelled tap would change
/// the module's clock.
Future<String?> showTimeZonePicker(
  BuildContext context, {
  required String? selected,
  required String phoneTimezone,
  required int? idfMajor,
}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => TimeZonePickerSheet(
        selected: selected,
        phoneTimezone: phoneTimezone,
        idfMajor: idfMajor,
      ),
    );

/// The zone list with a search box, matching on the whole name with a space
/// read as an underscore ("new york").
///
/// Each row shows the POSIX rule the module actually receives, which makes a
/// wrong pick visible. Results as in [showTimeZonePicker].
class TimeZonePickerSheet extends StatefulWidget {
  const TimeZonePickerSheet({
    super.key,
    required this.selected,
    required this.phoneTimezone,
    required this.idfMajor,
  });

  /// The region currently chosen; null when the phone's rule is in use.
  final String? selected;

  /// The rule this phone is on, shown under the first row.
  final String phoneTimezone;

  /// The module's ESP-IDF major version, so each row shows the rule that would
  /// be written to this module.
  final int? idfMajor;

  @override
  State<TimeZonePickerSheet> createState() => TimeZonePickerSheetState();
}

class TimeZonePickerSheetState extends State<TimeZonePickerSheet> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<TimeZoneRegion> get _matches {
    final needle = _query.text.trim().toLowerCase().replaceAll(' ', '_');
    if (needle.isEmpty) return timeZoneRegions;
    return [
      for (final region in timeZoneRegions)
        if (region.name.toLowerCase().contains(needle)) region,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final matches = _matches;
    final mono = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: AppColors.textTertiary, fontFamily: 'RobotoMono');
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _query,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.moduleSetup_timezoneSearch,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(_query.clear),
                      ),
              ),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              // The phone row, the matches, and an explanation when there are
              // none. The phone row is not filtered: it is the answer for a
              // zone this table cannot name.
              itemCount: matches.length + (matches.isEmpty ? 2 : 1),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return ListTile(
                    leading: Icon(Icons.smartphone,
                        color: AppColors.textTertiary, size: 20),
                    title: Text(l10n.moduleSetup_timezoneFromPhone),
                    subtitle: Text(widget.phoneTimezone, style: mono),
                    trailing: widget.selected == null
                        ? Icon(Icons.check, color: AppColors.accentPrimary)
                        : null,
                    onTap: () => Navigator.of(context).pop(''),
                  );
                }
                if (matches.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    child: Text(l10n.moduleSetup_timezoneNoMatch,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppColors.textTertiary)),
                  );
                }
                final region = matches[index - 1];
                return ListTile(
                  title: Text(region.name),
                  subtitle: Text(region.posixFor(widget.idfMajor), style: mono),
                  trailing: region.name == widget.selected
                      ? Icon(Icons.check, color: AppColors.accentPrimary)
                      : null,
                  onTap: () => Navigator.of(context).pop(region.name),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
