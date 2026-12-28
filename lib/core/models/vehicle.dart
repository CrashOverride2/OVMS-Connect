import 'dart:convert';
import 'package:ovms_connect/core/models/vehicle_image_aliases.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:uuid/uuid.dart';
import 'package:ovms_connect/core/models/vehicle_status_card.dart';
import 'package:ovms_connect/core/models/vehicle_dashboard_fields.dart';

class VehicleVisuals {
  final List<String> colors;
  final List<String> aliases;

  VehicleVisuals({required this.colors, required this.aliases});
}

/// Guesses the vehicle artwork from [vehicleId]: owners often name the car in it
/// ("ZOE-AB12", "my-leaf"), and it is the only clue before any metric has arrived.
/// A wrong guess is harmless, the user can change the picture.
///
/// Longest alias first, so a specific model wins over a substring of it.
String guessModelKeyFromId(String vehicleId) {
  if (vehicleId.isEmpty) return 'defaults';
  final lowerId = vehicleId.toLowerCase();

  final aliases = <MapEntry<String, String>>[];
  availableVehicleVisuals.forEach((modelKey, visuals) {
    if (modelKey == 'defaults') return;
    for (final alias in visuals.aliases) {
      aliases.add(MapEntry(alias.toLowerCase(), modelKey));
    }
  });
  aliases.sort((a, b) => b.key.length.compareTo(a.key.length));

  for (final entry in aliases) {
    if (lowerId.contains(entry.key)) return entry.value;
  }
  return 'defaults';
}

final Map<String, VehicleVisuals> availableVehicleVisuals = {
  'defaults': VehicleVisuals(colors: ['default'], aliases: ['default']),
  'ampera_volt': VehicleVisuals(colors: ['black', 'crystalred', 'cybergrey', 'lithiumwhite', 'powerblue', 'silvertopas', 'sovereignsilver', 'summitwhite'], aliases: ['ampera', 'volt']),
  'bmw_i3': VehicleVisuals(colors: ['babyblue', 'darkblue', 'grey', 'white'], aliases: ['i3']),
  'boltev': VehicleVisuals(colors: ['summitwhite'], aliases: ['bolt']),
  'edeliver3': VehicleVisuals(colors: ['white'], aliases: ['edeliver', 'maxus']),
  'energica': VehicleVisuals(colors: ['nrjkego_black', 'nrjkexperia_black', 'nrjkexperia_graybags', 'nrjkribelle_red', 'nrjkss9_orange'], aliases: ['energica']),
  'env200': VehicleVisuals(colors: ['white'], aliases: ['env200', 'e-nv200']),
  'fiat500': VehicleVisuals(colors: ['black'], aliases: ['fiat500', '500e']),
  'imiev': VehicleVisuals(colors: ['black', 'blue', 'cherrybrown', 'coolsilver', 'white', 'whitered'], aliases: ['imiev', 'c-zero', 'ion']),
  'ioniq': VehicleVisuals(colors: ['cybergray', 'polarwhite'], aliases: ['ioniq']),
  'kangoo': VehicleVisuals(colors: ['black', 'blue', 'brown', 'grey', 'red', 'white'], aliases: ['kangoo']),
  'kiaev6': VehicleVisuals(colors: ['white'], aliases: ['ev6']),
  'kianiro': VehicleVisuals(colors: ['black', 'blue', 'grey', 'silver', 'snowwhite'], aliases: ['niro']),
  'kiasoul': VehicleVisuals(colors: ['carribianblueclearwhite', 'cherryblackinfernored', 'clearwhite', 'pearlwhiteelectronicblue', 'titaniumsilver'], aliases: ['soul']),
  'kona': VehicleVisuals(colors: ['blue', 'grey', 'red', 'white', 'yellow'], aliases: ['kona']),
  'leaf': VehicleVisuals(colors: ['superblack', 'planetblue', 'pearlwhite', 'gunmetallic', 'forgedbronze', 'deepblue', 'coulisred'], aliases: ['leaf', 'leafze0']),
  'leaf2': VehicleVisuals(colors: ['gunmetallic', 'pearlwhite', 'superblack', 'vividblue'], aliases: ['leaf2', 'leafze1']),
  'mzgs': VehicleVisuals(colors: ['black', 'blue', 'lightblue', 'red', 'white'], aliases: ['mg ev', 'mzgs']),
  'niu_gt_evo': VehicleVisuals(colors: ['black', 'grey', 'orange', 'white'], aliases: ['niu']),
  // Color keys must not end in '_side': _buildPath appends the view, and
  // 'radiantred_side_side' does not exist. Stored old keys: _legacyColorKeys.
  'roadster': VehicleVisuals(colors: ['arcticwhite', 'brilliantyellow', 'electricblue', 'fushionred', 'glacierblue', 'jetblack', 'lightninggreen', 'obsidianblack', 'racinggreen', 'radiantred', 'sterlingsilver', 'thundergray', 'twilightblue', 'veryorange'], aliases: ['roadster']),
  'smarted': VehicleVisuals(colors: ['white'], aliases: ['smarted']),
  'smarteq': VehicleVisuals(colors: ['44_black', '44_fl_black', '44_white_silver', 'black', 'cabrio_black', 'cabrio_crystalwhite', 'cabrio_grey', 'cabrio_lavaorange', 'fl_black', 'fl_red', 'fl_white', 'red', 'white', 'silver', "grey_black"], aliases: ['smarteq', 'smart453']),
  'thinkcity': VehicleVisuals(colors: ['brightred', 'citrusyellow', 'classicblack', 'skyblue'], aliases: ['think', 'city']),
  'twizy': VehicleVisuals(colors: ['diamondblackwithivygreen', 'snowwhiteandflameorange', 'snowwhiteandurbanblue', 'snowwhitewithblack'], aliases: ['twizy']),
  'twingo_ze': VehicleVisuals(colors: ['white'], aliases: ['twingo', 'twingo ze']),
  'vwup': VehicleVisuals(colors: ['black', 'blue', 'red', 'silver', 'white', 'yellow'], aliases: ['vwup', 'e-up', 'eup']),
  'zoe': VehicleVisuals(colors: ['black', 'brown', 'grey', 'lightblue', 'lila', 'red', 'white', 'ytriumgrau'], aliases: ['zoe']),
  'custom': VehicleVisuals(colors: ['default'], aliases: ['custom']),
};

String getVehicleModelDisplayName(AppLocalizations l10n, String key) {
  switch (key) {
    case 'ampera_volt': return l10n.vehicleModel_ampera_volt;
    case 'bmw_i3': return l10n.vehicleModel_bmw_i3;
    case 'boltev': return l10n.vehicleModel_boltev;
    case 'edeliver3': return l10n.vehicleModel_edeliver3;
    case 'energica': return l10n.vehicleModel_energica;
    case 'env200': return l10n.vehicleModel_env200;
    case 'fiat500': return l10n.vehicleModel_fiat500;
    case 'imiev': return l10n.vehicleModel_imiev;
    case 'ioniq': return l10n.vehicleModel_ioniq;
    case 'kangoo': return l10n.vehicleModel_kangoo;
    case 'kiaev6': return l10n.vehicleModel_kiaev6;
    case 'kianiro': return l10n.vehicleModel_kianiro;
    case 'kiasoul': return l10n.vehicleModel_kiasoul;
    case 'kona': return l10n.vehicleModel_kona;
    case 'leaf': return l10n.vehicleModel_leaf;
    case 'leaf2': return l10n.vehicleModel_leaf2;
    case 'mzgs': return l10n.vehicleModel_mzgs;
    case 'niu_gt_evo': return l10n.vehicleModel_niu_gt_evo;
    case 'roadster': return l10n.vehicleModel_roadster;
    case 'smarted': return l10n.vehicleModel_smarted;
    case 'smarteq': return l10n.vehicleModel_smarteq;
    case 'thinkcity': return l10n.vehicleModel_thinkcity;
    case 'twizy': return l10n.vehicleModel_twizy;
    case 'twingo_ze': return l10n.vehicleModel_twingo_ze;
    case 'vwup': return l10n.vehicleModel_vwup;
    case 'zoe': return l10n.vehicleModel_zoe;
    case 'custom': return l10n.layoutEditor_custom;
    default:
      return key.replaceAll('_', ' ').split(' ').map((word) {
        if (word.isEmpty) return '';
        return word[0].toUpperCase() + word.substring(1).toLowerCase();
      }).join(' ');
  }
}

class OverlayPoint {
  final double xPercent;
  final double yPercent;
  final double? widthPercent;
  final double? heightPercent;
  final double? rotationDegrees;
  final String? activeStateImagePath;
  final String? inactiveStateImagePath;

  final bool isFullSize;

  OverlayPoint({
    required this.xPercent,
    required this.yPercent,
    this.widthPercent,
    this.heightPercent,
    this.rotationDegrees,
    this.activeStateImagePath,
    this.inactiveStateImagePath,
    this.isFullSize = false,
  });

  factory OverlayPoint.fromJson(Map<String, dynamic> json) {
    return OverlayPoint(
      xPercent: (json['xPercent'] as num).toDouble(),
      yPercent: (json['yPercent'] as num).toDouble(),
      widthPercent: (json['widthPercent'] as num?)?.toDouble(),
      heightPercent: (json['heightPercent'] as num?)?.toDouble(),
      rotationDegrees: (json['rotationDegrees'] as num?)?.toDouble(),
      activeStateImagePath: json['activeStateImagePath'] as String?,
      inactiveStateImagePath: json['inactiveStateImagePath'] as String?,
      isFullSize: json['isFullSize'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'xPercent': xPercent,
    'yPercent': yPercent,
    if (widthPercent != null) 'widthPercent': widthPercent,
    if (heightPercent != null) 'heightPercent': heightPercent,
    if (rotationDegrees != null) 'rotationDegrees': rotationDegrees,
    if (activeStateImagePath != null) 'activeStateImagePath': activeStateImagePath,
    if (inactiveStateImagePath != null) 'inactiveStateImagePath': inactiveStateImagePath,
    'isFullSize': isFullSize,
  };
}

class DataPoint {
  final String id;
  final double xPercent;
  final double yPercent;
  final String label;
  final String mqttTopic;
  final String? iconCodepoint;
  final String? unit;
  final double? widthPercent;
  final double? heightPercent;
  final double? fontSize;

  DataPoint({
    String? id,
    required this.xPercent,
    required this.yPercent,
    required this.label,
    required this.mqttTopic,
    this.iconCodepoint,
    this.unit,
    this.widthPercent,
    this.heightPercent,
    this.fontSize,
  }) : id = id ?? const Uuid().v4();

  factory DataPoint.fromJson(Map<String, dynamic> json) {
    return DataPoint(
      id: json['id'] as String?,
      xPercent: (json['xPercent'] as num).toDouble(),
      yPercent: (json['yPercent'] as num).toDouble(),
      label: json['label'] as String,
      mqttTopic: json['mqttTopic'] as String,
      iconCodepoint: json['iconCodepoint'] as String?,
      unit: json['unit'] as String?,
      widthPercent: (json['widthPercent'] as num?)?.toDouble(),
      heightPercent: (json['heightPercent'] as num?)?.toDouble(),
      fontSize: (json['fontSize'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'xPercent': xPercent,
    'yPercent': yPercent,
    'label': label,
    'mqttTopic': mqttTopic,
    if (iconCodepoint != null) 'iconCodepoint': iconCodepoint,
    if (unit != null) 'unit': unit,
    if (widthPercent != null) 'widthPercent': widthPercent,
    if (heightPercent != null) 'heightPercent': heightPercent,
    if (fontSize != null) 'fontSize': fontSize,
  };

  DataPoint copyWith({
    String? id,
    double? xPercent,
    double? yPercent,
    String? label,
    String? mqttTopic,
    String? iconCodepoint,
    String? unit,
    double? widthPercent,
    double? heightPercent,
    double? fontSize,
  }) {
    return DataPoint(
      id: id ?? this.id,
      xPercent: xPercent ?? this.xPercent,
      yPercent: yPercent ?? this.yPercent,
      label: label ?? this.label,
      mqttTopic: mqttTopic ?? this.mqttTopic,
      iconCodepoint: iconCodepoint ?? this.iconCodepoint,
      unit: unit ?? this.unit,
      widthPercent: widthPercent ?? this.widthPercent,
      heightPercent: heightPercent ?? this.heightPercent,
      fontSize: fontSize ?? this.fontSize,
    );
  }
}

class StatefulIconPoint {
  final String id;
  final double xPercent;
  final double yPercent;
  final String mqttTopic;
  final String iconForTrue;
  final String iconForFalse;
  final String? iconForNull;

  StatefulIconPoint({
    String? id,
    required this.xPercent,
    required this.yPercent,
    required this.mqttTopic,
    required this.iconForTrue,
    required this.iconForFalse,
    this.iconForNull,
  }) : id = id ?? const Uuid().v4();

  factory StatefulIconPoint.fromJson(Map<String, dynamic> json) {
    return StatefulIconPoint(
      id: json['id'] as String?,
      xPercent: (json['xPercent'] as num).toDouble(),
      yPercent: (json['yPercent'] as num).toDouble(),
      mqttTopic: json['mqttTopic'] as String,
      iconForTrue: json['iconForTrue'] as String,
      iconForFalse: json['iconForFalse'] as String,
      iconForNull: json['iconForNull'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'xPercent': xPercent,
    'yPercent': yPercent,
    'mqttTopic': mqttTopic,
    'iconForTrue': iconForTrue,
    'iconForFalse': iconForFalse,
    if (iconForNull != null) 'iconForNull': iconForNull,
  };

  StatefulIconPoint copyWith({
    String? id,
    double? xPercent,
    double? yPercent,
    String? mqttTopic,
    String? iconForTrue,
    String? iconForFalse,
    String? iconForNull,
  }) {
    return StatefulIconPoint(
      id: id ?? this.id,
      xPercent: xPercent ?? this.xPercent,
      yPercent: yPercent ?? this.yPercent,
      mqttTopic: mqttTopic ?? this.mqttTopic,
      iconForTrue: iconForTrue ?? this.iconForTrue,
      iconForFalse: iconForFalse ?? this.iconForFalse,
      iconForNull: iconForNull ?? this.iconForNull,
    );
  }
}

class TyreDataPoint {
  final String id;
  final double xPercent;
  final double yPercent;
  final int tyreIndex; // 0=FL, 1=FR, 2=RL, 3=RR etc.
  final double? widthPercent;
  final double? heightPercent;
  final double? fontSize;

  TyreDataPoint({
    String? id,
    required this.xPercent,
    required this.yPercent,
    required this.tyreIndex,
    this.widthPercent,
    this.heightPercent,
    this.fontSize,
  }) : id = id ?? const Uuid().v4();

  factory TyreDataPoint.fromJson(Map<String, dynamic> json) {
    return TyreDataPoint(
      id: json['id'] as String?,
      xPercent: (json['xPercent'] as num).toDouble(),
      yPercent: (json['yPercent'] as num).toDouble(),
      tyreIndex: json['tyreIndex'] as int,
      widthPercent: (json['widthPercent'] as num?)?.toDouble(),
      heightPercent: (json['heightPercent'] as num?)?.toDouble(),
      fontSize: (json['fontSize'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'xPercent': xPercent,
    'yPercent': yPercent,
    'tyreIndex': tyreIndex,
    if (widthPercent != null) 'widthPercent': widthPercent,
    if (heightPercent != null) 'heightPercent': heightPercent,
    if (fontSize != null) 'fontSize': fontSize,
  };

  TyreDataPoint copyWith({
    String? id,
    double? xPercent,
    double? yPercent,
    int? tyreIndex,
    double? widthPercent,
    double? heightPercent,
    double? fontSize,
  }) {
    return TyreDataPoint(
      id: id ?? this.id,
      xPercent: xPercent ?? this.xPercent,
      yPercent: yPercent ?? this.yPercent,
      tyreIndex: tyreIndex ?? this.tyreIndex,
      widthPercent: widthPercent ?? this.widthPercent,
      heightPercent: heightPercent ?? this.heightPercent,
      fontSize: fontSize ?? this.fontSize,
    );
  }
}


class MultiStateOverlayPoint {
  final double xPercent;
  final double yPercent;
  final String mqttTopic;
  final Map<String, String> imagePathMap;
  final bool isFullSize;
  final List<String>? visibilityTopics;

  MultiStateOverlayPoint({
    required this.xPercent,
    required this.yPercent,
    required this.mqttTopic,
    required this.imagePathMap,
    this.isFullSize = false,
    this.visibilityTopics,
  });

  factory MultiStateOverlayPoint.fromJson(Map<String, dynamic> json) {
    return MultiStateOverlayPoint(
      xPercent: (json['xPercent'] as num).toDouble(),
      yPercent: (json['yPercent'] as num).toDouble(),
      mqttTopic: json['mqttTopic'] as String,
      imagePathMap: Map<String, String>.from(json['imagePathMap'] as Map),
      isFullSize: json['isFullSize'] as bool? ?? false,
      visibilityTopics: (json['visibilityTopics'] as List<dynamic>?)
          ?.map((topic) => topic as String)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'xPercent': xPercent,
    'yPercent': yPercent,
    'mqttTopic': mqttTopic,
    'imagePathMap': imagePathMap,
    'isFullSize': isFullSize,
    if (visibilityTopics != null) 'visibilityTopics': visibilityTopics,
  };
}


class VehicleCapabilities {
  final bool hasTpms;
  final bool hasDoors;
  final bool hasHood;
  final bool hasTrunk;
  final bool hasChargePort;
  final bool hasHeadlights;

  VehicleCapabilities({
    this.hasTpms = false,
    this.hasDoors = true,
    this.hasHood = true,
    this.hasTrunk = true,
    this.hasChargePort = true,
    this.hasHeadlights = true,
  });

  factory VehicleCapabilities.fromJson(Map<String, dynamic> json) {
    return VehicleCapabilities(
      hasTpms: json['hasTpms'] as bool? ?? false,
      hasDoors: json['hasDoors'] as bool? ?? true,
      hasHood: json['hasHood'] as bool? ?? true,
      hasTrunk: json['hasTrunk'] as bool? ?? true,
      hasChargePort: json['hasChargePort'] as bool? ?? true,
      hasHeadlights: json['hasHeadlights'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'hasTpms': hasTpms,
    'hasDoors': hasDoors,
    'hasHood': hasHood,
    'hasTrunk': hasTrunk,
    'hasChargePort': hasChargePort,
    'hasHeadlights': hasHeadlights,
  };
}

class VehicleLayoutConfig {
  final VehicleCapabilities capabilities;
  final OverlayPoint? hood;
  final OverlayPoint? trunk;
  final OverlayPoint? chargePort;
  final OverlayPoint? headlights;
  final OverlayPoint? doorFL;
  final OverlayPoint? doorFR;
  final OverlayPoint? doorRL;
  final OverlayPoint? doorRR;
  final List<OverlayPoint>? tyres;
  List<DataPoint>? dataPoints;
  List<StatefulIconPoint>? statefulIconPoints;
  List<TyreDataPoint>? tyreDataPoints;
  List<DataPoint>? sideDataPoints;
  List<StatefulIconPoint>? sideStatefulIconPoints;
  List<TyreDataPoint>? sideTyreDataPoints;
  final MultiStateOverlayPoint? chargeStateOverlay;
  final MultiStateOverlayPoint? chargeModeOverlay;

  VehicleLayoutConfig({
    VehicleCapabilities? capabilities,
    this.hood,
    this.trunk,
    this.chargePort,
    this.headlights,
    this.doorFL,
    this.doorFR,
    this.doorRL,
    this.doorRR,
    this.tyres,
    this.dataPoints,
    this.statefulIconPoints,
    this.tyreDataPoints,
    this.sideDataPoints,
    this.sideStatefulIconPoints,
    this.sideTyreDataPoints,
    this.chargeStateOverlay,
    this.chargeModeOverlay,
  }) : capabilities = capabilities ?? VehicleCapabilities();

  factory VehicleLayoutConfig.fromJson(Map<String, dynamic> json) {
    return VehicleLayoutConfig(
      capabilities: json['capabilities'] != null
          ? VehicleCapabilities.fromJson(json['capabilities'] as Map<String, dynamic>)
          : VehicleCapabilities(),
      hood: json['hood'] != null ? OverlayPoint.fromJson(json['hood'] as Map<String, dynamic>) : null,
      trunk: json['trunk'] != null ? OverlayPoint.fromJson(json['trunk'] as Map<String, dynamic>) : null,
      chargePort: json['chargePort'] != null
          ? OverlayPoint.fromJson(json['chargePort'] as Map<String, dynamic>)
          : null,
      headlights: json['headlights'] != null
          ? OverlayPoint.fromJson(json['headlights'] as Map<String, dynamic>)
          : null,
      doorFL:
      json['doorFL'] != null ? OverlayPoint.fromJson(json['doorFL'] as Map<String, dynamic>) : null,
      doorFR:
      json['doorFR'] != null ? OverlayPoint.fromJson(json['doorFR'] as Map<String, dynamic>) : null,
      doorRL:
      json['doorRL'] != null ? OverlayPoint.fromJson(json['doorRL'] as Map<String, dynamic>) : null,
      doorRR:
      json['doorRR'] != null ? OverlayPoint.fromJson(json['doorRR'] as Map<String, dynamic>) : null,
      tyres: (json['tyres'] as List<dynamic>?)
          ?.map((tyreJson) => OverlayPoint.fromJson(tyreJson as Map<String, dynamic>))
          .toList(),
      dataPoints: (json['dataPoints'] as List<dynamic>?)
          ?.map((dataPointJson) => DataPoint.fromJson(dataPointJson as Map<String, dynamic>))
          .toList(),
      statefulIconPoints: (json['statefulIconPoints'] as List<dynamic>?)
          ?.map((iconPointJson) => StatefulIconPoint.fromJson(iconPointJson as Map<String, dynamic>))
          .toList(),
      tyreDataPoints: (json['tyreDataPoints'] as List<dynamic>?)
          ?.map((tyrePointJson) => TyreDataPoint.fromJson(tyrePointJson as Map<String, dynamic>))
          .toList(),
      sideDataPoints: (json['sideDataPoints'] as List<dynamic>?)
          ?.map((e) => DataPoint.fromJson(e as Map<String, dynamic>))
          .toList() ?? [],
      sideStatefulIconPoints: (json['sideStatefulIconPoints'] as List<dynamic>?)
          ?.map((e) => StatefulIconPoint.fromJson(e as Map<String, dynamic>))
          .toList() ?? [],
      sideTyreDataPoints: (json['sideTyreDataPoints'] as List<dynamic>?)
          ?.map((e) => TyreDataPoint.fromJson(e as Map<String, dynamic>))
          .toList() ?? [],
      chargeStateOverlay: json['chargeStateOverlay'] != null
          ? MultiStateOverlayPoint.fromJson(json['chargeStateOverlay'] as Map<String, dynamic>)
          : null,
      chargeModeOverlay: json['chargeModeOverlay'] != null
          ? MultiStateOverlayPoint.fromJson(json['chargeModeOverlay'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'capabilities': capabilities.toJson(),
    if (hood != null) 'hood': hood!.toJson(),
    if (trunk != null) 'trunk': trunk!.toJson(),
    if (chargePort != null) 'chargePort': chargePort!.toJson(),
    if (headlights != null) 'headlights': headlights!.toJson(),
    if (doorFL != null) 'doorFL': doorFL!.toJson(),
    if (doorFR != null) 'doorFR': doorFR!.toJson(),
    if (doorRL != null) 'doorRL': doorRL!.toJson(),
    if (doorRR != null) 'doorRR': doorRR!.toJson(),
    if (tyres != null) 'tyres': tyres!.map((t) => t.toJson()).toList(),
    if (dataPoints != null) 'dataPoints': dataPoints!.map((d) => d.toJson()).toList(),
    if (statefulIconPoints != null) 'statefulIconPoints': statefulIconPoints!.map((i) => i.toJson()).toList(),
    if (tyreDataPoints != null) 'tyreDataPoints': tyreDataPoints!.map((tp) => tp.toJson()).toList(),
    'sideDataPoints': sideDataPoints?.map((d) => d.toJson()).toList() ?? [],
    'sideStatefulIconPoints': sideStatefulIconPoints?.map((i) => i.toJson()).toList() ?? [],
    'sideTyreDataPoints': sideTyreDataPoints?.map((tp) => tp.toJson()).toList() ?? [],
    if (chargeStateOverlay != null) 'chargeStateOverlay': chargeStateOverlay!.toJson(),
    if (chargeModeOverlay != null) 'chargeModeOverlay': chargeModeOverlay!.toJson(),
  };
}

// Map icons are in `core/utils/vehicle_map_icons.dart`, which needs
// `material.dart`; `mapIconCodepoint` below stores the hex codepoint.

class Vehicle {
  final String id;
  String? friendlyName;
  String? modelKey;
  String? colorKey;
  String? customTopicPath;
  String? customTopImagePath;
  String? customSideImagePath;
  VehicleLayoutConfig? customLayoutConfig;
  String? mapIconCodepoint;
  // The map marker's color, `rrggbb`, or null for the map theme's choice
  // (`vehicleMarkerColor`). `vehicle_map_icons.dart` holds the conversions.
  String? mapIconColor;
  // This vehicle's status card and detail cards, or null for the app-wide ones
  // (`AppSettingsProvider.statusCardDefault`, `dashboardFieldsDefault`). Replace
  // them whole, never mutate: the cards select on them by value.
  VehicleStatusCardConfig? statusCard;
  VehicleDashboardFields? dashboardFields;
  // Direct connection (module WiFi AP). The two secrets, the AP passphrase and the
  // module password (`apikey`), are here in memory only: [toStorageJson] leaves
  // them out, and SecureCredentialStore keeps them under the vehicle id.
  String? wifiApSsid;
  String? wifiApPassword;
  String? moduleApiKey;
  String? directHost;
  // Module IP/hostname as a client in the phone's (home) WiFi: direct mode without
  // joining the module's own AP.
  String? homeNetworkHost;
  // This vehicle's own V2/TCP server; null means the one in the app's server
  // settings. Per vehicle because V2 authenticates a vehicle (id plus its server
  // password), not an account. The password is in SecureCredentialStore under the
  // vehicle id.
  String? v2Host;
  int? v2Port;
  bool? v2UseTls;

  Vehicle({
    required this.id,
    this.friendlyName,
    this.modelKey,
    this.colorKey,
    this.customTopicPath,
    this.customTopImagePath,
    this.customSideImagePath,
    this.customLayoutConfig,
    this.mapIconCodepoint,
    this.mapIconColor,
    this.statusCard,
    this.dashboardFields,
    this.wifiApSsid,
    this.wifiApPassword,
    this.moduleApiKey,
    this.directHost,
    this.homeNetworkHost,
    this.v2Host,
    this.v2Port,
    this.v2UseTls,
  });

  static final RegExp _idPattern = RegExp(r'^[A-Za-z0-9_-]{1,32}$');

  /// Whether [id] is acceptable from a foreign source (restored backup, link):
  /// letters, digits, `-` and `_`, at most 32. An id becomes a file name prefix, MQTT
  /// topic segment, preferences key and REST path segment, so `/`, `..`, `+`, `#`
  /// are refused first. The server accepts the same set minus `_` and upper-cases
  /// it.
  static bool isValidId(String id) => _idPattern.hasMatch(id);

  /// The case-insensitive form by which the server, the V2 protocol and the V2
  /// password store (`SecureCredentialStore`) tell vehicles apart.
  static String idKey(String id) => id.toUpperCase();

  /// Whether this vehicle names its own V2 server instead of using the one in the
  /// app's server settings.
  bool get hasV2ServerOverride => v2Host?.trim().isNotEmpty ?? false;

  String get effectiveDirectHost =>
      (directHost?.trim().isNotEmpty ?? false) ? directHost!.trim() : '192.168.4.1';

  bool get hasDirectConnectionConfig =>
      (wifiApSsid?.isNotEmpty ?? false) ||
      (wifiApPassword?.isNotEmpty ?? false) ||
      (moduleApiKey?.isNotEmpty ?? false) ||
      (homeNetworkHost?.trim().isNotEmpty ?? false);

  /// The fields a configuration backup carries. An **allowlist**, so a new field (a
  /// module PIN, say) never leaks into a backup by default. A test pins
  /// `toJson().keys == backupFields ∪ backupAssetPathFields ∪ backupExcludedFields`,
  /// so every new field forces a decision.
  static const Set<String> backupFields = {
    'id',
    'friendlyName',
    'modelKey',
    'colorKey',
    'customTopicPath',
    'customLayoutConfig',
    'mapIconCodepoint',
    'mapIconColor',
    'statusCard',
    'dashboardFields',
    'directHost',
    'homeNetworkHost',
    'v2Host',
    'v2Port',
    'v2UseTls',
  };

  /// Device-local absolute paths. Carried only in the ZIP, as `asset:<id>`
  /// references, never as paths. Never restored from a payload without assets: a
  /// path to a file this device never had shows a broken image forever.
  static const Set<String> backupAssetPathFields = {
    'customTopImagePath',
    'customSideImagePath',
  };

  /// Never in a backup. On a merge, an existing vehicle keeps its own.
  static const Set<String> backupExcludedFields = {
    'wifiApSsid',
    'wifiApPassword',
    'moduleApiKey',
  };

  /// Fields an **untrusted** backup (an imported file) may not write into an
  /// *existing* vehicle, because a foreign host or topic would collect local
  /// secrets: `directHost`/`homeNetworkHost` receive the `moduleApiKey`, the V2
  /// password is proven to `v2Host`, and commands, appended PIN included, are
  /// published to `customTopicPath`.
  static const Set<String> untrustedRestoreExcludedFields = {
    'directHost',
    'homeNetworkHost',
    'v2Host',
    'v2Port',
    'v2UseTls',
    'customTopicPath',
  };

  /// [toJson] filtered to [backupFields] and [backupAssetPathFields]. Image paths
  /// are still raw; the backup service turns them into asset references or drops
  /// them.
  Map<String, dynamic> toBackupJson() {
    final full = toJson();
    return {
      for (final entry in full.entries)
        if (backupFields.contains(entry.key) ||
            backupAssetPathFields.contains(entry.key))
          entry.key: entry.value,
    };
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'friendlyName': friendlyName,
    'modelKey': modelKey,
    'colorKey': colorKey,
    'customTopicPath': customTopicPath,
    'customTopImagePath': customTopImagePath,
    'customSideImagePath': customSideImagePath,
    'customLayoutConfig': customLayoutConfig?.toJson(),
    if (mapIconCodepoint != null) 'mapIconCodepoint': mapIconCodepoint,
    if (mapIconColor != null) 'mapIconColor': mapIconColor,
    if (statusCard != null) 'statusCard': statusCard!.toJson(),
    if (dashboardFields != null) 'dashboardFields': dashboardFields!.toJson(),
    if (wifiApSsid != null) 'wifiApSsid': wifiApSsid,
    if (wifiApPassword != null) 'wifiApPassword': wifiApPassword,
    if (moduleApiKey != null) 'moduleApiKey': moduleApiKey,
    if (directHost != null) 'directHost': directHost,
    if (homeNetworkHost != null) 'homeNetworkHost': homeNetworkHost,
    if (v2Host != null) 'v2Host': v2Host,
    if (v2Port != null) 'v2Port': v2Port,
    if (v2UseTls != null) 'v2UseTls': v2UseTls,
  };

  /// Fields of [toJson] held in SecureCredentialStore, not in the stored list.
  static const Set<String> secureStoredFields = {
    'wifiApPassword',
    'moduleApiKey',
  };

  /// Marks a stored entry whose vehicle has a secret in SecureCredentialStore, so
  /// the load queries the secure store for those vehicles only.
  static const String storedSecretsMarker = 'hasStoredSecrets';

  /// What the vehicle list (`saved_vehicles_data`) and the iOS App Group mirror
  /// hold: [toJson] without [secureStoredFields]. Clone and restore merge must use
  /// [toJson], or the next save would clear the secrets.
  Map<String, dynamic> toStorageJson() {
    final json = toJson();
    json.removeWhere((key, _) => secureStoredFields.contains(key));
    if ((wifiApPassword?.isNotEmpty ?? false) ||
        (moduleApiKey?.isNotEmpty ?? false)) {
      json[storedSecretsMarker] = true;
    }
    return json;
  }

  factory Vehicle.fromJson(Map<String, dynamic> json) {
    VehicleLayoutConfig? layoutConfig;
    if (json['customLayoutConfig'] != null) {
      try {
        // Stored either as a map or as a JSON string.
        if (json['customLayoutConfig'] is String) {
          layoutConfig = VehicleLayoutConfig.fromJson(jsonDecode(json['customLayoutConfig'] as String) as Map<String, dynamic>);
        } else if (json['customLayoutConfig'] is Map<String, dynamic>) {
          layoutConfig = VehicleLayoutConfig.fromJson(json['customLayoutConfig'] as Map<String, dynamic>);
        }
      } catch (e) {
        // Ignore invalid layout data.
        layoutConfig = null;
      }
    }

    return Vehicle(
      id: json['id'] as String,
      friendlyName: json['friendlyName'] as String?,
      modelKey: json['modelKey'] as String?,
      colorKey: json['colorKey'] as String?,
      customTopicPath: json['customTopicPath'] as String?,
      customTopImagePath: json['customTopImagePath'] as String?,
      customSideImagePath: json['customSideImagePath'] as String?,
      customLayoutConfig: layoutConfig,
      mapIconCodepoint: json['mapIconCodepoint'] as String?,
      mapIconColor: json['mapIconColor'] as String?,
      statusCard: VehicleStatusCardConfig.tryFromJson(json['statusCard']),
      dashboardFields: VehicleDashboardFields.tryFromJson(json['dashboardFields']),
      wifiApSsid: json['wifiApSsid'] as String?,
      wifiApPassword: json['wifiApPassword'] as String?,
      moduleApiKey: json['moduleApiKey'] as String?,
      directHost: json['directHost'] as String?,
      homeNetworkHost: json['homeNetworkHost'] as String?,
      v2Host: json['v2Host'] as String?,
      v2Port: json['v2Port'] as int?,
      v2UseTls: json['v2UseTls'] as bool?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
          other is Vehicle && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  String get displayName {
    if (friendlyName?.isNotEmpty ?? false) {
      return friendlyName!;
    }
    return id;
  }

  static const String _baseAssetPath = 'assets/images/vehicles';
  static const String _defaultModelKeyInternal = 'defaults';
  static const String _defaultImagePrefix = 'default';

  // The renders are WebP (tool/convert_vehicle_images.py); the overlays are PNG,
  // addressed by name from the layout JSON. [vehicleImageAliases] maps
  // byte-identical top views to the one file that ships.
  String _buildPath(String model, String color, String viewType) {
    final name = model == _defaultModelKeyInternal
        ? '$_defaultModelKeyInternal/${_defaultImagePrefix}_$viewType'
        : '$model/${color}_$viewType';
    return '$_baseAssetPath/${vehicleImageAliases[name] ?? name}.webp';
  }

  /// Renamed colour keys → current ones. `colorKey` is persisted per vehicle, so
  /// without this an existing install falls back to the model's first colour.
  static const Map<String, String> _legacyColorKeys = {
    'radiantred_side': 'radiantred',
    'thundergray_side': 'thundergray',
  };

  String? _getImagePathForView(String viewType) {
    String? customPath = viewType == 'side' ? customSideImagePath : customTopImagePath;
    if (customPath != null && customPath.isNotEmpty) {
      return customPath;
    }
    if (modelKey == 'custom' || modelKey == null || modelKey!.isEmpty || modelKey == _defaultModelKeyInternal) {
      return _buildPath(_defaultModelKeyInternal, 'default', viewType);
    }

    List<String>? colorsForModel = availableVehicleVisuals[modelKey!]?.colors;
    if (colorsForModel == null || colorsForModel.isEmpty) {
      return _buildPath(_defaultModelKeyInternal, 'default', viewType);
    }

    String effectiveColorKey;
    final normalizedColorKey = _legacyColorKeys[colorKey] ?? colorKey;
    if (normalizedColorKey != null &&
        normalizedColorKey.isNotEmpty &&
        colorsForModel.contains(normalizedColorKey)) {
      effectiveColorKey = normalizedColorKey;
    } else {
      effectiveColorKey = colorsForModel.first;
    }

    return _buildPath(modelKey!, effectiveColorKey, viewType);
  }

  String? getSideImagePath() {
    return _getImagePathForView("side");
  }

  String? getTopViewImagePath() {
    return _getImagePathForView("top");
  }

  String getLayoutConfigPath() {
    if (modelKey != null && modelKey!.isNotEmpty && modelKey != _defaultModelKeyInternal && modelKey != 'custom') {
      return 'assets/vehicle_configs/${modelKey!}_layout.json';
    }
    return 'assets/vehicle_configs/default_layout.json';
  }

  String? getFullOverlayImagePath(String? relativeOverlayPath) {
    if (relativeOverlayPath == null || relativeOverlayPath.isEmpty) {
      return null;
    }
    String currentModelKey = modelKey ?? _defaultModelKeyInternal;
    if (currentModelKey == _defaultModelKeyInternal || (customSideImagePath != null && customSideImagePath!.isNotEmpty)) {
      return null; // Don't show pre-packaged overlays on custom images
    }
    return '$_baseAssetPath/$currentModelKey/overlays/$relativeOverlayPath';
  }
}
