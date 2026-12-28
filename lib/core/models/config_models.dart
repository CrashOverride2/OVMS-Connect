/// One configuration file (namespace) of the module.
class ConfigFile {
  final String name;
  final String description;
  final bool readable;
  final bool writeable;

  ConfigFile({
    required this.name,
    required this.description,
    required this.readable,
    required this.writeable,
  });

  bool get isReadOnly => readable && !writeable;

  @override
  String toString() {
    return 'ConfigFile(name: $name, description: $description, readable: $readable, writeable: $writeable)';
  }
}

/// A single configuration key-value pair.
class ConfigItem {
  final String key;
  final String? value;
  final bool canDelete;

  ConfigItem({
    required this.key,
    this.value,
    this.canDelete = true,
  });

  bool get hasValue => value != null && value!.isNotEmpty;

  /// Whether the value looks like a yes/no boolean.
  bool get isBooleanValue {
    if (value == null) return false;
    final normalized = value!.toLowerCase().trim();
    return normalized == 'yes' || normalized == 'no';
  }

  /// Whether the value looks numeric.
  bool get isNumericValue {
    if (value == null || value!.isEmpty) return false;
    return double.tryParse(value!) != null;
  }

  @override
  String toString() {
    return 'ConfigItem(key: $key, value: $value, canDelete: $canDelete)';
  }
}

/// A configuration file with all its items.
class ConfigFileDetail {
  final ConfigFile file;
  final List<ConfigItem> items;

  ConfigFileDetail({
    required this.file,
    required this.items,
  });

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;
  int get itemCount => items.length;

  ConfigItem? getItem(String key) {
    try {
      return items.firstWhere((item) => item.key == key);
    } catch (e) {
      return null;
    }
  }

  @override
  String toString() {
    return 'ConfigFileDetail(file: ${file.name}, itemCount: $itemCount)';
  }
}
