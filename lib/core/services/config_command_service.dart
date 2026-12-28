import 'package:ovms_connect/core/models/config_models.dart';
import 'package:ovms_connect/core/services/config_service.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/ovms_command_channel.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// [ConfigService] over shell commands, for firmware versions < 3.3.006.
class ConfigCommandService implements ConfigService {
  final ConfigProviderHost _provider;

  // Keyed by vehicleId (file list) or vehicleId:filename (details).
  final Map<String, List<ConfigFile>> _fileListCache = {};
  final Map<String, ConfigFileDetail> _fileDetailCache = {};

  ConfigCommandService(this._provider);

  String _getCacheKey([String? suffix]) {
    final vehicleId = _provider.activeVehicle?.id ?? 'default';
    return suffix != null ? '$vehicleId:$suffix' : vehicleId;
  }

  /// Drops the cached data for a file after an edit or delete.
  void _invalidateCache(String filename) {
    final key = _getCacheKey(filename);
    _fileDetailCache.remove(key);
    // The file list too, to refresh permissions.
    _fileListCache.remove(_getCacheKey());
  }

  late final OvmsCommandChannel _channel = OvmsCommandChannel(
    responses: _provider.consoleResponseController.stream,
    send: _provider.sendCommand,
    activeVehicleId: () => _provider.activeVehicle?.id,
    logLabel: 'ConfigCommandService',
  );

  Future<String?> _sendCommandAndWaitForResponse(String command,
          {Duration timeout = const Duration(seconds: 15)}) =>
      _channel.send(command, timeout: timeout);

  /// Parses the output of `config list`.
  List<ConfigFile> _parseConfigFileList(String response) {
    final List<ConfigFile> files = [];
    final lines = response.split('\n').where((line) => line.trim().isNotEmpty).toList();

    for (final line in lines) {
      if (line.startsWith('Parameter has been set') ||
          line.startsWith('Error') ||
          line.startsWith('---') ||
          line.trim().isEmpty) {
        continue;
      }

      // Format: "filename    description text"
      final parts = line.trim().split(RegExp(r'\s{2,}')); // Split by 2+ spaces
      if (parts.isEmpty) continue;

      final name = parts[0].trim();
      final description = parts.length > 1 ? parts.sublist(1).join(' ').trim() : name;

      // Permissions are only known once the individual file is listed.
      files.add(ConfigFile(
        name: name,
        description: description,
        readable: true,
        writeable: true,
      ));
    }

    return files;
  }

  /// Parses the output of `config list [filename]`.
  ConfigFileDetail _parseConfigItems(String filename, String response) {
    final lines = response.split('\n').where((line) => line.trim().isNotEmpty).toList();

    if (lines.isEmpty) {
      return ConfigFileDetail(
        file: ConfigFile(name: filename, description: filename, readable: false, writeable: false),
        items: [],
      );
    }

    // First line: "filename (readable writeable)" or "filename (read-only)"
    bool readable = true;
    bool writeable = true;

    if (lines.isNotEmpty) {
      final firstLine = lines[0];
      if (firstLine.contains('read-only') || firstLine.contains('readonly')) {
        writeable = false;
      }
      if (firstLine.contains('readable writeable') || firstLine.contains('readable writable')) {
        readable = true;
        writeable = true;
      }
    }

    final file = ConfigFile(
      name: filename,
      description: filename,
      readable: readable,
      writeable: writeable,
    );

    final List<ConfigItem> items = [];

    for (int i = 1; i < lines.length; i++) {
      final line = lines[i].trim();

      if (line.isEmpty ||
          line.startsWith('Parameter has been set') ||
          line.startsWith('Error') ||
          line.startsWith('---')) {
        continue;
      }

      // Format: "  key: value" or "  key:" (for empty values)
      final colonIndex = line.indexOf(':');
      if (colonIndex == -1) continue;

      final key = line.substring(0, colonIndex).trim();
      final value = line.substring(colonIndex + 1).trim();

      items.add(ConfigItem(
        key: key,
        value: value.isEmpty ? null : value,
        canDelete: writeable,
      ));
    }

    return ConfigFileDetail(file: file, items: items);
  }

  @override
  Future<List<ConfigFile>> getConfigFiles() async {
    final cacheKey = _getCacheKey();

    // Fallback when the module does not answer.
    final cached = _fileListCache[cacheKey];

    try {
      final response = await _sendCommandAndWaitForResponse('config list');

      if (response == null ||
          response.isEmpty ||
          looksLikeShellError(response)) {
        appLog('ConfigCommandService: No response from config list');
        return cached ?? [];
      }

      final files = _parseConfigFileList(response);

      _fileListCache[cacheKey] = files;

      return files;
    } catch (e) {
      appLog('ConfigCommandService: Error getting config files: $e');
      return cached ?? [];
    }
  }

  @override
  Future<ConfigFileDetail> getConfigItems(String filename) async {
    final cacheKey = _getCacheKey(filename);

    // Fallback when the module does not answer.
    final cached = _fileDetailCache[cacheKey];

    final emptyDetail = ConfigFileDetail(
      file: ConfigFile(name: filename, description: filename, readable: false, writeable: false),
      items: [],
    );

    try {
      final response = await _sendCommandAndWaitForResponse('config list $filename');

      // A refusal (`ERROR: cannot lock config store`) must not be parsed and
      // cached as an empty, writeable file.
      if (response == null ||
          response.isEmpty ||
          looksLikeShellError(response)) {
        appLog('ConfigCommandService: No response from config list $filename');
        return cached ?? emptyDetail;
      }

      final detail = _parseConfigItems(filename, response);

      _fileDetailCache[cacheKey] = detail;

      return detail;
    } catch (e) {
      appLog('ConfigCommandService: Error getting config items for $filename: $e');
      return cached ?? emptyDetail;
    }
  }

  /// All config writes go through [ModuleShell]: it quotes keys and values,
  /// refuses control characters (a line break would run a second command) and
  /// detects failure with [looksLikeShellError].
  late final ModuleShell _shell = ModuleShell.over(_channel);

  /// Sets a value. An empty one removes the instance (see
  /// [ModuleShell.configSet]): the firmware applies its default only when
  /// absent.
  @override
  Future<bool> setConfigValue(String filename, String key, String value) =>
      _write('set', filename, () => _shell.configSet(filename, key, value));

  @override
  Future<bool> removeConfigValue(String filename, String key) =>
      _write('rm', filename, () => _shell.configRm(filename, key));

  Future<bool> _write(String verb, String filename,
      Future<ModuleWrite> Function() send) async {
    try {
      final result = await send();
      if (result.ok) {
        _invalidateCache(filename);
      } else {
        appLog('ConfigCommandService: config $verb $filename '
            '${result.silent ? 'got no answer' : result.unquotable ? 'refused: not expressible to the shell' : 'refused by the module'}');
      }
      return result.ok;
    } catch (e) {
      appLog('ConfigCommandService: Error on config $verb: $e');
      return false;
    }
  }
}
