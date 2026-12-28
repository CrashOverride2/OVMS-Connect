import 'package:ovms_connect/core/models/module_setting.dart';
import 'package:ovms_connect/core/services/module_shell.dart';
import 'package:ovms_connect/core/services/module_log_files.dart';
import 'package:ovms_connect/core/services/wifi_module_status.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// The tables behind the table-only screens under *Module configuration*.
///
/// Each list mirrors one page of the firmware's web UI (`web_cfg_*.cpp`), but
/// defaults come from the code that consumes the setting (`esp32wifi::AutoInit`,
/// `OvmsVehicle`, `OvmsServerV3`), since the web page's may be wrong.
/// Titles and help are tear-offs so the tables stay `const`.


/// The vehicle types this build carries, from `vehicle list`.
Future<List<ModuleChoice>> loadVehicleTypes(ModuleShell shell) async {
  final output = await shell.run('vehicle list');
  if (output == null || looksLikeShellError(output)) return const [];
  return [
    for (final (code, name) in parseVehicleTypes(output))
      ModuleChoice(code, (_) => '$name ($code)'),
  ];
}

/// The SSIDs in a protected wifi parameter. `wifi.ssid` also holds side entries
/// (`<ssid>.ovms.staticip`, `.ovms.mac`), which are not networks.
Future<List<ModuleChoice>> Function(ModuleShell) loadWifiNames(String param) =>
    (shell) async {
      final names = await shell.configNames(param);
      if (names == null) return const [];
      final networks =
          param == 'wifi.ssid' ? parseWifiClientNames(names).networks : names;
      return [for (final name in networks) ModuleChoice(name, (_) => name)];
    };

// Network: `network` keys the web UI shows on the wifi and cellular pages.

String _netConnCheck(AppLocalizations l) => l.moduleWifi_connCheck;
String _netConnCheckHelp(AppLocalizations l) => l.moduleWifi_connCheckHelp;
String _netConnCheckAuto(AppLocalizations l) => l.moduleWifi_connCheckAuto;
String _netOn(AppLocalizations l) => l.moduleForm_on;
String _netOff(AppLocalizations l) => l.moduleForm_off;
String _netModemPreferOn(AppLocalizations l) => l.moduleWifi_modemPreferOn;
String _netModemPreferOnHelp(AppLocalizations l) =>
    l.moduleWifi_modemPreferOnHelp;

/// `network conncheck.v2v3`, original only (`OvmsNetManager::ConfigChanged`): a
/// link is online only with the V2/V3 server connected. An absent instance means
/// automatic (on while `auto server.v2`/`server.v3` is set or a server runs), so
/// picking *Automatic* removes it. `auto` is never written: the firmware would
/// read it as false.
const ModuleSetting networkConnCheckSetting = ModuleSetting(
  param: 'network',
  key: 'conncheck.v2v3',
  kind: ModuleSettingKind.choice,
  title: _netConnCheck,
  help: _netConnCheckHelp,
  defaultValue: 'auto',
  choices: [
    ModuleChoice('auto', _netConnCheckAuto),
    ModuleChoice(moduleYes, _netOn),
    ModuleChoice(moduleNo, _netOff),
  ],
  only: ModuleFirmware.original,
);

/// `network modem.prefer.on`, both lines (`OvmsNetManager`): while `v.e.on`, the
/// modem is the default route instead of the wifi. Off removes the instance, as
/// on the web page.
const ModuleSetting networkModemPreferOnSetting = ModuleSetting(
  param: 'network',
  key: 'modem.prefer.on',
  kind: ModuleSettingKind.toggle,
  title: _netModemPreferOn,
  help: _netModemPreferOnHelp,
  defaultValue: moduleNo,
);

// Autostart: `web_cfg_autostart.cpp`.

String _autoInit(AppLocalizations l) => l.moduleAuto_init;
String _autoInitHelp(AppLocalizations l) => l.moduleAuto_initHelp;
String _autoInitFull(AppLocalizations l) => l.moduleAuto_initFull;
String _autoInitMinimal(AppLocalizations l) => l.moduleAuto_initMinimal;
String _autoInitOff(AppLocalizations l) => l.moduleAuto_initOff;
String _autoWifiMode(AppLocalizations l) => l.moduleWifi_bootMode;
String _autoWifiModeHelp(AppLocalizations l) => l.moduleWifi_bootModeHelp;
String _wifiAp(AppLocalizations l) => l.moduleWifi_modeAp;
String _wifiClient(AppLocalizations l) => l.moduleWifi_modeClient;
String _wifiApClient(AppLocalizations l) => l.moduleWifi_modeApClient;
String _wifiOff(AppLocalizations l) => l.moduleWifi_modeOff;
String _autoSsidAp(AppLocalizations l) => l.moduleWifi_bootApSsid;
String _autoSsidApHelp(AppLocalizations l) => l.moduleWifi_bootApSsidHelp;
String _autoSsidClient(AppLocalizations l) => l.moduleWifi_bootClientSsid;
String _autoSsidClientHelp(AppLocalizations l) => l.moduleWifi_bootClientSsidHelp;
String _autoModem(AppLocalizations l) => l.moduleAuto_modem;
String _autoModemHelp(AppLocalizations l) => l.moduleAuto_modemHelp;
String _autoVehicleType(AppLocalizations l) => l.moduleVehicle_type;
String _autoVehicleTypeHelp(AppLocalizations l) => l.moduleAuto_vehicleTypeHelp;
String _autoDbc(AppLocalizations l) => l.moduleAuto_dbc;
String _autoDbcHelp(AppLocalizations l) => l.moduleAuto_dbcHelp;
String _autoScripting(AppLocalizations l) => l.moduleAuto_scripting;
String _autoScriptingHelp(AppLocalizations l) => l.moduleAuto_scriptingHelp;
String _autoServerV2(AppLocalizations l) => l.moduleAuto_serverV2;
String _autoServerV3(AppLocalizations l) => l.moduleAuto_serverV3;
String _autoServerV3Help(AppLocalizations l) => l.moduleAuto_serverV3Help;
String _autoExt12v(AppLocalizations l) => l.moduleAuto_ext12v;
String _autoExt12vHelp(AppLocalizations l) => l.moduleAuto_ext12vHelp;
String _autoObd2ecu(AppLocalizations l) => l.moduleAuto_obd2ecu;
String _autoObd2ecuHelp(AppLocalizations l) => l.moduleAuto_obd2ecuHelp;
String _sectionGeneral(AppLocalizations l) => l.moduleAuto_sectionGeneral;
String _sectionNetworking(AppLocalizations l) => l.moduleAuto_sectionNetworking;
String _sectionVehicle(AppLocalizations l) => l.moduleAuto_sectionVehicle;
String _sectionConnections(AppLocalizations l) => l.moduleAuto_sectionConnections;
String _sectionPeripherals(AppLocalizations l) => l.moduleAuto_sectionPeripherals;
String _autoIntro(AppLocalizations l) => l.moduleAuto_intro;

/// The wifi modes `esp32wifi::AutoInit` understands.
const List<ModuleChoice> wifiModeChoices = [
  ModuleChoice('ap', _wifiAp),
  ModuleChoice('client', _wifiClient),
  ModuleChoice('apclient', _wifiApClient),
  ModuleChoice('off', _wifiOff),
];

/// The boot-time wifi mode and the networks it names. Shared with the wifi
/// screen.
final List<ModuleSetting> wifiBootSettings = [
  const ModuleSetting(
    param: 'auto',
    key: 'wifi.mode',
    kind: ModuleSettingKind.choice,
    title: _autoWifiMode,
    help: _autoWifiModeHelp,
    defaultValue: 'ap',
    choices: wifiModeChoices,
    needsRestart: true,
  ),
  ModuleSetting(
    param: 'auto',
    key: 'wifi.ssid.ap',
    kind: ModuleSettingKind.choice,
    title: _autoSsidAp,
    help: _autoSsidApHelp,
    // `AutoInit` falls back to the factory name when nothing is set.
    defaultValue: 'OVMS',
    loadChoices: loadWifiNames('wifi.ap'),
    needsRestart: true,
  ),
  ModuleSetting(
    param: 'auto',
    key: 'wifi.ssid.client',
    kind: ModuleSettingKind.choice,
    title: _autoSsidClient,
    help: _autoSsidClientHelp,
    // Empty means scanning mode: any known network.
    defaultValue: '',
    loadChoices: loadWifiNames('wifi.ssid'),
    needsRestart: true,
  ),
];

/// GPS and the clock from it: `modem` settings, shared by the autostart and the
/// cellular page.
const List<ModuleSetting> modemGpsSettings = [
  ModuleSetting(
    param: 'modem',
    key: 'enable.gps',
    kind: ModuleSettingKind.toggle,
    title: _cellGps,
    help: _cellGpsHelp,
    defaultValue: moduleNo,
  ),
  ModuleSetting(
    param: 'modem',
    key: 'enable.gpstime',
    kind: ModuleSettingKind.toggle,
    title: _cellGpsTime,
    help: _cellGpsTimeHelp,
    defaultValue: moduleNo,
    needsRestart: true,
  ),
];

final List<ModuleSettingSection> autostartSections = [
  const ModuleSettingSection(
    title: _sectionGeneral,
    intro: _autoIntro,
    settings: [
      ModuleSetting(
        param: 'auto',
        key: 'init',
        kind: ModuleSettingKind.choice,
        title: _autoInit,
        help: _autoInitHelp,
        defaultValue: 'yes',
        choices: [
          ModuleChoice('yes', _autoInitFull),
          ModuleChoice('minimal', _autoInitMinimal),
          ModuleChoice('no', _autoInitOff),
        ],
        needsRestart: true,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _sectionNetworking,
    settings: [
      ...wifiBootSettings,
      const ModuleSetting(
        param: 'auto',
        key: 'modem',
        kind: ModuleSettingKind.toggle,
        title: _autoModem,
        help: _autoModemHelp,
        defaultValue: moduleNo,
        needsRestart: true,
      ),
      ...modemGpsSettings,
    ],
  ),
  ModuleSettingSection(
    title: _sectionVehicle,
    settings: [
      ModuleSetting(
        param: 'auto',
        key: 'vehicle.type',
        kind: ModuleSettingKind.choice,
        title: _autoVehicleType,
        help: _autoVehicleTypeHelp,
        loadChoices: loadVehicleTypes,
        needsRestart: true,
      ),
      const ModuleSetting(
        param: 'auto',
        key: 'dbc',
        kind: ModuleSettingKind.toggle,
        title: _autoDbc,
        help: _autoDbcHelp,
        defaultValue: moduleNo,
        needsRestart: true,
      ),
      const ModuleSetting(
        param: 'auto',
        key: 'scripting',
        kind: ModuleSettingKind.toggle,
        title: _autoScripting,
        help: _autoScriptingHelp,
        defaultValue: moduleYes,
        needsRestart: true,
      ),
    ],
  ),
  const ModuleSettingSection(
    title: _sectionConnections,
    settings: [
      ModuleSetting(
        param: 'auto',
        key: 'server.v3',
        kind: ModuleSettingKind.toggle,
        title: _autoServerV3,
        help: _autoServerV3Help,
        defaultValue: moduleNo,
        needsRestart: true,
      ),
      ModuleSetting(
        param: 'auto',
        key: 'server.v2',
        kind: ModuleSettingKind.toggle,
        title: _autoServerV2,
        defaultValue: moduleNo,
        needsRestart: true,
      ),
    ],
  ),
  const ModuleSettingSection(
    title: _sectionPeripherals,
    settings: [
      ModuleSetting(
        param: 'auto',
        key: 'ext12v',
        kind: ModuleSettingKind.toggle,
        title: _autoExt12v,
        help: _autoExt12vHelp,
        defaultValue: moduleNo,
        needsRestart: true,
      ),
      ModuleSetting(
        param: 'auto',
        key: 'obd2ecu',
        kind: ModuleSettingKind.choice,
        title: _autoObd2ecu,
        help: _autoObd2ecuHelp,
        choices: [
          ModuleChoice('can1', _can1),
          ModuleChoice('can2', _can2),
          ModuleChoice('can3', _can3),
          ModuleChoice('can4', _can4),
        ],
        needsRestart: true,
      ),
    ],
  ),
];

String _can1(AppLocalizations l) => 'can1';
String _can2(AppLocalizations l) => 'can2';
String _can3(AppLocalizations l) => 'can3';
String _can4(AppLocalizations l) => 'can4';

// Vehicle: `web_cfg_vehicle.cpp`.

String _vehIdentity(AppLocalizations l) => l.moduleVehicle_sectionIdentity;
String _vehId(AppLocalizations l) => l.moduleVehicle_id;
String _vehIdHelp(AppLocalizations l) => l.moduleVehicle_idHelp;
String _vehName(AppLocalizations l) => l.moduleVehicle_name;
String _vehNameHelp(AppLocalizations l) => l.moduleVehicle_nameHelp;
String _vehTypeHelp(AppLocalizations l) => l.moduleVehicle_typeHelp;
String _vehPin(AppLocalizations l) => l.moduleVehicle_pin;
String _vehPinHelp(AppLocalizations l) => l.moduleVehicle_pinHelp;
String _veh12v(AppLocalizations l) => l.moduleVehicle_section12v;
String _veh12vIntro(AppLocalizations l) => l.moduleVehicle_section12vIntro;
String _veh12vFactor(AppLocalizations l) => l.moduleVehicle_12vFactor;
String _veh12vFactorHelp(AppLocalizations l) => l.moduleVehicle_12vFactorHelp;
String _veh12vRef(AppLocalizations l) => l.moduleVehicle_12vRef;
String _veh12vRefHelp(AppLocalizations l) => l.moduleVehicle_12vRefHelp;
String _veh12vAlert(AppLocalizations l) => l.moduleVehicle_12vAlert;
String _veh12vAlertHelp(AppLocalizations l) => l.moduleVehicle_12vAlertHelp;
String _veh12vShutdown(AppLocalizations l) => l.moduleVehicle_12vShutdown;
String _veh12vShutdownHelp(AppLocalizations l) => l.moduleVehicle_12vShutdownHelp;
String _veh12vShutdownDelay(AppLocalizations l) => l.moduleVehicle_12vShutdownDelay;
String _veh12vShutdownDelayHelp(AppLocalizations l) =>
    l.moduleVehicle_12vShutdownDelayHelp;
String _veh12vWakeup(AppLocalizations l) => l.moduleVehicle_12vWakeup;
String _veh12vWakeupHelp(AppLocalizations l) => l.moduleVehicle_12vWakeupHelp;
String _veh12vWakeupInterval(AppLocalizations l) =>
    l.moduleVehicle_12vWakeupInterval;
String _veh12vWakeupIntervalHelp(AppLocalizations l) =>
    l.moduleVehicle_12vWakeupIntervalHelp;
String _vehUnits(AppLocalizations l) => l.moduleVehicle_sectionUnits;
String _vehUnitsIntro(AppLocalizations l) => l.moduleVehicle_sectionUnitsIntro;
String _vehUnitsDistance(AppLocalizations l) => l.moduleVehicle_unitsDistance;
String _vehUnitsMetric(AppLocalizations l) => l.unitSystem_metric;
String _vehUnitsImperial(AppLocalizations l) => l.unitSystem_imperial;
String _vehUnitsTemp(AppLocalizations l) => l.moduleVehicle_unitsTemp;
String _vehUnitsCelsius(AppLocalizations l) => l.moduleVehicle_unitsCelsius;
String _vehUnitsFahrenheit(AppLocalizations l) => l.moduleVehicle_unitsFahrenheit;
String _vehUnitsPressure(AppLocalizations l) => l.moduleVehicle_unitsPressure;

/// The distance-family keys `ModuleUnitPreferences` writes together. The shell
/// takes speed and consumption units from keys of their own, so a lone
/// `units.distance miles` would leave km/h beside miles.
const Map<String, (String metric, String imperial)> _distanceFamily = {
  'units.distance': ('km', 'miles'),
  'units.distanceshort': ('meters', 'feet'),
  'units.speed': ('kmph', 'miph'),
  'units.accel': ('kmphps', 'miphps'),
  'units.accelshort': ('mpss', 'ftpss'),
  'units.consumption': ('whpkm', 'whpmi'),
};

String _readDistanceFamily(Map<String, String> vehicle) {
  final distance = vehicle['units.distance'];
  if (distance == null || distance.isEmpty) return '';
  return distance == 'miles' ? 'imperial' : 'metric';
}

Future<ModuleWrite> _writeDistanceFamily(ModuleShell shell, String value) async {
  ModuleWrite last = const ModuleWrite(true, '');
  for (final entry in _distanceFamily.entries) {
    final v = value.isEmpty
        ? ''
        : value == 'imperial'
            ? entry.value.$2
            : entry.value.$1;
    last = await shell.configSet('vehicle', entry.key, v);
    if (!last.ok) return last;
  }
  return last;
}

/// Applies a vehicle type change without a restart, like the web UI:
/// `vehicle module <type>` swaps the running vehicle.
///
/// Runs after the type is stored, so a code the shell cannot take is reported as
/// a failed follow-up, not thrown out of a successful write.
Future<ModuleWrite> _applyVehicleType(ModuleShell shell, String value) async {
  if (value.isEmpty) return const ModuleWrite(true, '');
  final String quoted;
  try {
    quoted = quoteShellArgument(value);
  } on UnquotableValueException {
    return const ModuleWrite.unquotable();
  }
  return shell.exec('vehicle module $quoted');
}

final List<ModuleSettingSection> vehicleSections = [
  ModuleSettingSection(
    title: _vehIdentity,
    settings: [
      ModuleSetting(
        param: 'auto',
        key: 'vehicle.type',
        kind: ModuleSettingKind.choice,
        title: _autoVehicleType,
        help: _vehTypeHelp,
        loadChoices: loadVehicleTypes,
        afterWrite: _applyVehicleType,
      ),
      const ModuleSetting(
        param: 'vehicle',
        key: 'id',
        kind: ModuleSettingKind.text,
        title: _vehId,
        help: _vehIdHelp,
        needsRestart: true,
      ),
      const ModuleSetting(
        param: 'vehicle',
        key: 'name',
        kind: ModuleSettingKind.text,
        title: _vehName,
        help: _vehNameHelp,
      ),
      const ModuleSetting(
        param: 'password',
        key: 'pin',
        kind: ModuleSettingKind.secret,
        title: _vehPin,
        help: _vehPinHelp,
      ),
    ],
  ),
  const ModuleSettingSection(
    title: _veh12v,
    intro: _veh12vIntro,
    settings: [
      ModuleSetting(
        param: 'system.adc',
        key: 'factor12v',
        kind: ModuleSettingKind.decimal,
        title: _veh12vFactor,
        help: _veh12vFactorHelp,
        defaultValue: '195.7',
        min: 175,
        max: 225,
      ),
      ModuleSetting(
        param: 'vehicle',
        key: '12v.ref',
        kind: ModuleSettingKind.decimal,
        title: _veh12vRef,
        help: _veh12vRefHelp,
        defaultValue: '12.6',
        min: 10,
        max: 15,
        unit: 'V',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: '12v.alert',
        kind: ModuleSettingKind.decimal,
        title: _veh12vAlert,
        help: _veh12vAlertHelp,
        defaultValue: '1.6',
        min: 0,
        max: 3,
        unit: 'V',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: '12v.shutdown',
        kind: ModuleSettingKind.decimal,
        title: _veh12vShutdown,
        help: _veh12vShutdownHelp,
        min: 10,
        max: 15,
        unit: 'V',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: '12v.shutdown_delay',
        kind: ModuleSettingKind.integer,
        title: _veh12vShutdownDelay,
        help: _veh12vShutdownDelayHelp,
        defaultValue: '2',
        min: 0,
        max: 60,
        unit: 'min',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: '12v.wakeup',
        kind: ModuleSettingKind.decimal,
        title: _veh12vWakeup,
        help: _veh12vWakeupHelp,
        min: 10,
        max: 15,
        unit: 'V',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: '12v.wakeup_interval',
        kind: ModuleSettingKind.integer,
        title: _veh12vWakeupInterval,
        help: _veh12vWakeupIntervalHelp,
        defaultValue: '60',
        min: 1,
        max: 300,
        unit: 's',
      ),
    ],
  ),
  powerManagementSection,
  powerSavingSection,
  tpmsMappingSection,
  ModuleSettingSection(
    title: _vehUnits,
    intro: _vehUnitsIntro,
    settings: [
      ModuleSetting(
        param: 'vehicle',
        key: 'units.distance',
        kind: ModuleSettingKind.choice,
        title: _vehUnitsDistance,
        defaultValue: 'metric',
        choices: const [
          ModuleChoice('metric', _vehUnitsMetric),
          ModuleChoice('imperial', _vehUnitsImperial),
        ],
        readValue: _readDistanceFamily,
        writeValue: _writeDistanceFamily,
      ),
      const ModuleSetting(
        param: 'vehicle',
        key: 'units.temp',
        kind: ModuleSettingKind.choice,
        title: _vehUnitsTemp,
        // The firmware's own spelling, not a typo here.
        defaultValue: 'celcius',
        choices: [
          ModuleChoice('celcius', _vehUnitsCelsius),
          ModuleChoice('fahrenheit', _vehUnitsFahrenheit),
        ],
      ),
      const ModuleSetting(
        param: 'vehicle',
        key: 'units.pressure',
        kind: ModuleSettingKind.choice,
        title: _vehUnitsPressure,
        defaultValue: 'kpa',
        choices: [
          ModuleChoice('kpa', _kpa),
          ModuleChoice('bar', _bar),
          ModuleChoice('psi', _psi),
        ],
      ),
    ],
  ),
];

String _power(AppLocalizations l) => l.modulePower_section;
String _powerIntro(AppLocalizations l) => l.modulePower_sectionIntro;
String _powerEnabled(AppLocalizations l) => l.modulePower_enabled;
String _powerEnabledHelp(AppLocalizations l) => l.modulePower_enabledHelp;
String _powerWifiOff(AppLocalizations l) => l.modulePower_wifiOff;
String _powerModemOff(AppLocalizations l) => l.modulePower_modemOff;
String _powerOffHelp(AppLocalizations l) => l.modulePower_offHelp;
String _powerShutdown(AppLocalizations l) => l.modulePower_shutdown;
String _powerShutdownHelp(AppLocalizations l) => l.modulePower_shutdownHelp;
String _powerWifiOffIfDisconnected(AppLocalizations l) =>
    l.modulePower_wifiOffIfDisconnected;
String _powerWifiOffIfDisconnectedHelp(AppLocalizations l) =>
    l.modulePower_wifiOffIfDisconnectedHelp;
String _powerModemOffWifi(AppLocalizations l) => l.modulePower_modemOffWifi;
String _powerModemOffWifiHelp(AppLocalizations l) =>
    l.modulePower_modemOffWifiHelp;
String _powerModemWifiFallback(AppLocalizations l) =>
    l.modulePower_modemWifiFallback;
String _powerModemWifiFallbackHelp(AppLocalizations l) =>
    l.modulePower_modemWifiFallbackHelp;
String _powerSaving(AppLocalizations l) => l.modulePower_savingSection;
String _powerSavingIntro(AppLocalizations l) => l.modulePower_savingIntro;
String _powerSavingEnabled(AppLocalizations l) => l.modulePower_savingEnabled;
String _powerSavingEnabledHelp(AppLocalizations l) =>
    l.modulePower_savingEnabledHelp;
String _powerSavingDays(AppLocalizations l) => l.modulePower_savingDays;
String _powerSavingDaysHelp(AppLocalizations l) => l.modulePower_savingDaysHelp;
String _powerSavingTarget(AppLocalizations l) => l.modulePower_savingTarget;
String _powerSavingTargetHelp(AppLocalizations l) =>
    l.modulePower_savingTargetHelp;
String _powerTargetModem(AppLocalizations l) => l.modulePower_targetModem;
String _powerTargetWifi(AppLocalizations l) => l.modulePower_targetWifi;
String _powerTargetBoth(AppLocalizations l) => l.modulePower_targetBoth;
String _powerTargetDeepSleep(AppLocalizations l) =>
    l.modulePower_targetDeepSleep;
String _powerSavingInterval(AppLocalizations l) => l.modulePower_savingInterval;
String _powerSavingIntervalHelp(AppLocalizations l) =>
    l.modulePower_savingIntervalHelp;
String _powerSavingDuration(AppLocalizations l) => l.modulePower_savingDuration;
String _powerSavingDurationHelp(AppLocalizations l) =>
    l.modulePower_savingDurationHelp;
String _powerSavingDeepSleepDays(AppLocalizations l) =>
    l.modulePower_savingDeepSleepDays;
String _powerSavingDeepSleepDaysHelp(AppLocalizations l) =>
    l.modulePower_savingDeepSleepDaysHelp;
String _tpms(AppLocalizations l) => l.moduleVehicle_sectionTpms;
String _tpmsIntro(AppLocalizations l) => l.moduleVehicle_sectionTpmsIntro;
String _tpmsSensorFl(AppLocalizations l) => l.moduleVehicle_tpmsSensorFl;
String _tpmsSensorFr(AppLocalizations l) => l.moduleVehicle_tpmsSensorFr;
String _tpmsSensorRl(AppLocalizations l) => l.moduleVehicle_tpmsSensorRl;
String _tpmsSensorRr(AppLocalizations l) => l.moduleVehicle_tpmsSensorRr;
String _tpmsWheelFl(AppLocalizations l) => l.moduleVehicle_tpmsWheelFl;
String _tpmsWheelFr(AppLocalizations l) => l.moduleVehicle_tpmsWheelFr;
String _tpmsWheelRl(AppLocalizations l) => l.moduleVehicle_tpmsWheelRl;
String _tpmsWheelRr(AppLocalizations l) => l.moduleVehicle_tpmsWheelRr;

/// Vehicle types whose `UsesTpmsSensorMapping()` is true, the only ones with a
/// TPMS mapping. The app cannot ask the running vehicle, so a new one in the
/// firmware needs an entry here.
const Set<String> tpmsMappingVehicleTypes = {'SQ', 'TGTC'};

bool _usesTpmsMapping(Map<String, Map<String, String>> values) =>
    tpmsMappingVehicleTypes.contains(values['auto']?['vehicle.type']);

/// The wheel a sensor position reports for, as the index into the vehicle's TPMS
/// layout (`OvmsVehicle::GetTpmsLayout`, FL FR RL RR for both mapping vehicles).
/// Each position defaults to its own wheel.
const List<ModuleChoice> _tpmsWheels = [
  ModuleChoice('0', _tpmsWheelFl),
  ModuleChoice('1', _tpmsWheelFr),
  ModuleChoice('2', _tpmsWheelRl),
  ModuleChoice('3', _tpmsWheelRr),
];

/// Power management (`powermgmt.cpp`). `ConfigChanged` applies everything at
/// once. The delays do nothing while `power enabled` is off; the WiFi fallback
/// acts either way.
///
/// The original clamps every number (`getClampedUInt`: absent or empty is the
/// default, out of range the bound) and has the WiFi-side rows.
/// `power 12v_shutdown_delay` is read by the fork only; the original uses
/// `vehicle 12v.shutdown_delay`.
const ModuleSettingSection powerManagementSection = ModuleSettingSection(
  title: _power,
  intro: _powerIntro,
  settings: [
    ModuleSetting(
      param: 'power',
      key: 'enabled',
      kind: ModuleSettingKind.toggle,
      title: _powerEnabled,
      help: _powerEnabledHelp,
      defaultValue: moduleNo,
    ),
    ModuleSetting(
      param: 'power',
      key: 'wifioff_delay',
      kind: ModuleSettingKind.integer,
      title: _powerWifiOff,
      help: _powerOffHelp,
      defaultValue: '24',
      min: 0,
      max: 8760,
      unit: 'h',
    ),
    // Written as `no` at mount when absent; read after `enabled`.
    ModuleSetting(
      param: 'power',
      key: 'wifioff_if_disconnected',
      kind: ModuleSettingKind.toggle,
      title: _powerWifiOffIfDisconnected,
      help: _powerWifiOffIfDisconnectedHelp,
      defaultValue: moduleNo,
      only: ModuleFirmware.original,
    ),
    ModuleSetting(
      param: 'power',
      key: 'modemoff_delay',
      kind: ModuleSettingKind.integer,
      title: _powerModemOff,
      help: _powerOffHelp,
      defaultValue: '96',
      min: 0,
      max: 8760,
      unit: 'h',
    ),
    ModuleSetting(
      param: 'power',
      key: 'modemoff_wifi_delay',
      kind: ModuleSettingKind.integer,
      title: _powerModemOffWifi,
      help: _powerModemOffWifiHelp,
      defaultValue: '0',
      min: 0,
      max: 525600,
      unit: 'min',
      only: ModuleFirmware.original,
    ),
    ModuleSetting(
      param: 'power',
      key: 'modem_wifi_fallback',
      kind: ModuleSettingKind.toggle,
      title: _powerModemWifiFallback,
      help: _powerModemWifiFallbackHelp,
      defaultValue: moduleNo,
      only: ModuleFirmware.original,
    ),
    ModuleSetting(
      param: 'power',
      key: '12v_shutdown_delay',
      kind: ModuleSettingKind.integer,
      title: _powerShutdown,
      help: _powerShutdownHelp,
      defaultValue: '30',
      min: 0,
      max: 10080,
      unit: 'min',
      only: ModuleFirmware.fork,
    ),
  ],
);

/// Periodic power saving, original only (`powermgmt.cpp`
/// `ConfigChanged`/`Ticker1`). Counted from when the vehicle was last on,
/// independent of `power enabled` and 12 V charging; switching the vehicle on
/// ends it. Bounds are the clamps of `getClampedUInt`, defaults from
/// `powermgmt.h`. The ticker cuts a duration not shorter than the interval to
/// half the interval.
const ModuleSettingSection powerSavingSection = ModuleSettingSection(
  title: _powerSaving,
  intro: _powerSavingIntro,
  settings: [
    ModuleSetting(
      param: 'power',
      key: 'powersaving.enabled',
      kind: ModuleSettingKind.toggle,
      title: _powerSavingEnabled,
      help: _powerSavingEnabledHelp,
      defaultValue: moduleNo,
      only: ModuleFirmware.original,
    ),
    ModuleSetting(
      param: 'power',
      key: 'powersaving.days',
      kind: ModuleSettingKind.integer,
      title: _powerSavingDays,
      help: _powerSavingDaysHelp,
      defaultValue: '4',
      min: 1,
      max: 365,
      unit: 'd',
      only: ModuleFirmware.original,
    ),
    ModuleSetting(
      param: 'power',
      key: 'powersaving.target',
      kind: ModuleSettingKind.choice,
      title: _powerSavingTarget,
      help: _powerSavingTargetHelp,
      defaultValue: 'both',
      choices: [
        ModuleChoice('modem', _powerTargetModem),
        ModuleChoice('wifi', _powerTargetWifi),
        ModuleChoice('both', _powerTargetBoth),
        ModuleChoice('deepsleep', _powerTargetDeepSleep),
      ],
      only: ModuleFirmware.original,
    ),
    ModuleSetting(
      param: 'power',
      key: 'powersaving.interval',
      kind: ModuleSettingKind.integer,
      title: _powerSavingInterval,
      help: _powerSavingIntervalHelp,
      defaultValue: '6',
      min: 1,
      max: 720,
      unit: 'h',
      only: ModuleFirmware.original,
    ),
    ModuleSetting(
      param: 'power',
      key: 'powersaving.duration',
      kind: ModuleSettingKind.integer,
      title: _powerSavingDuration,
      help: _powerSavingDurationHelp,
      defaultValue: '15',
      min: 1,
      max: 1440,
      unit: 'min',
      only: ModuleFirmware.original,
    ),
    ModuleSetting(
      param: 'power',
      key: 'powersaving.deepsleep_days',
      kind: ModuleSettingKind.integer,
      title: _powerSavingDeepSleepDays,
      help: _powerSavingDeepSleepDaysHelp,
      defaultValue: '9',
      min: 0,
      max: 365,
      unit: 'd',
      only: ModuleFirmware.original,
    ),
  ],
);

/// `vehicle tpms.<wheel>`, read in `OvmsVehicle::ConfigChanged`, which rearranges
/// the TPMS readings at once.
const ModuleSettingSection tpmsMappingSection = ModuleSettingSection(
  title: _tpms,
  intro: _tpmsIntro,
  visibleWhen: _usesTpmsMapping,
  settings: [
    ModuleSetting(
      param: 'vehicle',
      key: 'tpms.fl',
      kind: ModuleSettingKind.choice,
      title: _tpmsSensorFl,
      defaultValue: '0',
      choices: _tpmsWheels,
    ),
    ModuleSetting(
      param: 'vehicle',
      key: 'tpms.fr',
      kind: ModuleSettingKind.choice,
      title: _tpmsSensorFr,
      defaultValue: '1',
      choices: _tpmsWheels,
    ),
    ModuleSetting(
      param: 'vehicle',
      key: 'tpms.rl',
      kind: ModuleSettingKind.choice,
      title: _tpmsSensorRl,
      defaultValue: '2',
      choices: _tpmsWheels,
    ),
    ModuleSetting(
      param: 'vehicle',
      key: 'tpms.rr',
      kind: ModuleSettingKind.choice,
      title: _tpmsSensorRr,
      defaultValue: '3',
      choices: _tpmsWheels,
    ),
  ],
);

String _kpa(AppLocalizations l) => 'kPa';
String _bar(AppLocalizations l) => 'bar';
String _psi(AppLocalizations l) => 'psi';

// Server V3: `web_cfg_server_v3.cpp`.

String _v3Intervals(AppLocalizations l) => l.moduleServer_sectionIntervals;
String _v3IntervalsIntro(AppLocalizations l) => l.moduleServer_sectionIntervalsIntro;
String _v3Idle(AppLocalizations l) => l.moduleServer_idle;
String _v3IdleHelp(AppLocalizations l) => l.moduleServer_idleHelp;
String _v3On(AppLocalizations l) => l.moduleServer_on;
String _v3OnHelp(AppLocalizations l) => l.moduleServer_onHelp;
String _v3Charging(AppLocalizations l) => l.moduleServer_charging;
String _v3ChargingHelp(AppLocalizations l) => l.moduleServer_chargingHelp;
String _v3Awake(AppLocalizations l) => l.moduleServer_awake;
String _v3AwakeHelp(AppLocalizations l) => l.moduleServer_awakeHelp;
String _v3Connected(AppLocalizations l) => l.moduleServer_connected;
String _v3ConnectedHelp(AppLocalizations l) => l.moduleServer_connectedHelp;
String _v3Sendall(AppLocalizations l) => l.moduleServer_sendall;
String _v3SendallHelp(AppLocalizations l) => l.moduleServer_sendallHelp;
String _v3Keepalive(AppLocalizations l) => l.moduleServer_keepalive;
String _v3KeepaliveHelp(AppLocalizations l) => l.moduleServer_keepaliveHelp;
String _v3Behaviour(AppLocalizations l) => l.moduleServer_sectionBehaviour;
String _v3Priority(AppLocalizations l) => l.moduleServer_priority;
String _v3PriorityHelp(AppLocalizations l) => l.moduleServer_priorityHelp;
String _v3Immediately(AppLocalizations l) => l.moduleServer_immediately;
String _v3ImmediatelyHelp(AppLocalizations l) => l.moduleServer_immediatelyHelp;
String _v3QueueSendall(AppLocalizations l) => l.moduleServer_queueSendall;
String _v3QueueModified(AppLocalizations l) => l.moduleServer_queueModified;
String _v3QueueHelp(AppLocalizations l) => l.moduleServer_queueHelp;
String _v3Connection(AppLocalizations l) => l.moduleServer_sectionConnection;
String _v3ConnectionIntro(AppLocalizations l) => l.moduleServer_sectionConnectionIntro;
String _v3Server(AppLocalizations l) => l.moduleServer_server;
String _v3Port(AppLocalizations l) => l.moduleServer_port;
String _v3PortHelp(AppLocalizations l) => l.moduleServer_portHelp;
String _v3Tls(AppLocalizations l) => l.moduleServer_tls;
String _v3User(AppLocalizations l) => l.moduleServer_user;
String _v3TopicPrefix(AppLocalizations l) => l.moduleServer_topicPrefix;
String _v3TopicPrefixHelp(AppLocalizations l) => l.moduleServer_topicPrefixHelp;
String _v3Advanced(AppLocalizations l) => l.moduleServer_sectionAdvanced;
String _v3ClientId(AppLocalizations l) => l.moduleServer_clientId;
String _v3ClientIdHelp(AppLocalizations l) => l.moduleServer_clientIdHelp;
String _v3LegacyTopic(AppLocalizations l) => l.moduleServer_legacyTopic;
String _v3LegacyTopicHelp(AppLocalizations l) => l.moduleServer_legacyTopicHelp;
String _v3RetainLimit(AppLocalizations l) => l.moduleServer_retainLimit;
String _v3RetainLimitHelp(AppLocalizations l) => l.moduleServer_retainLimitHelp;
String _v3Probe(AppLocalizations l) => l.moduleServer_probe;
String _v3ProbeHelp(AppLocalizations l) => l.moduleServer_probeHelp;
String _v3ProbeHelpOriginal(AppLocalizations l) =>
    l.moduleServer_probeHelpOriginal;
String _v3Liveness(AppLocalizations l) => l.moduleServer_liveness;
String _v3LivenessHelp(AppLocalizations l) => l.moduleServer_livenessHelp;
String _v3StableWait(AppLocalizations l) => l.moduleServer_stableWait;
String _v3StableWaitHelp(AppLocalizations l) => l.moduleServer_stableWaitHelp;
String _v3Jitter(AppLocalizations l) => l.moduleServer_jitter;
String _v3JitterHelp(AppLocalizations l) => l.moduleServer_jitterHelp;
String _v3RetryMin(AppLocalizations l) => l.moduleServer_retryMin;
String _v3RetryMinHelp(AppLocalizations l) => l.moduleServer_retryMinHelp;
String _v3RetryMax(AppLocalizations l) => l.moduleServer_retryMax;
String _v3RetryMaxHelp(AppLocalizations l) => l.moduleServer_retryMaxHelp;

/// The fork's `OvmsServerV3::ConfigChanged` takes 0 as "follow the keepalive"
/// and silently clamps anything else into 30…65535, so the form refuses it.
String? probeIntervalProblem(AppLocalizations l10n, String value) {
  final n = parseFirmwareInt(value);
  if (n == null) return null;
  if (n == 0 || (n >= 30 && n <= 65535)) return null;
  return l10n.moduleServer_probeInvalid;
}

const List<ModuleSettingSection> serverV3Sections = [
  ModuleSettingSection(
    title: _v3Intervals,
    intro: _v3IntervalsIntro,
    settings: [
      // The default differs by line (`OvmsServerV3`'s constructor): 10 s in the
      // original, 3 s in the fork.
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.connected',
        kind: ModuleSettingKind.integer,
        title: _v3Connected,
        help: _v3ConnectedHelp,
        defaultValue: '10',
        min: 1,
        max: 600,
        unit: 's',
        storeDefault: true,
        only: ModuleFirmware.original,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.connected',
        kind: ModuleSettingKind.integer,
        title: _v3Connected,
        help: _v3ConnectedHelp,
        defaultValue: '3',
        min: 1,
        max: 600,
        unit: 's',
        storeDefault: true,
        only: ModuleFirmware.fork,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.on',
        kind: ModuleSettingKind.integer,
        title: _v3On,
        help: _v3OnHelp,
        defaultValue: '5',
        min: 1,
        max: 600,
        unit: 's',
        storeDefault: true,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.charging',
        kind: ModuleSettingKind.integer,
        title: _v3Charging,
        help: _v3ChargingHelp,
        defaultValue: '10',
        min: 1,
        max: 600,
        unit: 's',
        storeDefault: true,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.awake',
        kind: ModuleSettingKind.integer,
        title: _v3Awake,
        help: _v3AwakeHelp,
        defaultValue: '60',
        min: 1,
        max: 600,
        unit: 's',
        storeDefault: true,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.idle',
        kind: ModuleSettingKind.integer,
        title: _v3Idle,
        help: _v3IdleHelp,
        defaultValue: '600',
        min: 1,
        max: 1200,
        unit: 's',
        storeDefault: true,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.sendall',
        kind: ModuleSettingKind.integer,
        title: _v3Sendall,
        help: _v3SendallHelp,
        defaultValue: '1200',
        min: 60,
        max: 3600,
        unit: 's',
        storeDefault: true,
      ),
      // Default 29 minutes in the original, two in the fork, which clamps into
      // 60…65535. The MQTT keepalive is a 16-bit field; the original's web page
      // only asks for at least 60.
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.keepalive',
        kind: ModuleSettingKind.integer,
        title: _v3Keepalive,
        help: _v3KeepaliveHelp,
        defaultValue: '1740',
        min: 60,
        max: 65535,
        unit: 's',
        storeDefault: true,
        only: ModuleFirmware.original,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.keepalive',
        kind: ModuleSettingKind.integer,
        title: _v3Keepalive,
        help: _v3KeepaliveHelp,
        defaultValue: '120',
        min: 60,
        max: 65535,
        unit: 's',
        storeDefault: true,
        only: ModuleFirmware.fork,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _v3Behaviour,
    settings: [
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.priority',
        kind: ModuleSettingKind.toggle,
        title: _v3Priority,
        help: _v3PriorityHelp,
        defaultValue: moduleNo,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.immediately',
        kind: ModuleSettingKind.toggle,
        title: _v3Immediately,
        help: _v3ImmediatelyHelp,
        defaultValue: moduleNo,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'queue.sendall',
        kind: ModuleSettingKind.integer,
        title: _v3QueueSendall,
        help: _v3QueueHelp,
        defaultValue: '100',
        min: 1,
        max: 500,
        storeDefault: true,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'queue.modified',
        kind: ModuleSettingKind.integer,
        title: _v3QueueModified,
        help: _v3QueueHelp,
        defaultValue: '150',
        min: 1,
        max: 500,
        storeDefault: true,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _v3Connection,
    intro: _v3ConnectionIntro,
    settings: [
      ModuleSetting(
        param: 'server.v3',
        key: 'server',
        kind: ModuleSettingKind.text,
        title: _v3Server,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'port',
        kind: ModuleSettingKind.integer,
        title: _v3Port,
        help: _v3PortHelp,
        min: 1,
        max: 65535,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'tls',
        kind: ModuleSettingKind.toggle,
        title: _v3Tls,
        defaultValue: moduleNo,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'user',
        kind: ModuleSettingKind.text,
        title: _v3User,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'topic.prefix',
        kind: ModuleSettingKind.text,
        title: _v3TopicPrefix,
        help: _v3TopicPrefixHelp,
      ),
    ],
  ),
  // The web page's `metrics.*` filter lists are left out: they are
  // comma-separated, and reading them back on V2 turns every comma into `;`.
  // The generic editor, not offered on V2, has them.
  ModuleSettingSection(
    title: _v3Advanced,
    settings: [
      ModuleSetting(
        param: 'server.v3',
        key: 'clientid',
        kind: ModuleSettingKind.text,
        title: _v3ClientId,
        help: _v3ClientIdHelp,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'events.legacy_topic',
        kind: ModuleSettingKind.toggle,
        title: _v3LegacyTopic,
        help: _v3LegacyTopicHelp,
        defaultValue: moduleYes,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'retain.depth.limit',
        kind: ModuleSettingKind.toggle,
        title: _v3RetainLimit,
        help: _v3RetainLimitHelp,
        defaultValue: moduleNo,
      ),
      // The original probes only with `liveness.enabled` (off by default), after
      // 60 s, and raises anything under 10 to 10. The fork always probes,
      // follows the keepalive at 0 and clamps the rest into 30…65535.
      ModuleSetting(
        param: 'server.v3',
        key: 'liveness.enabled',
        kind: ModuleSettingKind.toggle,
        title: _v3Liveness,
        help: _v3LivenessHelp,
        defaultValue: moduleNo,
        only: ModuleFirmware.original,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.probe',
        kind: ModuleSettingKind.integer,
        title: _v3Probe,
        help: _v3ProbeHelpOriginal,
        defaultValue: '60',
        min: 10,
        max: 65535,
        unit: 's',
        storeDefault: true,
        only: ModuleFirmware.original,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'updatetime.probe',
        kind: ModuleSettingKind.integer,
        title: _v3Probe,
        help: _v3ProbeHelp,
        defaultValue: '0',
        min: 0,
        max: 65535,
        unit: 's',
        storeDefault: true,
        validate: probeIntervalProblem,
        only: ModuleFirmware.fork,
      ),
      // How a lost connection is retried: a different mechanism on each line,
      // both read with the current value as fallback.
      ModuleSetting(
        param: 'server.v3',
        key: 'conn.stable_wait',
        kind: ModuleSettingKind.integer,
        title: _v3StableWait,
        help: _v3StableWaitHelp,
        defaultValue: '10',
        min: 3,
        max: 3600,
        unit: 's',
        storeDefault: true,
        only: ModuleFirmware.original,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'conn.jitter.max',
        kind: ModuleSettingKind.integer,
        title: _v3Jitter,
        help: _v3JitterHelp,
        defaultValue: '5',
        min: 0,
        max: 600,
        unit: 's',
        storeDefault: true,
        only: ModuleFirmware.original,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'conn.retry.min',
        kind: ModuleSettingKind.integer,
        title: _v3RetryMin,
        help: _v3RetryMinHelp,
        defaultValue: '5',
        min: 1,
        max: 3600,
        unit: 's',
        storeDefault: true,
        crossCheck: retryMinProblem,
        only: ModuleFirmware.fork,
      ),
      ModuleSetting(
        param: 'server.v3',
        key: 'conn.retry.max',
        kind: ModuleSettingKind.integer,
        title: _v3RetryMax,
        help: _v3RetryMaxHelp,
        defaultValue: '60',
        min: 1,
        max: 3600,
        unit: 's',
        storeDefault: true,
        crossCheck: retryMaxProblem,
        only: ModuleFirmware.fork,
      ),
    ],
  ),
];

/// The fork's `OvmsServerV3::ConfigChanged` silently raises a `conn.retry.max`
/// below `conn.retry.min` to the minimum, so the form refuses it; equal is fine.
/// Each side is checked against the other as stored, or its default.
int? _retryLevel(Map<String, Map<String, String>> values, String key,
        String fallback) =>
    int.tryParse(values['server.v3']?[key] ?? fallback);

String? retryMinProblem(
    AppLocalizations l10n, String value, Map<String, Map<String, String>> values) {
  final min = int.tryParse(value);
  final max = _retryLevel(values, 'conn.retry.max', '60');
  if (min == null || max == null || min <= max) return null;
  return l10n.moduleServer_retryMinAboveMax('$max');
}

String? retryMaxProblem(
    AppLocalizations l10n, String value, Map<String, Map<String, String>> values) {
  final max = int.tryParse(value);
  final min = _retryLevel(values, 'conn.retry.min', '5');
  if (max == null || min == null || min <= max) return null;
  return l10n.moduleServer_retryMaxBelowMin('$min');
}

// Notifications: `web_cfg_notifications.cpp`.

String _notifyMonitoring(AppLocalizations l) => l.moduleNotify_sectionMonitoring;
String _notifyStream(AppLocalizations l) => l.moduleNotify_stream;
String _notifyStreamHelp(AppLocalizations l) => l.moduleNotify_streamHelp;
String _notifyMinSoc(AppLocalizations l) => l.moduleNotify_minSoc;
String _notifyMinSocHelp(AppLocalizations l) => l.moduleNotify_minSocHelp;
String _notifyReports(AppLocalizations l) => l.moduleNotify_sectionReports;
String _notifyTripReport(AppLocalizations l) => l.moduleNotify_tripReport;
String _notifyTripReportHelp(AppLocalizations l) => l.moduleNotify_tripReportHelp;
String _notifyTripMinLength(AppLocalizations l) => l.moduleNotify_tripMinLength;
String _notifyTripMinLengthHelp(AppLocalizations l) =>
    l.moduleNotify_tripMinLengthHelp;
String _notifyLogs(AppLocalizations l) => l.moduleNotify_sectionLogs;
String _notifyLogsIntro(AppLocalizations l) => l.moduleNotify_sectionLogsIntro;
String _notifyTripLog(AppLocalizations l) => l.moduleNotify_tripLog;
String _notifyLogDaysHelp(AppLocalizations l) => l.moduleNotify_logDaysHelp;
String _notifyTripLogMinLength(AppLocalizations l) => l.moduleNotify_tripLogMinLength;
String _notifyGridLog(AppLocalizations l) => l.moduleNotify_gridLog;
String _notifyDebug(AppLocalizations l) => l.moduleNotify_sectionDebug;
String _notifyDebugTasks(AppLocalizations l) => l.moduleNotify_debugTasks;
String _notifyDebugTasksHelp(AppLocalizations l) => l.moduleNotify_debugTasksHelp;
String _notifyDebugHeap(AppLocalizations l) => l.moduleNotify_debugHeap;
String _notifyDebugHeapHelp(AppLocalizations l) => l.moduleNotify_debugHeapHelp;
String _notifyAlarms(AppLocalizations l) => l.moduleNotify_sectionAlarms;
String _notifyFlatbedDistance(AppLocalizations l) => l.moduleNotify_flatbedDistance;
String _notifyFlatbedDistanceHelp(AppLocalizations l) =>
    l.moduleNotify_flatbedDistanceHelp;
String _notifyFlatbedInterval(AppLocalizations l) => l.moduleNotify_flatbedInterval;
String _notifyValetDistance(AppLocalizations l) => l.moduleNotify_valetDistance;
String _notifyValetDistanceHelp(AppLocalizations l) =>
    l.moduleNotify_valetDistanceHelp;
String _notifyValetInterval(AppLocalizations l) => l.moduleNotify_valetInterval;
String _notifyAlarmIntervalHelp(AppLocalizations l) =>
    l.moduleNotify_alarmIntervalHelp;

const List<ModuleSettingSection> notifySections = [
  ModuleSettingSection(
    title: _notifyMonitoring,
    settings: [
      ModuleSetting(
        param: 'vehicle',
        key: 'stream',
        kind: ModuleSettingKind.integer,
        title: _notifyStream,
        help: _notifyStreamHelp,
        defaultValue: '0',
        min: 0,
        max: 60,
        unit: 's',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: 'minsoc',
        kind: ModuleSettingKind.integer,
        title: _notifyMinSoc,
        help: _notifyMinSocHelp,
        defaultValue: '0',
        min: 0,
        max: 100,
        unit: '%',
      ),
    ],
  ),
  // On the locations page in the web UI. Here, because the app's locations page
  // is absent on V2 while these four are plain numbers. Read where they are used
  // (`OvmsLocations::CheckTheft`/`CheckValet`), so a change applies at once.
  ModuleSettingSection(
    title: _notifyAlarms,
    settings: [
      ModuleSetting(
        param: 'vehicle',
        key: 'flatbed.alarmdistance',
        kind: ModuleSettingKind.integer,
        title: _notifyFlatbedDistance,
        help: _notifyFlatbedDistanceHelp,
        defaultValue: '500',
        min: 0,
        max: 100000,
        unit: 'm',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: 'flatbed.alarminterval',
        kind: ModuleSettingKind.integer,
        title: _notifyFlatbedInterval,
        help: _notifyAlarmIntervalHelp,
        defaultValue: '15',
        min: 0,
        max: 1440,
        unit: 'min',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: 'valet.alarmdistance',
        kind: ModuleSettingKind.integer,
        title: _notifyValetDistance,
        help: _notifyValetDistanceHelp,
        defaultValue: '0',
        min: 0,
        max: 100000,
        unit: 'm',
      ),
      ModuleSetting(
        param: 'vehicle',
        key: 'valet.alarminterval',
        kind: ModuleSettingKind.integer,
        title: _notifyValetInterval,
        help: _notifyAlarmIntervalHelp,
        defaultValue: '15',
        min: 0,
        max: 1440,
        unit: 'min',
      ),
    ],
  ),
  ModuleSettingSection(
    title: _notifyReports,
    settings: [
      ModuleSetting(
        param: 'notify',
        key: 'report.trip.enable',
        kind: ModuleSettingKind.toggle,
        title: _notifyTripReport,
        help: _notifyTripReportHelp,
        defaultValue: moduleNo,
      ),
      ModuleSetting(
        param: 'notify',
        key: 'report.trip.minlength',
        kind: ModuleSettingKind.decimal,
        title: _notifyTripMinLength,
        help: _notifyTripMinLengthHelp,
        defaultValue: '0.2',
        min: 0,
        unit: 'km',
      ),
    ],
  ),
  ModuleSettingSection(
    title: _notifyLogs,
    intro: _notifyLogsIntro,
    settings: [
      ModuleSetting(
        param: 'notify',
        key: 'log.trip.storetime',
        kind: ModuleSettingKind.integer,
        title: _notifyTripLog,
        help: _notifyLogDaysHelp,
        defaultValue: '0',
        min: 0,
        max: 365,
        unit: 'd',
      ),
      ModuleSetting(
        param: 'notify',
        key: 'log.trip.minlength',
        kind: ModuleSettingKind.decimal,
        title: _notifyTripLogMinLength,
        help: _notifyTripMinLengthHelp,
        defaultValue: '0.2',
        min: 0,
        unit: 'km',
      ),
      ModuleSetting(
        param: 'notify',
        key: 'log.grid.storetime',
        kind: ModuleSettingKind.integer,
        title: _notifyGridLog,
        help: _notifyLogDaysHelp,
        defaultValue: '0',
        min: 0,
        max: 365,
        unit: 'd',
      ),
    ],
  ),
  ModuleSettingSection(
    title: _notifyDebug,
    settings: [
      ModuleSetting(
        param: 'module',
        key: 'debug.tasks',
        kind: ModuleSettingKind.toggle,
        title: _notifyDebugTasks,
        help: _notifyDebugTasksHelp,
        defaultValue: moduleNo,
      ),
      ModuleSetting(
        param: 'module',
        key: 'debug.heap.alert',
        kind: ModuleSettingKind.toggle,
        title: _notifyDebugHeap,
        help: _notifyDebugHeapHelp,
        defaultValue: moduleNo,
      ),
    ],
  ),
];

// Logging: `web_cfg_logging.cpp`.

String _logSectionFile(AppLocalizations l) => l.moduleLogging_sectionFile;
String _logSectionFileIntro(AppLocalizations l) => l.moduleLogging_sectionFileIntro;
String _logFileEnable(AppLocalizations l) => l.moduleLogging_fileEnable;
String _logFileEnableHelp(AppLocalizations l) => l.moduleLogging_fileEnableHelp;
String _logFilePath(AppLocalizations l) => l.moduleLogging_filePath;
String _logFilePathHelp(AppLocalizations l) => l.moduleLogging_filePathHelp;
String _logSyncPeriod(AppLocalizations l) => l.moduleLogging_syncPeriod;
String _logSyncPeriodHelp(AppLocalizations l) => l.moduleLogging_syncPeriodHelp;
String _logMaxSize(AppLocalizations l) => l.moduleLogging_maxSize;
String _logMaxSizeHelp(AppLocalizations l) => l.moduleLogging_maxSizeHelp;
String _logKeepDays(AppLocalizations l) => l.moduleLogging_keepDays;
String _logKeepDaysHelp(AppLocalizations l) => l.moduleLogging_keepDaysHelp;
String _logSectionLevels(AppLocalizations l) => l.moduleLogging_sectionLevels;
String _logSectionLevelsIntro(AppLocalizations l) => l.moduleLogging_sectionLevelsIntro;
String _logDefaultLevel(AppLocalizations l) => l.moduleLogging_defaultLevel;
String _logLevelNone(AppLocalizations l) => l.moduleLogging_levelNone;
String _logLevelError(AppLocalizations l) => l.moduleLogging_levelError;
String _logLevelWarn(AppLocalizations l) => l.moduleLogging_levelWarn;
String _logLevelInfo(AppLocalizations l) => l.moduleLogging_levelInfo;
String _logLevelDebug(AppLocalizations l) => l.moduleLogging_levelDebug;
String _logLevelVerbose(AppLocalizations l) => l.moduleLogging_levelVerbose;

/// The levels `OvmsCommandApp::SetLoglevel` understands, in the firmware page's
/// order. Shared with the per-component card.
const List<ModuleChoice> logLevelChoices = [
  ModuleChoice('none', _logLevelNone),
  ModuleChoice('error', _logLevelError),
  ModuleChoice('warn', _logLevelWarn),
  ModuleChoice('info', _logLevelInfo),
  ModuleChoice('debug', _logLevelDebug),
  ModuleChoice('verbose', _logLevelVerbose),
];

/// Closes the log file when `file.enable` turns off, which `ReadConfig` leaves
/// to the next boot; it only opens the file on turning on.
///
/// `log close` answers `Error: no log file path has been set` when nothing is
/// open, which counts as success. Only `Error: stop file logging … failed` or no
/// answer is a failure.
Future<ModuleWrite> _applyFileEnable(ModuleShell shell, String value) async {
  if (value == moduleYes) return const ModuleWrite(true, '');
  final closed = await shell.exec('log close');
  if (!closed.ok && closed.output.contains('no log file path')) {
    return ModuleWrite(true, closed.output);
  }
  return closed;
}

/// Creates the directory before writing the path: `OpenLogfile` is a bare
/// `fopen(path, "a+")` that fails without it, showing only *inactive*. In this
/// order, because `ReadConfig` opens the file as soon as the path lands. Best
/// effort: `mkpath` accepts an existing directory, and an unmounted card fails
/// again at the open, which retries on SD mount.
Future<ModuleWrite> _writeLogFilePath(ModuleShell shell, String value) async {
  if (value.isNotEmpty) {
    final dir = logDirectoryOf(value);
    if (dir != '/sd' && dir != '/store' && dir != '/') {
      await shell.exec('vfs mkdir -p ${quoteShellArgument(dir)}');
    }
  }
  return shell.configSet('log', 'file.path', value);
}

/// Accepts only paths on the two file systems, like the firmware's form;
/// `SetLogfile` would fail on others later, visible only in the log.
String? logFilePathProblem(AppLocalizations l10n, String path) {
  if (path.isEmpty) return null;
  if (path.startsWith('/sd/') || path.startsWith('/store/')) {
    if (path.endsWith('/')) return l10n.moduleLogging_filePathInvalid;
    return null;
  }
  return l10n.moduleLogging_filePathInvalid;
}

const List<ModuleSettingSection> loggingSections = [
  ModuleSettingSection(
    title: _logSectionFile,
    intro: _logSectionFileIntro,
    settings: [
      ModuleSetting(
        param: 'log',
        key: 'file.enable',
        kind: ModuleSettingKind.toggle,
        title: _logFileEnable,
        help: _logFileEnableHelp,
        defaultValue: moduleNo,
        afterWrite: _applyFileEnable,
      ),
      ModuleSetting(
        param: 'log',
        key: 'file.path',
        kind: ModuleSettingKind.text,
        title: _logFilePath,
        help: _logFilePathHelp,
        validate: logFilePathProblem,
        writeValue: _writeLogFilePath,
      ),
      ModuleSetting(
        param: 'log',
        key: 'file.maxsize',
        kind: ModuleSettingKind.integer,
        title: _logMaxSize,
        help: _logMaxSizeHelp,
        defaultValue: '1024',
        min: 0,
        max: 1024 * 1024,
        unit: 'kB',
      ),
      ModuleSetting(
        param: 'log',
        key: 'file.keepdays',
        kind: ModuleSettingKind.integer,
        title: _logKeepDays,
        help: _logKeepDaysHelp,
        defaultValue: '30',
        min: 0,
        max: 3650,
        unit: 'd',
      ),
      ModuleSetting(
        param: 'log',
        key: 'file.syncperiod',
        kind: ModuleSettingKind.integer,
        title: _logSyncPeriod,
        help: _logSyncPeriodHelp,
        defaultValue: '3',
        min: -1000,
        max: 3600,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _logSectionLevels,
    intro: _logSectionLevelsIntro,
    settings: [
      ModuleSetting(
        param: 'log',
        key: 'level',
        kind: ModuleSettingKind.choice,
        title: _logDefaultLevel,
        // `CONFIG_LOG_DEFAULT_LEVEL` in every shipped sdkconfig.
        defaultValue: 'info',
        choices: logLevelChoices,
        // `ReadConfig` applies the level only when it is stored, so picking
        // "Info" must write it, or a module at debug stays there until reboot.
        storeDefault: true,
      ),
    ],
  ),
];

// Cellular: `web_cfg_cellular.cpp`.

String _cellSim(AppLocalizations l) => l.moduleCellular_sectionSim;
String _cellPin(AppLocalizations l) => l.moduleCellular_pin;
String _cellPinHelp(AppLocalizations l) => l.moduleCellular_pinHelp;
String _cellInternet(AppLocalizations l) => l.moduleCellular_sectionInternet;
String _cellEnableNet(AppLocalizations l) => l.moduleCellular_enableNet;
String _cellEnableNetHelp(AppLocalizations l) => l.moduleCellular_enableNetHelp;
String _cellApn(AppLocalizations l) => l.moduleCellular_apn;
String _cellApnHelp(AppLocalizations l) => l.moduleCellular_apnHelp;
String _cellApnUser(AppLocalizations l) => l.moduleCellular_apnUser;
String _cellApnPassword(AppLocalizations l) => l.moduleCellular_apnPassword;
String _cellApnCredentialsHelp(AppLocalizations l) =>
    l.moduleCellular_apnCredentialsHelp;
String _cellDns(AppLocalizations l) => l.moduleCellular_dns;
String _cellDnsHelp(AppLocalizations l) => l.moduleCellular_dnsHelp;
String _cellPdpType(AppLocalizations l) => l.moduleCellular_pdpType;
String _cellPdpTypeHelp(AppLocalizations l) => l.moduleCellular_pdpTypeHelp;
String _cellPdpDual(AppLocalizations l) => l.moduleCellular_pdpDual;
String _cellPdpV4(AppLocalizations l) => l.moduleCellular_pdpV4;
String _cellPdpV6(AppLocalizations l) => l.moduleCellular_pdpV6;
String _cellIpv6Prefer(AppLocalizations l) => l.moduleCellular_ipv6Prefer;
String _cellIpv6PreferHelp(AppLocalizations l) => l.moduleCellular_ipv6PreferHelp;
String _cellNetwork(AppLocalizations l) => l.moduleCellular_sectionNetwork;
String _cellNetType(AppLocalizations l) => l.moduleCellular_netType;
String _cellNetTypeHelp(AppLocalizations l) => l.moduleCellular_netTypeHelp;
String _cellBaud(AppLocalizations l) => l.moduleCellular_baud;
String _cellBaudHelp(AppLocalizations l) => l.moduleCellular_baudHelp;
String _baud115200(AppLocalizations _) => '115200';
String _baud230400(AppLocalizations _) => '230400';
String _baud460800(AppLocalizations _) => '460800';
String _baud921600(AppLocalizations _) => '921600';
String _cellNetAuto(AppLocalizations l) => l.moduleCellular_netAuto;
String _cellNet2g(AppLocalizations l) => '2G (GSM)';
String _cellNet3g(AppLocalizations l) => '3G (UMTS)';
String _cellNet4g(AppLocalizations l) => '4G (LTE)';
String _cellDriver(AppLocalizations l) => l.moduleCellular_driver;
String _cellDriverHelp(AppLocalizations l) => l.moduleCellular_driverHelp;
String _cellDriverSim5360(AppLocalizations l) => 'SIMCOM SIM5360';
String _cellDriverSim7000(AppLocalizations l) => 'SIMCOM SIM7000';
String _cellDriverSim7600(AppLocalizations l) => 'SIMCOM SIM7600';
String _cellDriverA7670(AppLocalizations l) => 'SIMCOM A7670';
String _cellSqGood(AppLocalizations l) => l.moduleCellular_sqGood;
String _cellSqGoodHelp(AppLocalizations l) => l.moduleCellular_sqGoodHelp;
String _cellSqBad(AppLocalizations l) => l.moduleCellular_sqBad;
String _cellSqBadHelp(AppLocalizations l) => l.moduleCellular_sqBadHelp;
String _cellFeatures(AppLocalizations l) => l.moduleCellular_sectionFeatures;
String _cellSms(AppLocalizations l) => l.moduleCellular_sms;
String _cellSmsHelp(AppLocalizations l) => l.moduleCellular_smsHelp;
String _cellGps(AppLocalizations l) => l.moduleCellular_gps;
String _cellGpsHelp(AppLocalizations l) => l.moduleCellular_gpsHelp;
String _cellGpsTime(AppLocalizations l) => l.moduleCellular_gpsTime;
String _cellGpsTimeHelp(AppLocalizations l) => l.moduleCellular_gpsTimeHelp;
String _cellParking(AppLocalizations l) => l.moduleCellular_sectionGpsParking;
String _cellParkingIntro(AppLocalizations l) =>
    l.moduleCellular_sectionGpsParkingIntro;
String _cellParkPause(AppLocalizations l) => l.moduleCellular_parkPause;
String _cellParkPauseHelp(AppLocalizations l) => l.moduleCellular_parkPauseHelp;
String _cellParkReactivate(AppLocalizations l) => l.moduleCellular_parkReactivate;
String _cellParkReactivateHelp(AppLocalizations l) =>
    l.moduleCellular_parkReactivateHelp;
String _cellParkLock(AppLocalizations l) => l.moduleCellular_parkLock;
String _cellParkLockHelp(AppLocalizations l) => l.moduleCellular_parkLockHelp;
String _cellParkHoliday(AppLocalizations l) => l.moduleCellular_parkHoliday;
String _cellParkHolidayHelp(AppLocalizations l) => l.moduleCellular_parkHolidayHelp;
String _cellParkHolidayMulti(AppLocalizations l) =>
    l.moduleCellular_parkHolidayMulti;
String _cellParkAwake(AppLocalizations l) => l.moduleCellular_parkAwake;
String _cellParkAwakeHelp(AppLocalizations l) => l.moduleCellular_parkAwakeHelp;
String _cellFirewall(AppLocalizations l) => l.moduleCellular_sectionFirewall;
String _cellFirewallIntro(AppLocalizations l) =>
    l.moduleCellular_sectionFirewallIntro;
String _cellFwBlock(AppLocalizations l) => l.moduleCellular_fwBlock;
String _cellFwBlockHelp(AppLocalizations l) => l.moduleCellular_fwBlockHelp;
String _cellFwPing(AppLocalizations l) => l.moduleCellular_fwPing;
String _cellFwPorts(AppLocalizations l) => l.moduleCellular_fwPorts;
String _cellFwPortsHelp(AppLocalizations l) => l.moduleCellular_fwPortsHelp;

/// Clears `modem wrongpincode`, which the firmware sets after a rejected PIN and
/// which stops further attempts, so the SIM is not locked. The form calls this
/// only for a PIN that was typed, never for an unchanged secret.
///
/// Its outcome is the write's ([ModuleSetting.afterWrite]): while the flag stays
/// set the modem never tries the PIN, so that must not count as saved.
Future<ModuleWrite> _clearWrongPin(ModuleShell shell, String value) =>
    shell.configSet('modem', 'wrongpincode', moduleNo);

/// A SIM PIN is four to eight digits (3GPP TS 31.101). The firmware puts it into
/// `AT+CPIN="<pin>"` unchecked: a wrong format sets the lock-out flag, and a `"`
/// would end the command early.
String? simPinProblem(AppLocalizations l10n, String value) =>
    RegExp(r'^\d{4,8}$').hasMatch(value) ? null : l10n.moduleCellular_pinInvalid;

/// The APN goes into `AT+CGDCONT=1,"<pdp>","<apn>"` unchecked on both lines, so a
/// `"` would leave the rest to the modem as AT syntax. User and password need no
/// check: they go to PPP's PAP (`ppp_set_auth`), not to an AT command.
String? apnProblem(AppLocalizations l10n, String value) =>
    value.contains('"') ? l10n.moduleCellular_apnInvalid : null;

/// The network types the fitted modem supports, by the `  Model: <name>` line of
/// `cellular status`: SIM7600 `auto 2G 3G 4G`, SIM7000 `auto 2G 4G`, SIM5360
/// `auto 2G 3G`. A7670 goes without 3G although the original's driver lists it:
/// it has no WCDMA radio (its hardware design, table 30) and would never find
/// a network again. An unidentified model (empty name) gets automatic only; the
/// match must stay on its own line.
///
/// Without a status the list is empty, the form's "no answer"; offering
/// Automatic would let a tap remove a stored `4G`. Recognised by
/// [isCellularStatus], not [looksLikeShellError]: the status itself carries an
/// `Error:` line while the PIN is wrong.
Future<List<ModuleChoice>> loadModemNetTypes(ModuleShell shell) async {
  final output = await shell.run('cellular status');
  if (output == null || !isCellularStatus(output)) return const [];
  final model = RegExp(r'^[ \t]*Model:[ \t]*(\S*)', multiLine: true)
          .firstMatch(output)
          ?.group(1)
          ?.toUpperCase() ??
      '';
  final types = switch (model) {
    'SIM7600' => const ['2G', '3G', '4G'],
    'SIM7000' || 'A7670' => const ['2G', '4G'],
    'SIM5360' => const ['2G', '3G'],
    _ => const <String>[],
  };
  return [
    const ModuleChoice('auto', _cellNetAuto),
    if (types.contains('2G')) const ModuleChoice('2G', _cellNet2g),
    if (types.contains('3G')) const ModuleChoice('3G', _cellNet3g),
    if (types.contains('4G')) const ModuleChoice('4G', _cellNet4g),
  ];
}

/// Whether [output] is `cellular status` from a build with the cellular component
/// (`modem::SupportSummary`): the `MODEM Status` heading or its `Model:` line.
bool isCellularStatus(String output) =>
    output.contains('MODEM Status') ||
    RegExp(r'^[ \t]*Model:', multiLine: true).hasMatch(output);

/// One space between the entries, none around them. The firmware splits the DNS
/// servers on every single space (`find(' ')`), so a doubled one would set
/// 255.255.255.255 in that slot. Also used for the firewall ports, so what is
/// stored matches what is shown.
String spaceListNormalized(String value) =>
    value.trim().split(RegExp(r'\s+')).join(' ');

/// The bad signal level must stay below the good one: the modem uses the pair as
/// a hysteresis (`modem::ConfigChanged` reads both unchecked). Each side is
/// checked against the other as stored, or its default.
double? _sqLevel(Map<String, Map<String, String>> values, String key,
        String fallback) =>
    double.tryParse(values['network']?[key] ?? fallback);

String? signalGoodProblem(
    AppLocalizations l10n, String value, Map<String, Map<String, String>> values) {
  final good = double.tryParse(value);
  final bad = _sqLevel(values, 'modem.sq.bad', '-95');
  if (good == null || bad == null || bad < good) return null;
  return l10n.moduleCellular_sqGoodAboveBad(_dbm(bad));
}

String? signalBadProblem(
    AppLocalizations l10n, String value, Map<String, Map<String, String>> values) {
  final bad = double.tryParse(value);
  final good = _sqLevel(values, 'modem.sq.good', '-93');
  if (bad == null || good == null || bad < good) return null;
  return l10n.moduleCellular_sqBadBelowGood(_dbm(good));
}

String _dbm(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

/// A dotted quad without leading zeros: `ipaddr_addr` reads `010` as octal, so
/// `192.168.010.1` would be 192.168.8.1 on the module.
final RegExp _ipv4 = RegExp(
    r'^(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})$');

/// `DNS_MAX_SERVERS`, 3 on both lines (ESP-IDF 3.3's `lwipopts.h`,
/// `CONFIG_LWIP_DNS_MAX_SERVERS` in the ESP-IDF 5 builds). `SetDNSServer`
/// silently ignores the rest.
const int kModuleMaxDnsServers = 3;

/// `network dns`: space-separated IPv4 addresses, at most
/// [kModuleMaxDnsServers]. Both lines parse with `ipaddr_addr`
/// (`OvmsNetManager::SetDNSServer`), so IPv6 would become 255.255.255.255, and a
/// comma would count as part of an address. Runs of spaces pass, since
/// [spaceListNormalized] reduces them before the write.
String? dnsServersProblem(AppLocalizations l10n, String value) {
  final parts = value.trim().split(RegExp(r'\s+'));
  if (parts.length > kModuleMaxDnsServers) {
    return l10n.moduleCellular_dnsInvalid;
  }
  for (final part in parts) {
    final v4 = _ipv4.firstMatch(part);
    if (v4 != null && [1, 2, 3, 4].every((i) => int.parse(v4.group(i)!) <= 255)) {
      continue;
    }
    return l10n.moduleCellular_dnsInvalid;
  }
  return null;
}

/// `network fw.ports`: at most `NETFILTER_MAX_OPENPORTS` (8) TCP ports. The
/// firmware also splits on commas and semicolons and silently drops what it
/// cannot read or exceeds eight; the form takes spaces only, so it shows exactly
/// what is opened. Read with `atoi`, so decimal digits only: `0x50` is port 0.
String? firewallPortsProblem(AppLocalizations l10n, String value) {
  final parts = value.trim().split(RegExp(r'\s+'));
  if (parts.length > 8) return l10n.moduleCellular_fwPortsInvalid;
  for (final part in parts) {
    final n = parseFirmwareInt(part);
    if (n == null || n < 1 || n > 65535) {
      return l10n.moduleCellular_fwPortsInvalid;
    }
  }
  return null;
}

/// The cellular page. IP version and firewall exist only in the fork's ESP-IDF 5
/// builds (`CONFIG_LWIP_IPV6`, `OVMS_NETFILTER_AVAILABLE`), hence [idf5] beside
/// [ModuleSetting.only]. `modem driver` is the original's; the fork fixes it per
/// board.
///
/// Restart flags follow `modem::ConfigChanged`: GPS on/off, its parking timers,
/// network type and signal thresholds apply at once; SIM and data connection
/// when the modem next starts them, the GPS clock when the GPS next starts
/// (`GsmNMEA::Startup`).
List<ModuleSettingSection> cellularSections({required bool idf5}) => [
      const ModuleSettingSection(
        title: _cellSim,
        settings: [
          ModuleSetting(
            param: 'modem',
            key: 'pincode',
            kind: ModuleSettingKind.secret,
            title: _cellPin,
            help: _cellPinHelp,
            needsRestart: true,
            validate: simPinProblem,
            afterWrite: _clearWrongPin,
          ),
        ],
      ),
      ModuleSettingSection(
        title: _cellInternet,
        settings: [
          const ModuleSetting(
            param: 'modem',
            key: 'enable.net',
            kind: ModuleSettingKind.toggle,
            title: _cellEnableNet,
            help: _cellEnableNetHelp,
            defaultValue: moduleYes,
            needsRestart: true,
          ),
          // No default: without an APN there is no data connection (`NetHold`).
          // The setup wizard writes one.
          const ModuleSetting(
            param: 'modem',
            key: 'apn',
            kind: ModuleSettingKind.text,
            title: _cellApn,
            help: _cellApnHelp,
            needsRestart: true,
            validate: apnProblem,
          ),
          const ModuleSetting(
            param: 'modem',
            key: 'apn.user',
            kind: ModuleSettingKind.text,
            title: _cellApnUser,
            help: _cellApnCredentialsHelp,
            needsRestart: true,
          ),
          const ModuleSetting(
            param: 'modem',
            key: 'apn.password',
            kind: ModuleSettingKind.secret,
            title: _cellApnPassword,
            help: _cellApnCredentialsHelp,
            needsRestart: true,
          ),
          const ModuleSetting(
            param: 'network',
            key: 'dns',
            kind: ModuleSettingKind.text,
            title: _cellDns,
            help: _cellDnsHelp,
            validate: dnsServersProblem,
            normalize: spaceListNormalized,
          ),
          if (idf5) ...const [
            ModuleSetting(
              only: ModuleFirmware.fork,
              param: 'modem',
              key: 'pdp.type',
              kind: ModuleSettingKind.choice,
              title: _cellPdpType,
              help: _cellPdpTypeHelp,
              defaultValue: 'IPV4V6',
              choices: [
                ModuleChoice('IPV4V6', _cellPdpDual),
                ModuleChoice('IP', _cellPdpV4),
                ModuleChoice('IPV6', _cellPdpV6),
              ],
              needsRestart: true,
            ),
            ModuleSetting(
              only: ModuleFirmware.fork,
              param: 'network',
              key: 'ipv6.prefer',
              kind: ModuleSettingKind.toggle,
              title: _cellIpv6Prefer,
              help: _cellIpv6PreferHelp,
              defaultValue: moduleYes,
            ),
          ],
        ],
      ),
      ModuleSettingSection(
        title: _cellNetwork,
        settings: [
          // Read when the modem next powers on (`modem::State1Enter`). Not on
          // the original's web page.
          const ModuleSetting(
            param: 'modem',
            key: 'driver',
            kind: ModuleSettingKind.choice,
            title: _cellDriver,
            help: _cellDriverHelp,
            defaultValue: 'auto',
            choices: [
              ModuleChoice('auto', _cellNetAuto),
              ModuleChoice('SIM5360', _cellDriverSim5360),
              ModuleChoice('SIM7000', _cellDriverSim7000),
              ModuleChoice('SIM7600', _cellDriverSim7600),
              ModuleChoice('A7670', _cellDriverA7670),
            ],
            needsRestart: true,
            only: ModuleFirmware.original,
          ),
          const ModuleSetting(
            param: 'modem',
            key: 'net.type',
            kind: ModuleSettingKind.choice,
            title: _cellNetType,
            help: _cellNetTypeHelp,
            defaultValue: 'auto',
            loadChoices: loadModemNetTypes,
          ),
          // `modem::ConfiguredBaud`: set by AT+IPR when the modem next starts.
          // Other rates are ignored with a warning, and the modem forgets it on
          // its own restart.
          if (idf5)
            const ModuleSetting(
              only: ModuleFirmware.fork,
              param: 'modem',
              key: 'baud',
              kind: ModuleSettingKind.choice,
              title: _cellBaud,
              help: _cellBaudHelp,
              defaultValue: '115200',
              choices: [
                ModuleChoice('115200', _baud115200),
                ModuleChoice('230400', _baud230400),
                ModuleChoice('460800', _baud460800),
                ModuleChoice('921600', _baud921600),
              ],
              needsRestart: true,
            ),
          const ModuleSetting(
            param: 'network',
            key: 'modem.sq.good',
            kind: ModuleSettingKind.decimal,
            title: _cellSqGood,
            help: _cellSqGoodHelp,
            defaultValue: '-93',
            min: -128,
            max: 0,
            unit: 'dBm',
            crossCheck: signalGoodProblem,
          ),
          const ModuleSetting(
            param: 'network',
            key: 'modem.sq.bad',
            kind: ModuleSettingKind.decimal,
            title: _cellSqBad,
            help: _cellSqBadHelp,
            defaultValue: '-95',
            min: -128,
            max: 0,
            unit: 'dBm',
            crossCheck: signalBadProblem,
          ),
          networkConnCheckSetting,
        ],
      ),
      const ModuleSettingSection(
        title: _cellFeatures,
        settings: [
          ...modemGpsSettings,
          ...modemNetworkTimeSettings,
          // The web page shows this as on when absent, but the code acting on
          // an SMS reads it without a default: absent is off.
          ModuleSetting(
            param: 'modem',
            key: 'enable.sms',
            kind: ModuleSettingKind.toggle,
            title: _cellSms,
            help: _cellSmsHelp,
            defaultValue: moduleNo,
          ),
        ],
      ),
      const ModuleSettingSection(
        title: _cellParking,
        intro: _cellParkingIntro,
        settings: [
          ModuleSetting(
            param: 'modem',
            key: 'gps.parkpause',
            kind: ModuleSettingKind.integer,
            title: _cellParkPause,
            help: _cellParkPauseHelp,
            defaultValue: '0',
            min: 0,
            max: 604800,
            unit: 's',
          ),
          ModuleSetting(
            param: 'modem',
            key: 'gps.parkreactivate',
            kind: ModuleSettingKind.integer,
            title: _cellParkReactivate,
            help: _cellParkReactivateHelp,
            defaultValue: '0',
            min: 0,
            max: 10080,
            unit: 'min',
          ),
          ModuleSetting(
            param: 'modem',
            key: 'gps.parkreactlock',
            kind: ModuleSettingKind.integer,
            title: _cellParkLock,
            help: _cellParkLockHelp,
            defaultValue: '5',
            min: 5,
            max: 1440,
            unit: 'min',
          ),
          ModuleSetting(
            param: 'modem',
            key: 'gps.parkholiday',
            kind: ModuleSettingKind.integer,
            title: _cellParkHoliday,
            help: _cellParkHolidayHelp,
            defaultValue: '3',
            min: 0,
            max: 365,
            unit: 'd',
          ),
          ModuleSetting(
            param: 'modem',
            key: 'gps.parkholiday.multi',
            kind: ModuleSettingKind.integer,
            title: _cellParkHolidayMulti,
            defaultValue: '5',
            min: 1,
            max: 100,
            unit: '×',
          ),
          ModuleSetting(
            param: 'modem',
            key: 'gps.parkreactawake',
            kind: ModuleSettingKind.toggle,
            title: _cellParkAwake,
            help: _cellParkAwakeHelp,
            defaultValue: moduleNo,
          ),
        ],
      ),
      if (idf5)
        const ModuleSettingSection(
          title: _cellFirewall,
          intro: _cellFirewallIntro,
          settings: [
            ModuleSetting(
              only: ModuleFirmware.fork,
              param: 'network',
              key: 'fw.modem',
              kind: ModuleSettingKind.toggle,
              title: _cellFwBlock,
              help: _cellFwBlockHelp,
              defaultValue: moduleYes,
            ),
            ModuleSetting(
              only: ModuleFirmware.fork,
              param: 'network',
              key: 'fw.ping',
              kind: ModuleSettingKind.toggle,
              title: _cellFwPing,
              defaultValue: moduleNo,
            ),
            ModuleSetting(
              only: ModuleFirmware.fork,
              param: 'network',
              key: 'fw.ports',
              kind: ModuleSettingKind.text,
              title: _cellFwPorts,
              help: _cellFwPortsHelp,
              validate: firewallPortsProblem,
              normalize: spaceListNormalized,
            ),
          ],
        ),
    ];

/// Clock and zone from the cellular network (NITZ), original only.
/// `OvmsCellular::ConfigChanged` reads both live, so no restart. The zone applies
/// in memory only (`MyTime.SetAutoTimezone`), never written to `vehicle
/// timezone`.
const List<ModuleSetting> modemNetworkTimeSettings = [
  ModuleSetting(
    param: 'modem',
    key: 'enable.gsmtime',
    kind: ModuleSettingKind.toggle,
    title: _cellGsmTime,
    help: _cellGsmTimeHelp,
    defaultValue: moduleNo,
    only: ModuleFirmware.original,
  ),
  ModuleSetting(
    param: 'modem',
    key: 'enable.autotz',
    kind: ModuleSettingKind.toggle,
    title: _cellAutoTz,
    help: _cellAutoTzHelp,
    defaultValue: moduleNo,
    only: ModuleFirmware.original,
  ),
];

String _cellGsmTime(AppLocalizations l) => l.moduleCellular_gsmTime;
String _cellGsmTimeHelp(AppLocalizations l) => l.moduleCellular_gsmTimeHelp;
String _cellAutoTz(AppLocalizations l) => l.moduleCellular_autoTz;
String _cellAutoTzHelp(AppLocalizations l) => l.moduleCellular_autoTzHelp;

// Server V2: `web_cfg_server_v2.cpp`, `OvmsServerV2::ConfigChanged`.

/// `server.v2` as its web page edits it, without the vehicle ID: `vehicle id` is
/// also the key of the V3 topic and the app's vehicle list, and stays on the
/// setup and vehicle pages.
///
/// Every interval has a fixed fallback (`GetParamValueInt(…, 60)`), so unlike V3
/// an absent instance is the default and none is stored. The module raises a
/// `timeout.rx` of 1…119 to 120, so the form refuses it. The liveness check is
/// the original's only.
const List<ModuleSettingSection> serverV2Sections = [
  ModuleSettingSection(
    title: _v3Intervals,
    intro: _v2IntervalsIntro,
    settings: [
      ModuleSetting(
        param: 'server.v2',
        key: 'updatetime.connected',
        kind: ModuleSettingKind.integer,
        title: _v3Connected,
        help: _v3ConnectedHelp,
        defaultValue: '60',
        min: 1,
        max: 3600,
        unit: 's',
      ),
      ModuleSetting(
        param: 'server.v2',
        key: 'updatetime.idle',
        kind: ModuleSettingKind.integer,
        title: _v3Idle,
        help: _v3IdleHelp,
        defaultValue: '600',
        min: 1,
        max: 86400,
        unit: 's',
      ),
      ModuleSetting(
        param: 'server.v2',
        key: 'timeout.rx',
        kind: ModuleSettingKind.integer,
        title: _v2RxTimeout,
        help: _v2RxTimeoutHelp,
        defaultValue: '960',
        min: 0,
        max: 86400,
        unit: 's',
        validate: v2RxTimeoutProblem,
      ),
      ModuleSetting(
        param: 'server.v2',
        key: 'liveness.enabled',
        kind: ModuleSettingKind.toggle,
        title: _v3Liveness,
        help: _v3LivenessHelp,
        defaultValue: moduleNo,
        only: ModuleFirmware.original,
      ),
      ModuleSetting(
        param: 'server.v2',
        key: 'updatetime.probe',
        kind: ModuleSettingKind.integer,
        title: _v3Probe,
        help: _v3ProbeHelpOriginal,
        defaultValue: '60',
        min: 10,
        max: 65535,
        unit: 's',
        only: ModuleFirmware.original,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _v2Compat,
    settings: [
      ModuleSetting(
        param: 'server.v2',
        key: 'workaround.ios_tpms_display',
        kind: ModuleSettingKind.toggle,
        title: _v2IosTpms,
        help: _v2IosTpmsHelp,
        defaultValue: moduleYes,
      ),
      ModuleSetting(
        param: 'server.v2',
        key: 'workaround.legacy_field_enc',
        kind: ModuleSettingKind.toggle,
        title: _v2LegacyFieldEnc,
        help: _v2LegacyFieldEncHelp,
        defaultValue: moduleNo,
      ),
      ModuleSetting(
        param: 'server.v2',
        key: 'paranoid',
        kind: ModuleSettingKind.toggle,
        title: _v2Paranoid,
        help: _v2ParanoidHelp,
        defaultValue: moduleNo,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _v3Connection,
    intro: _v2ConnectionIntro,
    settings: [
      ModuleSetting(
        param: 'server.v2',
        key: 'server',
        kind: ModuleSettingKind.text,
        title: _v3Server,
      ),
      ModuleSetting(
        param: 'server.v2',
        key: 'port',
        kind: ModuleSettingKind.integer,
        title: _v3Port,
        help: _v2PortHelp,
        min: 1,
        max: 65535,
      ),
      ModuleSetting(
        param: 'server.v2',
        key: 'tls',
        kind: ModuleSettingKind.toggle,
        title: _v3Tls,
        defaultValue: moduleNo,
      ),
      ModuleSetting(
        param: 'password',
        key: 'server.v2',
        kind: ModuleSettingKind.secret,
        title: _v2Password,
        help: _v2PasswordHelp,
      ),
    ],
  ),
];

/// `OvmsServerV2::Ticker1` treats 0 as "no receive timeout" and raises anything
/// below 120 to 120; the original's web page refuses the same range.
String? v2RxTimeoutProblem(AppLocalizations l10n, String value) {
  final n = parseFirmwareInt(value);
  if (n == null) return null;
  if (n == 0 || n >= 120) return null;
  return l10n.moduleServerV2_rxTimeoutInvalid;
}

String _v2IntervalsIntro(AppLocalizations l) => l.moduleServerV2_intervalsIntro;
String _v2RxTimeout(AppLocalizations l) => l.moduleServerV2_rxTimeout;
String _v2RxTimeoutHelp(AppLocalizations l) => l.moduleServerV2_rxTimeoutHelp;
String _v2Compat(AppLocalizations l) => l.moduleServerV2_sectionCompat;
String _v2IosTpms(AppLocalizations l) => l.moduleServerV2_iosTpms;
String _v2IosTpmsHelp(AppLocalizations l) => l.moduleServerV2_iosTpmsHelp;
String _v2LegacyFieldEnc(AppLocalizations l) => l.moduleServerV2_legacyFieldEnc;
String _v2LegacyFieldEncHelp(AppLocalizations l) =>
    l.moduleServerV2_legacyFieldEncHelp;
String _v2Paranoid(AppLocalizations l) => l.moduleServerV2_paranoid;
String _v2ParanoidHelp(AppLocalizations l) => l.moduleServerV2_paranoidHelp;
String _v2ConnectionIntro(AppLocalizations l) =>
    l.moduleServerV2_connectionIntro;
String _v2PortHelp(AppLocalizations l) => l.moduleServerV2_portHelp;
String _v2Password(AppLocalizations l) => l.moduleServerV2_password;
String _v2PasswordHelp(AppLocalizations l) => l.moduleServerV2_passwordHelp;

// Web server: `web_cfg_webserver.cpp`, `OvmsWebServer::ConfigChanged`.

/// `http.server` without the TLS certificate, which the web page writes as files.
/// `ConfigChanged` re-reads everything, so no restart; the queue size applies to
/// the next websocket. `ws.auth` is the fork's only.
const List<ModuleSettingSection> webServerSections = [
  ModuleSettingSection(
    title: _webFiles,
    settings: [
      ModuleSetting(
        param: 'http.server',
        key: 'enable.files',
        kind: ModuleSettingKind.toggle,
        title: _webFilesEnable,
        help: _webFilesHelp,
        defaultValue: moduleYes,
      ),
      ModuleSetting(
        param: 'http.server',
        key: 'docroot',
        kind: ModuleSettingKind.text,
        title: _webDocroot,
        help: _webDocrootHelp,
        defaultValue: '/sd',
        validate: docrootProblem,
      ),
      ModuleSetting(
        param: 'http.server',
        key: 'enable.dirlist',
        kind: ModuleSettingKind.toggle,
        title: _webDirlist,
        defaultValue: moduleYes,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _webAuth,
    settings: [
      ModuleSetting(
        param: 'http.server',
        key: 'auth.global',
        kind: ModuleSettingKind.toggle,
        title: _webAuthGlobal,
        help: _webAuthGlobalHelp,
        defaultValue: moduleYes,
      ),
      ModuleSetting(
        param: 'http.server',
        key: 'auth.file',
        kind: ModuleSettingKind.text,
        title: _webAuthFile,
        help: _webAuthFileHelp,
        defaultValue: '.htpasswd',
      ),
      ModuleSetting(
        param: 'http.server',
        key: 'auth.domain',
        kind: ModuleSettingKind.text,
        title: _webAuthDomain,
        help: _webAuthDomainHelp,
        defaultValue: 'ovms',
      ),
    ],
  ),
  ModuleSettingSection(
    title: _webWs,
    settings: [
      ModuleSetting(
        param: 'http.server',
        key: 'ws.auth',
        kind: ModuleSettingKind.toggle,
        title: _webWsAuth,
        help: _webWsAuthHelp,
        defaultValue: moduleYes,
        only: ModuleFirmware.fork,
      ),
      ModuleSetting(
        param: 'http.server',
        key: 'ws.txqueuesize',
        kind: ModuleSettingKind.integer,
        title: _webWsQueue,
        help: _webWsQueueHelp,
        defaultValue: '50',
        min: 10,
        max: 250,
      ),
    ],
  ),
];

/// The root must be absolute, as on the web page. The whole file system and the
/// configuration store (which would serve the module's passwords) only draw a
/// warning there; the app refuses them.
String? docrootProblem(AppLocalizations l10n, String value) {
  if (!value.startsWith('/') ||
      value == '/' ||
      value == '/store' ||
      value == '/store/' ||
      value.startsWith('/store/ovms_config')) {
    return l10n.moduleWeb_docrootInvalid;
  }
  return null;
}

String _webFiles(AppLocalizations l) => l.moduleWeb_sectionFiles;
String _webFilesEnable(AppLocalizations l) => l.moduleWeb_files;
String _webFilesHelp(AppLocalizations l) => l.moduleWeb_filesHelp;
String _webDocroot(AppLocalizations l) => l.moduleWeb_docroot;
String _webDocrootHelp(AppLocalizations l) => l.moduleWeb_docrootHelp;
String _webDirlist(AppLocalizations l) => l.moduleWeb_dirlist;
String _webAuth(AppLocalizations l) => l.moduleWeb_sectionAuth;
String _webAuthGlobal(AppLocalizations l) => l.moduleWeb_authGlobal;
String _webAuthGlobalHelp(AppLocalizations l) => l.moduleWeb_authGlobalHelp;
String _webAuthFile(AppLocalizations l) => l.moduleWeb_authFile;
String _webAuthFileHelp(AppLocalizations l) => l.moduleWeb_authFileHelp;
String _webAuthDomain(AppLocalizations l) => l.moduleWeb_authDomain;
String _webAuthDomainHelp(AppLocalizations l) => l.moduleWeb_authDomainHelp;
String _webWs(AppLocalizations l) => l.moduleWeb_sectionWs;
String _webWsAuth(AppLocalizations l) => l.moduleWeb_wsAuth;
String _webWsAuthHelp(AppLocalizations l) => l.moduleWeb_wsAuthHelp;
String _webWsQueue(AppLocalizations l) => l.moduleWeb_wsQueue;
String _webWsQueueHelp(AppLocalizations l) => l.moduleWeb_wsQueueHelp;

// Pushover: `pushover.cpp`, `web_cfg_pushover.cpp`.

/// The sounds in the Pushover web page's order. Empty means the account's own
/// default, `pushover` unless changed.
const List<ModuleChoice> pushoverSoundChoices = [
  ModuleChoice('pushover', _sPushover),
  ModuleChoice('bike', _sBike),
  ModuleChoice('bugle', _sBugle),
  ModuleChoice('cashregister', _sCashregister),
  ModuleChoice('classical', _sClassical),
  ModuleChoice('cosmic', _sCosmic),
  ModuleChoice('falling', _sFalling),
  ModuleChoice('gamelan', _sGamelan),
  ModuleChoice('incoming', _sIncoming),
  ModuleChoice('intermission', _sIntermission),
  ModuleChoice('magic', _sMagic),
  ModuleChoice('mechanical', _sMechanical),
  ModuleChoice('pianobar', _sPianobar),
  ModuleChoice('siren', _sSiren),
  ModuleChoice('spacealarm', _sSpacealarm),
  ModuleChoice('tugboat', _sTugboat),
  ModuleChoice('alien', _sAlien),
  ModuleChoice('climb', _sClimb),
  ModuleChoice('persistent', _sPersistent),
  ModuleChoice('echo', _sEcho),
  ModuleChoice('updown', _sUpdown),
  ModuleChoice('none', _sNone),
];

// Pushover's product names, the same in every language.
String _sPushover(AppLocalizations l) => 'Pushover';
String _sBike(AppLocalizations l) => 'Bike';
String _sBugle(AppLocalizations l) => 'Bugle';
String _sCashregister(AppLocalizations l) => 'Cash Register';
String _sClassical(AppLocalizations l) => 'Classical';
String _sCosmic(AppLocalizations l) => 'Cosmic';
String _sFalling(AppLocalizations l) => 'Falling';
String _sGamelan(AppLocalizations l) => 'Gamelan';
String _sIncoming(AppLocalizations l) => 'Incoming';
String _sIntermission(AppLocalizations l) => 'Intermission';
String _sMagic(AppLocalizations l) => 'Magic';
String _sMechanical(AppLocalizations l) => 'Mechanical';
String _sPianobar(AppLocalizations l) => 'Piano Bar';
String _sSiren(AppLocalizations l) => 'Siren';
String _sSpacealarm(AppLocalizations l) => 'Space Alarm';
String _sTugboat(AppLocalizations l) => 'Tug Boat';
String _sAlien(AppLocalizations l) => l.modulePushover_soundLong('Alien Alarm');
String _sClimb(AppLocalizations l) => l.modulePushover_soundLong('Climb');
String _sPersistent(AppLocalizations l) =>
    l.modulePushover_soundLong('Persistent');
String _sEcho(AppLocalizations l) => l.modulePushover_soundLong('Pushover Echo');
String _sUpdown(AppLocalizations l) => l.modulePushover_soundLong('Up Down');
String _sNone(AppLocalizations l) => l.modulePushover_soundNone;

/// Pushover's priorities, as `np.*` stores and `pushover msg` takes them.
const List<ModuleChoice> pushoverPriorityChoices = [
  ModuleChoice('-2', _pLowest),
  ModuleChoice('-1', _pLow),
  ModuleChoice('0', _pNormal),
  ModuleChoice('1', _pHigh),
  ModuleChoice('2', _pEmergency),
];

String _pLowest(AppLocalizations l) => l.modulePushover_priorityLowest;
String _pLow(AppLocalizations l) => l.modulePushover_priorityLow;
String _pNormal(AppLocalizations l) => l.modulePushover_priorityNormal;
String _pHigh(AppLocalizations l) => l.modulePushover_priorityHigh;
String _pEmergency(AppLocalizations l) => l.modulePushover_priorityEmergency;

/// The fixed part of `pushover`; `np.*` and `ep.*` are the screen's own cards.
/// User key and token are treated as secrets although the parameter is readable,
/// so they cannot end up in a log. Retry and expire default to 30 s and 1800 s
/// (`DEFAULT_PUSHOVER_*`); Pushover refuses a retry under 30 s and an expiry over
/// three hours.
const List<ModuleSettingSection> pushoverSections = [
  ModuleSettingSection(
    title: _poAccount,
    settings: [
      ModuleSetting(
        param: 'pushover',
        key: 'enable',
        kind: ModuleSettingKind.toggle,
        title: _poEnable,
        defaultValue: moduleNo,
      ),
      ModuleSetting(
        param: 'pushover',
        key: 'user_key',
        kind: ModuleSettingKind.secret,
        title: _poUserKey,
        help: _poUserKeyHelp,
        validate: pushoverKeyProblem,
      ),
      ModuleSetting(
        param: 'pushover',
        key: 'token',
        kind: ModuleSettingKind.secret,
        title: _poToken,
        help: _poTokenHelp,
        validate: pushoverKeyProblem,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _poSounds,
    intro: _poSoundsIntro,
    settings: [
      ModuleSetting(
        param: 'pushover',
        key: 'sound.normal',
        kind: ModuleSettingKind.choice,
        title: _poSoundNormal,
        defaultValue: 'pushover',
        choices: pushoverSoundChoices,
      ),
      ModuleSetting(
        param: 'pushover',
        key: 'sound.high',
        kind: ModuleSettingKind.choice,
        title: _poSoundHigh,
        defaultValue: 'pushover',
        choices: pushoverSoundChoices,
      ),
      ModuleSetting(
        param: 'pushover',
        key: 'sound.emergency',
        kind: ModuleSettingKind.choice,
        title: _poSoundEmergency,
        defaultValue: 'pushover',
        choices: pushoverSoundChoices,
      ),
    ],
  ),
  ModuleSettingSection(
    title: _poEmergency,
    intro: _poEmergencyIntro,
    settings: [
      ModuleSetting(
        param: 'pushover',
        key: 'retry',
        kind: ModuleSettingKind.integer,
        title: _poRetry,
        defaultValue: '30',
        min: 30,
        max: 10800,
        unit: 's',
      ),
      ModuleSetting(
        param: 'pushover',
        key: 'expire',
        kind: ModuleSettingKind.integer,
        title: _poExpire,
        defaultValue: '1800',
        min: 30,
        max: 10800,
        unit: 's',
      ),
    ],
  ),
];

/// The web page's check: ASCII letters and digits only.
String? pushoverKeyProblem(AppLocalizations l10n, String value) =>
    RegExp(r'^[A-Za-z0-9]+$').hasMatch(value)
        ? null
        : l10n.modulePushover_keyInvalid;

String _poAccount(AppLocalizations l) => l.modulePushover_sectionAccount;
String _poEnable(AppLocalizations l) => l.modulePushover_enable;
String _poUserKey(AppLocalizations l) => l.modulePushover_userKey;
String _poUserKeyHelp(AppLocalizations l) => l.modulePushover_userKeyHelp;
String _poToken(AppLocalizations l) => l.modulePushover_token;
String _poTokenHelp(AppLocalizations l) => l.modulePushover_tokenHelp;
String _poSounds(AppLocalizations l) => l.modulePushover_sectionSounds;
String _poSoundsIntro(AppLocalizations l) => l.modulePushover_soundsIntro;
String _poSoundNormal(AppLocalizations l) => l.modulePushover_soundNormal;
String _poSoundHigh(AppLocalizations l) => l.modulePushover_soundHigh;
String _poSoundEmergency(AppLocalizations l) => l.modulePushover_soundEmergency;
String _poEmergency(AppLocalizations l) => l.modulePushover_sectionEmergency;
String _poEmergencyIntro(AppLocalizations l) => l.modulePushover_emergencyIntro;
String _poRetry(AppLocalizations l) => l.modulePushover_retry;
String _poExpire(AppLocalizations l) => l.modulePushover_expire;
