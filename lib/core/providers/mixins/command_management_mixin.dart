import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/models/custom_command.dart';
import 'package:ovms_connect/core/models/predefined_command_customization.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';
import '../ovms_data_provider_base.dart';
import 'package:ovms_connect/core/utils/app_log.dart';


mixin CommandManagementMixin on OvmsDataProviderBase {
  Future<void> loadDashboardCommandSlots() async {
    final key = getDashboardCommandSlotsPrefsKey();
    if (key.isEmpty) {
      dashboardCommandSlots.clear();
      notifyListeners();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final String? slotsString = prefs.getString(key);
    dashboardCommandSlots.clear();
    if (slotsString != null && slotsString.isNotEmpty) {
      try {
        final Map<String, dynamic> slotsJson = jsonDecode(slotsString) as Map<String, dynamic>;
        // Skip slots outside the grid (possible in a restored table): the bar
        // would neither draw them nor count them as empty.
        for (final entry in slotsJson.entries) {
          final slot = int.tryParse(entry.key);
          final id = entry.value;
          if (slot != null && slot >= 0 && slot < numDashboardSlots && id is String) {
            dashboardCommandSlots[slot] = id;
          }
        }
      } catch (e) {
        appLog("Error decoding dashboard command slots from key '$key': $e");
      }
    }
    notifyListeners();
  }

  @override
  Future<void> saveDashboardCommandSlots() async {
    final key = getDashboardCommandSlotsPrefsKey();
    if (key.isEmpty) {
      appLog("Could not save dashboard slots, no active vehicle.");
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final Map<String, String> slotsJson = dashboardCommandSlots.map((key, value) => MapEntry(key.toString(), value));
    await prefs.setString(key, jsonEncode(slotsJson));
  }

  Future<void> assignCommandToDashboardSlot(int slotIndex, String commandIdentifier) async {
    if (slotIndex < 0 || slotIndex >= numDashboardSlots) {
      appLog("Error: Invalid dashboard slot index: $slotIndex");
      return;
    }
    dashboardCommandSlots[slotIndex] = commandIdentifier;
    await saveDashboardCommandSlots();
    notifyListeners();
  }

  Future<void> clearDashboardSlot(int slotIndex) async {
     if (slotIndex < 0 || slotIndex >= numDashboardSlots) {
      appLog("Error: Invalid dashboard slot index: $slotIndex");
      return;
    }
    dashboardCommandSlots.remove(slotIndex);
    await saveDashboardCommandSlots();
    notifyListeners();
  }

  /// Moves the button in cell [from] to cell [to], swapping with whatever sits
  /// there.
  Future<void> moveDashboardSlot(int from, int to) async {
    if (from == to ||
        from < 0 ||
        to < 0 ||
        from >= numDashboardSlots ||
        to >= numDashboardSlots) {
      return;
    }
    final moving = dashboardCommandSlots[from];
    if (moving == null) return;
    final displaced = dashboardCommandSlots[to];
    dashboardCommandSlots[to] = moving;
    if (displaced == null) {
      dashboardCommandSlots.remove(from);
    } else {
      dashboardCommandSlots[from] = displaced;
    }
    // Before the write: the grid ends its drag in this frame and would show the
    // old places.
    notifyListeners();
    await saveDashboardCommandSlots();
  }

  CustomCommand? getCustomCommandById(String id) {
    try {
      return customCommands.firstWhere((cmd) => cmd.id == id);
    } catch (e) {
      return null;
    }
  }

  /// Whether the stored custom commands have been read. Nothing may write them
  /// before that: saving the not yet loaded list would replace them all.
  bool _customCommandsLoaded = false;

  /// Stored entries that did not decode, written back verbatim with every save
  /// so one bad entry costs no others.
  final List<String> _unreadableCustomCommandEntries = [];

  Future<void> loadCustomCommands() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? commandsJson;
    try {
      commandsJson = prefs.getStringList(prefsKeyCustomCommands);
    } catch (e) {
      // Not a list: nothing in it can be read or kept.
      appLog('OvmsDataProvider: Stored custom commands are unreadable, ignored: $e');
    }
    customCommands.clear();
    _unreadableCustomCommandEntries.clear();
    // Safe to save from here on: there is no await before the list is filled.
    _customCommandsLoaded = true;
    if (commandsJson != null) {
      for (final jsonString in commandsJson) {
        try {
          customCommands.add(CustomCommand.fromJson(
              jsonDecode(jsonString) as Map<String, dynamic>));
        } catch (e) {
          _unreadableCustomCommandEntries.add(jsonString);
          appLog('OvmsDataProvider: Kept an unreadable custom command entry as stored: $e');
        }
      }
      customCommands.sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    notifyListeners();
  }

  @override
  Future<void> saveCustomCommands() async {
    if (!_customCommandsLoaded) {
      appLog('OvmsDataProvider: Custom commands not loaded — not overwriting the stored ones.');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final List<String> commandsJson =
        customCommands.map((cmd) => jsonEncode(cmd.toJson())).toList();
    await prefs.setStringList(prefsKeyCustomCommands,
        [...commandsJson, ..._unreadableCustomCommandEntries]);
  }

  Future<bool> addCustomCommand(String name, String commandString,
      {bool needsPin = false, String? iconCodepointHex, String? colorHex}) async {
    if (name.trim().isEmpty || commandString.trim().isEmpty) return false;
    final newCommand = CustomCommand(
      id: uuid.v4(),
      name: name.trim(),
      commandString: commandString.trim(),
      needsPin: needsPin,
      iconCodepointHex: iconCodepointHex,
      colorHex: colorHex,
    );
    customCommands.add(newCommand);
    customCommands.sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    await saveCustomCommands();
    notifyListeners();
    return true;
  }

  Future<void> deleteCustomCommand(String id) async {
    customCommands.removeWhere((cmd) => cmd.id == id);
    bool slotChanged = false;
    dashboardCommandSlots.removeWhere((key, value) {
      if (value == id) {
        slotChanged = true;
        return true;
      }
      return false;
    });
    await saveCustomCommands();
    if (slotChanged) await saveDashboardCommandSlots();
    notifyListeners();
  }

  Future<void> updateCustomCommand(CustomCommand commandToUpdate) async {
    final index = customCommands.indexWhere((cmd) => cmd.id == commandToUpdate.id);
    if (index != -1) {
      customCommands[index] = commandToUpdate;
      customCommands.sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      await saveCustomCommands();
      notifyListeners();
    }
  }

  Future<void> loadPredefinedCommandCustomizations() async {
    final prefs = await SharedPreferences.getInstance();
    final String? json = prefs.getString(prefsKeyPredefinedCommandCustomizations);
    predefinedCommandCustomizations.clear();
    if (json != null && json.isNotEmpty) {
      try {
        final List<dynamic> list = jsonDecode(json) as List<dynamic>;
        for (final item in list) {
          // One by one: a bad entry must not take the rest with it, which the
          // next save would then drop.
          try {
            final customization = PredefinedCommandCustomization.fromJson(item as Map<String, dynamic>);
            predefinedCommandCustomizations[customization.actionId] = customization;
          } catch (e) {
            appLog("Skipping a predefined command customization: $e");
          }
        }
      } catch (e) {
        appLog("Error loading predefined command customizations: $e");
      }
    }
    notifyListeners();
  }

  Future<void> savePredefinedCommandCustomizations() async {
    final prefs = await SharedPreferences.getInstance();
    final List<Map<String, dynamic>> list =
        predefinedCommandCustomizations.values.map((c) => c.toJson()).toList();
    await prefs.setString(prefsKeyPredefinedCommandCustomizations, jsonEncode(list));
  }

  Future<void> updatePredefinedCommandCustomization(
      PredefinedCommandCustomization customization) async {
    predefinedCommandCustomizations[customization.actionId] = customization;
    await savePredefinedCommandCustomizations();
    notifyListeners();
  }

  Future<void> clearPredefinedCommandCustomization(String actionId) async {
    predefinedCommandCustomizations.remove(actionId);
    await savePredefinedCommandCustomizations();
    notifyListeners();
  }
}
