import 'package:ovms_connect/core/models/config_models.dart';
import 'package:ovms_connect/core/services/config_command_service.dart';
import 'package:ovms_connect/core/services/config_service.dart';

/// Reads and writes the module's configuration files through
/// [ConfigCommandService], i.e. `config …` console commands.
mixin ConfigManagementMixin implements ConfigProviderHost {
  ConfigCommandService? _commandService;

  ConfigService get _configService => _commandService ??= ConfigCommandService(this);

  Future<List<ConfigFile>> getConfigFiles() async {
    return await _configService.getConfigFiles();
  }

  Future<ConfigFileDetail> getConfigItems(String filename) async {
    return await _configService.getConfigItems(filename);
  }

  /// Returns whether it succeeded.
  Future<bool> setConfigValue(String filename, String key, String value) async {
    return await _configService.setConfigValue(filename, key, value);
  }

  /// Removes an item, which resets it to its default. Returns whether it
  /// succeeded.
  Future<bool> removeConfigValue(String filename, String key) async {
    return await _configService.removeConfigValue(filename, key);
  }
}
