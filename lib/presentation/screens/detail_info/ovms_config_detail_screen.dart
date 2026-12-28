import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/models/config_models.dart';
import 'package:ovms_connect/core/models/ovms_known_params.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/presentation/screens/detail_info/module_line_resolution.dart';
import 'package:ovms_connect/presentation/widgets/config_value_editor_dialog.dart';
import 'package:ovms_connect/presentation/widgets/config_add_item_dialog.dart';

class OvmsConfigDetailScreen extends StatefulWidget {
  final ConfigFile configFile;
  final String? scrollToKey;

  const OvmsConfigDetailScreen({
    super.key,
    required this.configFile,
    this.scrollToKey,
  });

  @override
  State<OvmsConfigDetailScreen> createState() => _OvmsConfigDetailScreenState();
}

class _OvmsConfigDetailScreenState extends State<OvmsConfigDetailScreen>
    with ModuleLineResolution {
  bool _isLoading = false;
  ConfigFileDetail? _configDetail;
  String? _errorMessage;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  final GlobalKey _targetItemKey = GlobalKey();
  bool _highlightTarget = false;

  // Language of the known-param descriptions, synced with the app locale.
  String _localeCode = 'en';

  @override
  void initState() {
    super.initState();
    _loadConfigItems();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _localeCode = Localizations.localeOf(context).languageCode;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadConfigItems({bool preserveScroll = false}) async {
    double? savedScrollPosition;
    if (preserveScroll && _scrollController.hasClients) {
      savedScrollPosition = _scrollController.offset;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final ovmsProvider = context.read<OvmsDataProvider>();
      resolveModuleLine(ovmsProvider);
      final detail = await ovmsProvider.getConfigItems(widget.configFile.name);

      if (mounted) {
        setState(() {
          _configDetail = detail;
          _isLoading = false;
        });

        if (preserveScroll && savedScrollPosition != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scrollController.hasClients && mounted) {
              _scrollController.jumpTo(savedScrollPosition!.clamp(
                0.0,
                _scrollController.position.maxScrollExtent,
              ));
            }
          });
        } else if (widget.scrollToKey != null && !preserveScroll) {
          // A known key not set on the device is missing from detail.items:
          // pre-fill the search so _filteredItems adds its synthetic row and
          // the GlobalKey gets attached.
          if (detail.items.every((i) => i.key != widget.scrollToKey)) {
            setState(() {
              _searchQuery = widget.scrollToKey!;
              _searchController.text = widget.scrollToKey!;
            });
            // Unset keys are offered by the confirmed line only, so the row
            // may not exist until the module has answered on this page.
            await confirmedModuleLine();
            if (!mounted) return;
          }
          _scrollAndHighlightTarget();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _scrollAndHighlightTarget() {
    // The target must be in the filtered list (device or synthetic row).
    if (_filteredItems.every((i) => i.key != widget.scrollToKey)) return;

    // The Column builds all children eagerly, so the GlobalKey's context is
    // valid after one frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _targetItemKey.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
        alignment: 0.25,
      );
      setState(() => _highlightTarget = true);
      Future.delayed(const Duration(milliseconds: 1800), () {
        if (mounted) setState(() => _highlightTarget = false);
      });
    });
  }

  /// Refuses a write over V2: the firmware's `mp_encode` may have turned commas
  /// in the values read into `;` (up to 3.3.006, or with `[server.v2]
  /// workaround.legacy_field_enc`), and the app cannot tell. An open page can
  /// drop from a direct link to V2, so call it before and after the dialog.
  bool _refuseOnV2(AppLocalizations l10n) {
    if (!context.read<OvmsDataProvider>().isV2Mode) return false;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l10n.ovmsConfig_v2Refused),
        backgroundColor: AppColors.danger,
      ));
    return true;
  }

  /// A synthetic row of [_filteredItems]: a catalog key the module does not
  /// store yet.
  bool _isUnsetRow(ConfigItem item) => item.value == null && !item.canDelete;

  Future<void> _handleEdit(ConfigItem item) async {
    final l10n = AppLocalizations.of(context)!;
    if (_refuseOnV2(l10n)) return;
    // A stored row is described by the module's latest answer and written as
    // typed; no default is filled in.
    var line = moduleLine;
    if (_isUnsetRow(item)) {
      // First write of a catalog key depends on the line: wait for the
      // module's answer and refuse a key that line does not read.
      final asked = await lineForWrite();
      if (!asked.proceed || !mounted) return;
      line = asked.line;
      final param = OvmsKnownParams.forName(widget.configFile.name);
      final inCatalog =
          param?.knownInstances.any((i) => i.key == item.key) ?? false;
      final offered = param != null &&
          knownInstancesOn(param, line).any((i) => i.key == item.key);
      if (inCatalog && !offered) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(line == null
                ? l10n.ovmsConfig_firmwareUnknownList
                : l10n.ovmsConfig_notReadByModule),
            backgroundColor: AppColors.warning,
          ));
        return;
      }
    }
    final known = knownInstanceOn(widget.configFile.name, item.key, line);

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => ConfigValueEditorDialog(
        title: l10n.ovmsConfig_editItemTitle,
        initialKey: item.key,
        initialValue: item.value ?? '',
        keyEditable: false,
        description: known?.description(_localeCode),
        firmwareNote: configFirmwareNote(known, line, l10n),
      ),
    );

    if (result != null && mounted) {
      await _saveValue(result['key']!, result['value']!);
    }
  }

  Future<void> _handleAdd() async {
    if (_refuseOnV2(AppLocalizations.of(context)!)) return;
    // The dialog prefills the picked row's default as the value to write, so
    // it needs the confirmed line.
    final asked = await lineForWrite();
    if (!asked.proceed || !mounted) return;
    final firmware = asked.line;
    // Read after the wait: a reload may have landed meanwhile.
    final existingKeys = _configDetail?.items.map((i) => i.key).toSet() ?? {};

    final result = await showConfigAddItemDialog(
      context,
      configFileName: widget.configFile.name,
      existingKeys: existingKeys,
      firmware: firmware,
    );

    if (result != null && mounted) {
      await _saveValue(result['key']!, result['value']!);
    }
  }

  Future<void> _saveValue(String key, String value) async {
    final l10n = AppLocalizations.of(context)!;
    if (_refuseOnV2(l10n)) return;
    // The service refuses these too, but only as a generic failed save.
    if (!isShellExpressible(key) || !isShellExpressible(value)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(l10n.moduleForm_unquotable),
          backgroundColor: AppColors.danger,
        ));
      return;
    }
    final ovmsProvider = context.read<OvmsDataProvider>();

    try {
      final success = await ovmsProvider.setConfigValue(
        widget.configFile.name,
        key,
        value,
      );

      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.ovmsConfig_saveSuccess), backgroundColor: AppColors.success),
          );
          await _loadConfigItems(preserveScroll: true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.ovmsConfig_saveError), backgroundColor: AppColors.danger),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${l10n.ovmsConfig_saveError}: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  Future<void> _handleDelete(ConfigItem item) async {
    final l10n = AppLocalizations.of(context)!;
    if (_refuseOnV2(l10n)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.ovmsConfig_deleteConfirm),
        content: Text(l10n.ovmsConfig_deleteConfirmMessage(item.key)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.ovmsConfig_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(l10n.ovmsConfig_delete),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      if (_refuseOnV2(l10n)) return;
      final ovmsProvider = context.read<OvmsDataProvider>();

      try {
        final success = await ovmsProvider.removeConfigValue(
          widget.configFile.name,
          item.key,
        );

        if (mounted) {
          if (success) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.ovmsConfig_deleteSuccess), backgroundColor: AppColors.success),
            );
            await _loadConfigItems(preserveScroll: true);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.ovmsConfig_deleteError), backgroundColor: AppColors.danger),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${l10n.ovmsConfig_deleteError}: $e'), backgroundColor: AppColors.danger),
          );
        }
      }
    }
  }

  List<ConfigItem> get _filteredItems {
    if (_configDetail == null) return [];

    if (_searchQuery.isEmpty) return _configDetail!.items;

    final q = _searchQuery.toLowerCase();

    final matched = _configDetail!.items.where((item) {
      if (item.key.toLowerCase().contains(q)) return true;
      if (item.value != null && item.value!.toLowerCase().contains(q)) return true;
      final inst = knownInstanceOn(widget.configFile.name, item.key, moduleLine);
      return inst != null &&
          inst.description(_localeCode).toLowerCase().contains(q);
    }).toList();

    // Matching known params that are unset, so the user can find and set them.
    final knownParam = OvmsKnownParams.forName(widget.configFile.name);
    if (knownParam != null && (_configDetail!.file.writeable)) {
      final configuredKeys = _configDetail!.items.map((i) => i.key).toSet();
      // Offered for writing, so by the confirmed line only.
      for (final inst in knownInstancesOn(knownParam, confirmedLine)) {
        if (configuredKeys.contains(inst.key)) continue;
        if (inst.key.toLowerCase().contains(q) ||
            inst.description(_localeCode).toLowerCase().contains(q)) {
          // Synthetic row: a null value means "not set".
          matched.add(ConfigItem(key: inst.key, value: null, canDelete: false));
        }
      }
    }

    return matched;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final knownParam = OvmsKnownParams.forName(widget.configFile.name);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.configFile.name,
              style: theme.textTheme.titleMedium?.copyWith(color: AppColors.accentPrimary, fontFamily: 'DroidSansMono'),
            ),
            if (knownParam != null)
              Text(
                knownParam.description(_localeCode).split('.').first,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurface.withValues(alpha: 0.7)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: l10n.ovmsConfig_searchParametersHint,
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: l10n.a11y_clearSearch,
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadConfigItems,
        child: _buildBody(l10n, theme),
      ),
      floatingActionButton: _configDetail != null && _configDetail!.file.writeable
          ? FloatingActionButton.extended(
              // Disabled while a write waits for the module's line.
              onPressed: awaitingModuleLine ? null : _handleAdd,
              icon: awaitingModuleLine
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add),
              label: Text(AppLocalizations.of(context)!.ovmsConfig_add),
            )
          : null,
    );
  }

  Widget _buildBody(AppLocalizations l10n, ThemeData theme) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l10n.ovmsConfig_loading, style: theme.textTheme.bodyMedium),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 16),
              Text(l10n.ovmsConfig_loadError, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(_errorMessage!, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _loadConfigItems, child: Text(l10n.ovmsConfig_refreshing)),
            ],
          ),
        ),
      );
    }

    if (_configDetail == null || _configDetail!.isEmpty) {
      return _buildEmptyState(l10n, theme);
    }

    final items = _filteredItems;

    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 48, color: theme.colorScheme.onSurface.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(AppLocalizations.of(context)!.ovmsConfig_noResults(_searchQuery),
                style: theme.textTheme.titleMedium),
          ],
        ),
      );
    }

    // Column instead of ListView: every child must be built so that
    // GlobalKey.currentContext is non-null for Scrollable.ensureVisible.
    // Config files are small (<50 items).
    final lineNote = _unknownLineNote(l10n);
    return SingleChildScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: withBottomSystemInset(context, const EdgeInsets.fromLTRB(16, 16, 16, 88)),
      child: Column(
        children: [
          if (lineNote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: lineNote,
            ),
          ...items.map((item) => _buildConfigItemCard(item, l10n, theme)),
        ],
      ),
    );
  }

  /// Explains why keys that differ by firmware line are withheld: the module
  /// did not state its line. Null when nothing is withheld.
  Widget? _unknownLineNote(AppLocalizations l10n) {
    final known = OvmsKnownParams.forName(widget.configFile.name);
    if (!moduleLineUnanswered || known == null || !hasPerLineRows(known)) {
      return null;
    }
    return ConfigFirmwareNote(l10n.ovmsConfig_firmwareUnknownList);
  }

  Widget _buildEmptyState(AppLocalizations l10n, ThemeData theme) {
    final known = OvmsKnownParams.forName(widget.configFile.name);
    final canAdd = _configDetail?.file.writeable ?? false;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 48, color: theme.colorScheme.onSurface.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(l10n.ovmsConfig_noItems, style: theme.textTheme.titleMedium),
            if (_unknownLineNote(l10n) case final note?) ...[
              const SizedBox(height: 12),
              note,
            ],
            if (known != null && knownInstancesOn(known, confirmedLine).isNotEmpty && canAdd) ...[
              const SizedBox(height: 8),
              Text(
                l10n.ovmsConfig_supportedAvailable(
                    knownInstancesOn(known, confirmedLine).length),
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: awaitingModuleLine ? null : _handleAdd,
                icon: const Icon(Icons.add),
                label: Text(AppLocalizations.of(context)!.ovmsConfig_addParameter),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConfigItemCard(ConfigItem item, AppLocalizations l10n, ThemeData theme) {
    final canEdit = _configDetail?.file.writeable ?? false;
    final knownInstance = knownInstanceOn(widget.configFile.name, item.key, moduleLine);
    final firmwareNote = configFirmwareNote(knownInstance, moduleLine, l10n);
    final isTarget = item.key == widget.scrollToKey;

    return Card(
      key: isTarget ? _targetItemKey : null,
      margin: const EdgeInsets.only(bottom: 12.0),
      color: isTarget && _highlightTarget
          ? AppColors.accentPrimary.withValues(alpha: 0.12)
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.key,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontFamily: 'DroidSansMono',
                          color: AppColors.accentPrimary,
                        ),
                      ),
                      if (knownInstance != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          knownInstance.description(_localeCode),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                      if (firmwareNote != null) ...[
                        const SizedBox(height: 4),
                        ConfigFirmwareNote(firmwareNote),
                      ],
                    ],
                  ),
                ),
                if (canEdit) ...[
                  IconButton(
                    icon: Icon(
                      item.hasValue ? Icons.edit_outlined : Icons.add,
                      size: 20,
                    ),
                    // An unset row waits for the line before it writes.
                    onPressed: _isUnsetRow(item) && awaitingModuleLine
                        ? null
                        : () => _handleEdit(item),
                    tooltip: item.hasValue
                        ? l10n.ovmsConfig_editItem
                        : l10n.ovmsConfig_setParameter,
                  ),
                  if (item.canDelete)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () => _handleDelete(item),
                      color: AppColors.danger,
                      tooltip: l10n.ovmsConfig_deleteItem,
                    ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                if (knownInstance != null) ...[
                  _typeTag(context, knownInstance.type, theme),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    item.hasValue ? item.value! : l10n.ovmsConfig_notSet,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'DroidSansMono',
                      color: item.hasValue
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontStyle: item.hasValue ? FontStyle.normal : FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
            if (knownInstance?.allowedValues != null && (knownInstance!.allowedValues!.length <= 6)) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                children: knownInstance.allowedValues!.map((v) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: item.value == v
                        ? AppColors.accentPrimary.withValues(alpha: 0.25)
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                    border: item.value == v
                        ? Border.all(color: AppColors.accentPrimary.withValues(alpha: 0.5))
                        : null,
                  ),
                  child: Text(v, style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'DroidSansMono',
                    color: item.value == v ? AppColors.accentPrimary : null,
                  )),
                )).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _typeTag(BuildContext context, OvmsValueType type, ThemeData theme) {
    final label = ovmsValueTypeLabel(AppLocalizations.of(context)!, type);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.accentPrimary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label, style: theme.textTheme.labelSmall?.copyWith(color: AppColors.accentPrimary.withValues(alpha: 0.8))),
    );
  }
}
