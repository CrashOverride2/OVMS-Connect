//
//  WidgetOptions.swift
//  OVMSWidget
//
//  The per-widget choices in the widget's edit sheet. Raw values are the option ids shared with the
//  Android widget and the app (`open=` of a tap): never change a raw value.
//

import AppIntents
import Foundation

// MARK: - Fields

/// One value a widget slot can show. A field the module has not reported, or that only means
/// something while charging, is hidden rather than drawn as 0.
@available(iOS 16.0, *)
enum WidgetField: String, AppEnum, CaseIterable {
    case rangeAuto = "range_auto"
    case range = "range"
    case timeToFull = "time_to_full"
    case batteryTemp = "battery_temp"
    case chargePower = "charge_power"
    case odometer = "odometer"
    case voltage12v = "voltage_12v"
    case cabinTemp = "cabin_temp"
    case ambientTemp = "ambient_temp"
    case lockState = "lock_state"
    case chargeLimit = "charge_limit"
    case none = "none"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Field"

    static let caseDisplayRepresentations: [WidgetField: DisplayRepresentation] = [
        .rangeAuto: "Range or time to full",
        .range: "Range",
        .timeToFull: "Time to full",
        .batteryTemp: "Battery temperature",
        .chargePower: "Charging power",
        .odometer: "Odometer",
        .voltage12v: "12 V battery",
        .cabinTemp: "Cabin temperature",
        .ambientTemp: "Outside temperature",
        .lockState: "Lock state",
        .chargeLimit: "Charge limit",
        .none: "None"
    ]
}

// MARK: - Appearance

/// The colours a widget is drawn in. No opacity option: an iOS home screen widget cannot let the
/// wallpaper through.
@available(iOS 16.0, *)
enum WidgetTheme: String, AppEnum, CaseIterable {
    case dark = "dark"
    case light = "light"
    case system = "system"
    case app = "app"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Theme"

    static let caseDisplayRepresentations: [WidgetTheme: DisplayRepresentation] = [
        .dark: "Dark",
        .light: "Light",
        .system: "System",
        .app: "App theme"
    ]
}

@available(iOS 16.0, *)
enum WidgetAccent: String, AppEnum, CaseIterable {
    case soc = "soc"
    case app = "app"
    case vehicle = "vehicle"
    case blue = "blue"
    case cyan = "cyan"
    case green = "green"
    case orange = "orange"
    case red = "red"
    case purple = "purple"
    case pink = "pink"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Accent Color"

    static let caseDisplayRepresentations: [WidgetAccent: DisplayRepresentation] = [
        .soc: "Battery level",
        .app: "App accent",
        .vehicle: "Vehicle color",
        .blue: "Blue",
        .cyan: "Cyan",
        .green: "Green",
        .orange: "Orange",
        .red: "Red",
        .purple: "Purple",
        .pink: "Pink"
    ]
}

/// How the state of charge is drawn. `auto`: the 240° arc on small, the full ring on medium and
/// large.
@available(iOS 16.0, *)
enum WidgetSocStyle: String, AppEnum, CaseIterable {
    case auto = "auto"
    case arc = "arc"
    case ring = "ring"
    case bar = "bar"
    case number = "number"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Battery Display"

    static let caseDisplayRepresentations: [WidgetSocStyle: DisplayRepresentation] = [
        .auto: "Automatic",
        .arc: "Arc",
        .ring: "Ring",
        .bar: "Bar",
        .number: "Number only"
    ]
}

@available(iOS 16.0, *)
enum WidgetRangeVariant: String, AppEnum, CaseIterable {
    case estimated = "estimated"
    case ideal = "ideal"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Range Type"

    static let caseDisplayRepresentations: [WidgetRangeVariant: DisplayRepresentation] = [
        .estimated: "Estimated",
        .ideal: "Ideal"
    ]
}

// MARK: - Tap

/// Which screen of the app a tap opens; handed to the app as `open=<id>`.
@available(iOS 16.0, *)
enum WidgetTapTarget: String, AppEnum, CaseIterable {
    case overview = "overview"
    case vehicle = "vehicle"
    case map = "map"
    case charging = "charging"
    case battery = "battery"
    case climate = "climate"
    case trips = "trips"
    case chargeLogs = "charge_logs"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tap Action"

    static let caseDisplayRepresentations: [WidgetTapTarget: DisplayRepresentation] = [
        .overview: "Overview",
        .vehicle: "Vehicle",
        .map: "Map",
        // Not "Charging": that key is the badge's "is charging" (de "Lädt").
        .charging: "Charging details",
        .battery: "Battery",
        .climate: "Climate scheduler",
        .trips: "Trips",
        .chargeLogs: "Charge logs"
    ]
}

/// Deep link to the widget's vehicle at the configured screen. Nil without a vehicle: the app then
/// opens as from its icon.
@available(iOS 16.0, *)
func vehicleURL(_ vehicleId: String?, open tap: WidgetTapTarget) -> URL? {
    guard let vehicleId, !vehicleId.isEmpty else { return nil }
    var components = URLComponents()
    components.scheme = "ovms"
    components.host = "vehicle"
    components.queryItems = [
        URLQueryItem(name: "id", value: vehicleId),
        URLQueryItem(name: "open", value: tap.rawValue)
    ]
    return components.url
}
