import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_setting_tables.dart';
import 'package:ovms_connect/presentation/widgets/module_settings_form.dart';

/// The notification types the Pushover reader accepts
/// (`Pushover::NotificationFilter`); `np.*` entries for others are ignored.
const Set<String> pushoverNotificationTypes = {'alert', 'info', 'error', 'data'};

/// One `ep.<event>` value, `<priority>/<message>`, split after the first or
/// second character as in `Pushover::EventListener`. Null when the firmware
/// would not read it.
({String priority, String message})? parsePushoverEvent(String value) {
  for (final at in const [1, 2]) {
    if (value.length > at && value[at] == '/') {
      final priority = value.substring(0, at);
      if (pushoverPriorityChoices.any((c) => c.value == priority)) {
        return (priority: priority, message: value.substring(at + 1));
      }
    }
  }
  return null;
}

/// The problem with an `np.*` name, or null: it must be a known type,
/// optionally one `/subtype`, no spaces.
String? pushoverNotificationNameProblem(AppLocalizations l10n, String name) {
  if (name.isEmpty || name.contains(RegExp(r'\s'))) {
    return l10n.modulePushover_nameInvalid;
  }
  final type = name.split('/').first;
  if (!pushoverNotificationTypes.contains(type)) {
    return l10n.modulePushover_typeInvalid;
  }
  return null;
}

/// Pushover (`pushover.cpp`, `web_cfg_pushover.cpp`): account, sounds and
/// emergency repeat ([pushoverSections]), plus editable lists of priorities per
/// notification (`np.<type>[/<subtype>]`) and messages per event
/// (`ep.<event>` → `<priority>/<text>`).
///
/// Event messages are read-only on V2, where `mp_encode` may have turned a
/// comma into `;`. The test (`pushover msg`) is answered once queued, so it
/// proves the module took it, not that Pushover delivered it.
class PushoverSettingsScreen extends StatefulWidget {
  const PushoverSettingsScreen({super.key, @visibleForTesting this.shell});

  final ModuleShell? shell;

  @override
  State<PushoverSettingsScreen> createState() => _PushoverSettingsScreenState();
}

class _PushoverSettingsScreenState extends State<PushoverSettingsScreen> {
  final GlobalKey<ModuleSettingsFormState> _form = GlobalKey();
  late final ModuleShell _shell =
      widget.shell ?? ModuleShell(context.read<OvmsDataProvider>());
  bool _busy = false;

  void _say(String message, Color color) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));

  void _report(ModuleWrite result, {String? success}) {
    final l10n = AppLocalizations.of(context)!;
    if (result.ok) {
      if (success != null) _say(success, AppColors.success);
    } else {
      _say(
        result.silent
            ? l10n.moduleForm_noAnswer
            : result.unquotable
                ? l10n.moduleForm_unquotable
                : l10n.moduleForm_rejected(
                    result.output.isEmpty ? '—' : result.output),
        AppColors.danger,
      );
    }
  }

  Future<void> _run(Future<ModuleWrite> Function() write,
      {String? success, bool reload = true}) async {
    setState(() => _busy = true);
    final result = await write();
    if (!mounted) return;
    setState(() => _busy = false);
    _report(result, success: success);
    if (result.ok && reload) await _form.currentState?.reload();
  }

  Future<void> _sendTest() async {
    final l10n = AppLocalizations.of(context)!;
    final String text;
    try {
      text = quoteShellArgument(l10n.modulePushover_testMessage);
    } on UnquotableValueException {
      _report(const ModuleWrite.unquotable());
      return;
    }
    await _run(() => _shell.exec('pushover msg $text 0'),
        success: l10n.modulePushover_testSent, reload: false);
  }

  Future<void> _editNotification({String? name, String? priority}) async {
    // A stored value outside the choices starts on normal; the dropdown would
    // fail its assertion on a value without an item.
    final known = pushoverPriorityChoices.any((c) => c.value == priority);
    final entry = await showDialog<_PushoverEntry>(
      context: context,
      builder: (_) => _PushoverEntryDialog(
          event: false, name: name, priority: known ? priority! : '0'),
    );
    if (entry == null || !mounted) return;
    await _run(() => _shell.configSet('pushover', 'np.${entry.name}', entry.priority));
  }

  Future<void> _editEvent({String? name, String? value}) async {
    final parsed = value == null ? null : parsePushoverEvent(value);
    final entry = await showDialog<_PushoverEntry>(
      context: context,
      builder: (_) => _PushoverEntryDialog(
        event: true,
        name: name,
        priority: parsed?.priority ?? '0',
        message: parsed?.message ?? '',
      ),
    );
    if (entry == null || !mounted) return;
    await _run(() => _shell.configSet(
        'pushover', 'ep.${entry.name}', '${entry.priority}/${entry.message}'));
  }

  Future<void> _remove(String key) => _run(() => _shell.configRm('pushover', key));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final connected = context.select<OvmsDataProvider, bool>(
        (p) => p.connectionStatus == OvmsMqttState.connected);
    final onV2 = context.select<OvmsDataProvider, bool>((p) => p.isV2Mode);
    final enabled = connected && !_busy;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.modulePushover_title),
        actions: [
          IconButton(
            tooltip: l10n.apiError_retry,
            icon: const Icon(Icons.refresh),
            onPressed: () => _form.currentState?.reload(),
          ),
        ],
      ),
      body: ModuleSettingsForm(
        key: _form,
        shell: _shell,
        sections: pushoverSections,
        header: [
          _card(theme, null, [
            _text(theme, l10n.modulePushover_intro, AppColors.textSecondary),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: enabled ? _sendTest : null,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(l10n.modulePushover_test),
                ),
              ),
            ),
          ]),
        ],
        footerBuilder: (context, values) {
          final pushover = values['pushover'] ?? const <String, String>{};
          final notifications = [
            for (final e in pushover.entries)
              if (e.key.startsWith('np.')) e
          ]..sort((a, b) => a.key.compareTo(b.key));
          final events = [
            for (final e in pushover.entries)
              if (e.key.startsWith('ep.')) e
          ]..sort((a, b) => a.key.compareTo(b.key));
          return [
            _card(theme, l10n.modulePushover_sectionNotifications, [
              _text(theme, l10n.modulePushover_notificationsIntro,
                  AppColors.textSecondary),
              if (notifications.isEmpty)
                _text(theme, l10n.modulePushover_empty, AppColors.textTertiary),
              for (final e in notifications)
                ListTile(
                  dense: true,
                  enabled: enabled,
                  title: Text(e.key.substring(3),
                      style: const TextStyle(fontFamily: 'RobotoMono')),
                  subtitle: Text(_priorityLabel(l10n, e.value),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.textSecondary)),
                  trailing: IconButton(
                    tooltip: l10n.modulePushover_remove,
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: enabled ? () => _remove(e.key) : null,
                  ),
                  onTap: () => _editNotification(
                      name: e.key.substring(3), priority: e.value),
                ),
              _addButton(enabled, l10n.modulePushover_addNotification,
                  () => _editNotification()),
            ]),
            _card(theme, l10n.modulePushover_sectionEvents, [
              _text(theme, l10n.modulePushover_eventsIntro,
                  AppColors.textSecondary),
              if (onV2)
                _text(theme, l10n.moduleForm_v2TextReadOnly, AppColors.info),
              if (events.isEmpty)
                _text(theme, l10n.modulePushover_empty, AppColors.textTertiary),
              for (final e in events)
                ListTile(
                  dense: true,
                  enabled: enabled && !onV2,
                  title: Text(e.key.substring(3),
                      style: const TextStyle(fontFamily: 'RobotoMono')),
                  subtitle: Text(_eventLabel(l10n, e.value),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.textSecondary)),
                  trailing: IconButton(
                    tooltip: l10n.modulePushover_remove,
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: enabled ? () => _remove(e.key) : null,
                  ),
                  onTap: () => _editEvent(name: e.key.substring(3), value: e.value),
                ),
              _addButton(enabled && !onV2, l10n.modulePushover_addEvent,
                  () => _editEvent()),
            ]),
          ];
        },
      ),
    );
  }

  String _priorityLabel(AppLocalizations l10n, String value) {
    for (final c in pushoverPriorityChoices) {
      if (c.value == value) return c.label(l10n);
    }
    return value;
  }

  String _eventLabel(AppLocalizations l10n, String value) {
    final parsed = parsePushoverEvent(value);
    if (parsed == null) return value;
    return '${_priorityLabel(l10n, parsed.priority)} · ${parsed.message}';
  }

  Widget _addButton(bool enabled, String label, VoidCallback onPressed) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: enabled ? onPressed : null,
            icon: const Icon(Icons.add),
            label: Text(label),
          ),
        ),
      );

  Widget _text(ThemeData theme, String text, Color color) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Text(text,
            style: theme.textTheme.bodySmall?.copyWith(color: color)),
      );

  Widget _card(ThemeData theme, String? title, List<Widget> children) => Card(
        elevation: theme.cardTheme.elevation,
        shape: theme.cardTheme.shape,
        color: theme.cardTheme.color,
        margin: theme.cardTheme.margin,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text(title,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(color: AppColors.accentPrimary)),
                )
              else
                const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      );
}

class _PushoverEntry {
  const _PushoverEntry(this.name, this.priority, this.message);
  final String name;
  final String priority;
  final String message;
}

/// Adds or edits one `np.*` or `ep.*` row. An existing name is fixed: a rename
/// would create a second instance.
class _PushoverEntryDialog extends StatefulWidget {
  const _PushoverEntryDialog({
    required this.event,
    this.name,
    required this.priority,
    this.message = '',
  });

  final bool event;
  final String? name;
  final String priority;
  final String message;

  @override
  State<_PushoverEntryDialog> createState() => _PushoverEntryDialogState();
}

class _PushoverEntryDialogState extends State<_PushoverEntryDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.name ?? '');
  late final TextEditingController _message =
      TextEditingController(text: widget.message);
  late String _priority = widget.priority;
  String? _nameError;
  String? _messageError;

  @override
  void dispose() {
    _name.dispose();
    _message.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    final name = _name.text.trim();
    final message = _message.text.trim();
    // An existing row's name field is not shown, so an error there could not be
    // seen or fixed.
    final nameProblem = widget.name != null
        ? null
        : widget.event
            ? (name.isEmpty || name.contains(RegExp(r'\s'))
                ? l10n.modulePushover_nameInvalid
                : null)
            : pushoverNotificationNameProblem(l10n, name);
    final messageProblem = widget.event && message.isEmpty
        ? l10n.modulePushover_messageEmpty
        : null;
    if (nameProblem != null || messageProblem != null) {
      setState(() {
        _nameError = nameProblem;
        _messageError = messageProblem;
      });
      return;
    }
    Navigator.pop(context, _PushoverEntry(name, _priority, message));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final adding = widget.name == null;
    return AlertDialog(
      title: Text(adding
          ? (widget.event
              ? l10n.modulePushover_addEvent
              : l10n.modulePushover_addNotification)
          : widget.name!),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (adding)
              TextField(
                controller: _name,
                autofocus: true,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: widget.event
                      ? l10n.modulePushover_eventName
                      : l10n.modulePushover_notificationName,
                  errorText: _nameError,
                  errorMaxLines: 3,
                ),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _priority,
              isExpanded: true,
              decoration:
                  InputDecoration(labelText: l10n.modulePushover_priority),
              items: [
                for (final c in pushoverPriorityChoices)
                  DropdownMenuItem(
                    value: c.value,
                    child: Text(c.label(l10n), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _priority = v ?? _priority),
            ),
            if (widget.event) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _message,
                autofocus: !adding,
                maxLines: 3,
                minLines: 1,
                decoration: InputDecoration(
                  labelText: l10n.modulePushover_message,
                  errorText: _messageError,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
