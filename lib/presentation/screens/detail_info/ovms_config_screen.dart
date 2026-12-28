import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/models/config_models.dart';
import 'package:ovms_connect/core/models/ovms_known_params.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/presentation/screens/detail_info/ovms_config_detail_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/module_line_resolution.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_bound_page.dart';

class _SearchResult {
  final ConfigFile file;
  final OvmsParamInstance? instance; // from the known-params catalog
  final ConfigItem? deviceItem;      // from the device

  const _SearchResult.file(this.file) : instance = null, deviceItem = null;
  const _SearchResult.instance(this.file, this.instance) : deviceItem = null;
  const _SearchResult.deviceItem(this.file, this.deviceItem) : instance = null;

  bool get isFile => instance == null && deviceItem == null;
  bool get isKnownInstance => instance != null;
  bool get isDeviceItem => deviceItem != null;
}

class OvmsConfigScreen extends StatefulWidget {
  const OvmsConfigScreen({super.key});

  @override
  State<OvmsConfigScreen> createState() => _OvmsConfigScreenState();
}

class _OvmsConfigScreenState extends State<OvmsConfigScreen>
    with ModuleLineResolution {
  bool _isLoading = false;
  List<ConfigFile> _configFiles = [];
  String? _errorMessage;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Items of all config files, loaded in the background for the search.
  final Map<String, ConfigFileDetail> _fileDetails = {};
  bool _allFilesLoading = false;

  // Language of the known-param descriptions, synced with the app locale.
  String _localeCode = 'en';

  @override
  void initState() {
    super.initState();
    _loadConfigFiles();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _localeCode = Localizations.localeOf(context).languageCode;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadConfigFiles() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final ovmsProvider = context.read<OvmsDataProvider>();
      resolveModuleLine(ovmsProvider);
      final files = await ovmsProvider.getConfigFiles();

      if (mounted) {
        setState(() {
          _configFiles = files;
          _isLoading = false;
        });
        unawaited(_loadAllFileItems(files, ovmsProvider));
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

  Future<void> _loadAllFileItems(List<ConfigFile> files, OvmsDataProvider provider) async {
    if (_allFilesLoading) return;
    _allFilesLoading = true;

    // Write-only files (passwords) return no useful data.
    final readable = files.where((f) => f.readable).toList();

    for (final file in readable) {
      if (!mounted) break;
      try {
        final detail = await provider.getConfigItems(file.name);
        if (mounted && detail.items.isNotEmpty) {
          setState(() => _fileDetails[file.name] = detail);
        }
      } catch (_) {
        // One unreadable file must not stop the search index.
      }
    }

    _allFilesLoading = false;
  }

  List<_SearchResult> get _searchResults {
    final q = _searchQuery.toLowerCase();
    final results = <_SearchResult>[];

    for (final file in _configFiles) {
      final known = OvmsKnownParams.forName(file.name);
      final detail = _fileDetails[file.name]; // null while loading

      bool anyItemResult = false;

      // 1. Device items.
      if (detail != null) {
        final configuredKeys = detail.items.map((i) => i.key).toSet();
        for (final item in detail.items) {
          final keyMatch = item.key.toLowerCase().contains(q);
          final valueMatch = item.value != null && item.value!.toLowerCase().contains(q);
          final knownInst = knownInstanceOn(file.name, item.key, moduleLine);
          final descMatch = knownInst != null &&
              knownInst.description(_localeCode).toLowerCase().contains(q);
          if (keyMatch || valueMatch || descMatch) {
            results.add(_SearchResult.deviceItem(file, item));
            anyItemResult = true;
          }
        }

        // 2. Unset known params. They lead to a write, so by the confirmed
        // line only.
        if (known != null) {
          for (final inst in knownInstancesOn(known, confirmedLine)) {
            if (configuredKeys.contains(inst.key)) continue; // already shown above
            if (inst.key.toLowerCase().contains(q) ||
                inst.description(_localeCode).toLowerCase().contains(q)) {
              results.add(_SearchResult.instance(file, inst));
              anyItemResult = true;
            }
          }
        }
      } else {
        // Device items not loaded yet: fall back to the static catalog.
        if (known != null) {
          for (final inst in knownInstancesOn(known, confirmedLine)) {
            if (inst.key.toLowerCase().contains(q) ||
                inst.description(_localeCode).toLowerCase().contains(q)) {
              results.add(_SearchResult.instance(file, inst));
              anyItemResult = true;
            }
          }
        }
      }

      // 3. No item matched: show the file if its name or description does.
      if (!anyItemResult) {
        final fileNameMatch = file.name.toLowerCase().contains(q);
        final fileDescMatch = file.description.toLowerCase().contains(q) ||
            (known != null &&
                known.description(_localeCode).toLowerCase().contains(q));
        if (fileNameMatch || fileDescMatch) {
          results.add(_SearchResult.file(file));
        }
      }
    }

    return results;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.ovmsConfig_title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: l10n.ovmsConfig_searchHint,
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
        onRefresh: _loadConfigFiles,
        child: _buildBody(l10n, theme),
      ),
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
              ElevatedButton(onPressed: _loadConfigFiles, child: Text(l10n.ovmsConfig_refreshing)),
            ],
          ),
        ),
      );
    }

    if (_configFiles.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.folder_open, size: 48, color: theme.colorScheme.onSurface.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(l10n.ovmsConfig_noItems, style: theme.textTheme.titleMedium),
          ],
        ),
      );
    }

    if (_searchQuery.isNotEmpty) {
      final results = _searchResults;
      if (results.isEmpty) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.search_off, size: 48, color: theme.colorScheme.onSurface.withValues(alpha: 0.5)),
              const SizedBox(height: 16),
              Text(l10n.ovmsConfig_searchNoResults(_searchQuery), style: theme.textTheme.titleMedium),
            ],
          ),
        );
      }

      return ListView.builder(
        padding: withBottomSystemInset(context, const EdgeInsets.fromLTRB(16, 8, 16, 16)),
        itemCount: results.length,
        itemBuilder: (context, index) {
          final result = results[index];
          if (result.isFile) {
            return _buildConfigFileCard(result.file, l10n, theme);
          } else if (result.isKnownInstance) {
            return _buildInstanceResult(result.file, result.instance!, theme);
          } else {
            return _buildDeviceItemResult(result.file, result.deviceItem!, theme);
          }
        },
      );
    }

    return ListView.builder(
      padding: withBottomSystemInset(context, const EdgeInsets.fromLTRB(16, 16, 16, 16)),
      itemCount: _configFiles.length,
      itemBuilder: (context, index) => _buildConfigFileCard(_configFiles[index], l10n, theme),
    );
  }

  Widget _buildInstanceResult(ConfigFile file, OvmsParamInstance instance, ThemeData theme) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        dense: true,
        leading: Icon(Icons.settings_outlined, color: AppColors.accentPrimary, size: 20),
        title: Text(
          instance.key,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontFamily: 'DroidSansMono',
            color: AppColors.accentPrimary,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(instance.description(_localeCode),
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 2),
            _fileBadge(file.name, theme),
          ],
        ),
        trailing: const Icon(Icons.chevron_right, size: 18),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VehicleBoundPage(
                child: OvmsConfigDetailScreen(
              configFile: file,
              scrollToKey: instance.key,
            )),
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceItemResult(ConfigFile file, ConfigItem item, ThemeData theme) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        dense: true,
        leading: Icon(Icons.tune, color: AppColors.accentPrimary.withValues(alpha: 0.7), size: 20),
        title: Text(
          item.key,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontFamily: 'DroidSansMono',
            color: AppColors.accentPrimary,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.hasValue)
              Text(
                item.value!,
                style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'DroidSansMono'),
              ),
            const SizedBox(height: 2),
            _fileBadge(file.name, theme),
          ],
        ),
        trailing: const Icon(Icons.chevron_right, size: 18),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VehicleBoundPage(
                child: OvmsConfigDetailScreen(
              configFile: file,
              scrollToKey: item.key,
            )),
          ),
        ),
      ),
    );
  }

  Widget _fileBadge(String name, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.accentPrimary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        name,
        style: theme.textTheme.labelSmall?.copyWith(
          fontFamily: 'DroidSansMono',
          color: AppColors.accentPrimary.withValues(alpha: 0.8),
        ),
      ),
    );
  }

  Widget _buildConfigFileCard(ConfigFile file, AppLocalizations l10n, ThemeData theme) {
    final known = OvmsKnownParams.forName(file.name);
    final knownDescription = known?.description(_localeCode);
    final description = (knownDescription != null && knownDescription.isNotEmpty)
        ? knownDescription
        : file.description;

    return Card(
      margin: const EdgeInsets.only(bottom: 12.0),
      child: ListTile(
        leading: Icon(
          file.isReadOnly ? Icons.lock_outline : Icons.settings_outlined,
          color: file.isReadOnly ? theme.colorScheme.onSurface.withValues(alpha: 0.5) : AppColors.accentPrimary,
        ),
        title: Text(
          file.name,
          style: theme.textTheme.titleMedium?.copyWith(color: AppColors.accentPrimary),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(description, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: file.isReadOnly
                        ? theme.colorScheme.surfaceContainerHighest
                        : AppColors.accentPrimary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    file.isReadOnly ? l10n.ovmsConfig_readOnly : l10n.ovmsConfig_writeable,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: file.isReadOnly ? theme.colorScheme.onSurfaceVariant : AppColors.accentPrimary,
                    ),
                  ),
                ),
                if (known != null && knownInstancesOn(known, confirmedLine).isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      AppLocalizations.of(context)!
                          .ovmsConfig_knownParamCount(knownInstancesOn(known, confirmedLine).length),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VehicleBoundPage(
                child: OvmsConfigDetailScreen(configFile: file)),
          ),
        ),
      ),
    );
  }
}
