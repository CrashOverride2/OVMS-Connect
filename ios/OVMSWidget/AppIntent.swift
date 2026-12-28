//
//  AppIntent.swift
//  OVMSWidget
//
//  Created by Carsten Schmiemann on 09.10.25.
//

import WidgetKit
import AppIntents
import Foundation

// MARK: - Saved Vehicles

/// One entry of the vehicle list the app mirrors into the App Group.
struct SavedVehicle {
    let id: String
    let displayName: String
    /// The vehicle's own map colour as `rrggbb`, or nil. Anything but six hex digits is rejected:
    /// it would be drawn as black.
    let mapIconColor: String?
}

enum SavedVehicles {
    /// The vehicles the app saved, or nil when it never wrote the list. `saved_vehicles_data` is a
    /// JSON array of JSON strings, one per vehicle, as in the app's own preferences.
    static func load() -> [SavedVehicle]? {
        guard let sharedDefaults = UserDefaults(suiteName: "group.CrashOverride.OVMS") else {
            widgetLog("Widget: Failed to access App Group for vehicles")
            return nil
        }

        guard let vehiclesJsonString = sharedDefaults.string(forKey: "saved_vehicles_data") else {
            widgetLog("Widget: No 'saved_vehicles_data' key found in App Group")
            return nil
        }

        guard let data = vehiclesJsonString.data(using: .utf8),
              let vehiclesArray = try? JSONSerialization.jsonObject(with: data) as? [String] else {
            widgetLog("Widget: Failed to parse vehicles JSON array")
            return []
        }

        widgetLog("Widget: Found \(vehiclesArray.count) vehicles in App Group")

        var vehicles: [SavedVehicle] = []

        for vehicleJson in vehiclesArray {
            guard let data = vehicleJson.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let id = json["id"] as? String else {
                widgetLog("Widget: Failed to parse a vehicle entry")
                continue
            }

            let friendlyName = json["friendlyName"] as? String
            let displayName = (friendlyName == nil || friendlyName == "null" || friendlyName?.isEmpty == true) ? id : friendlyName!

            vehicles.append(SavedVehicle(
                id: id,
                displayName: displayName,
                mapIconColor: validHexColor(json["mapIconColor"] as? String)
            ))
        }

        return vehicles
    }

    static func vehicle(withId id: String?) -> SavedVehicle? {
        guard let id else { return nil }
        return load()?.first { $0.id == id }
    }

    private static func validHexColor(_ value: String?) -> String? {
        guard let value, value.count == 6,
              value.allSatisfy({ $0.isHexDigit }) else { return nil }
        return value
    }
}

// MARK: - Vehicle Entity
@available(iOS 16.0, *)
struct VehicleEntity: AppEntity {
    let id: String
    let displayName: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Vehicle"
    static var defaultQuery = VehicleQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(displayName)")
    }
}

// MARK: - Vehicle Query
@available(iOS 16.0, *)
struct VehicleQuery: EntityQuery {
    func entities(for identifiers: [VehicleEntity.ID]) async throws -> [VehicleEntity] {
        return loadVehicles().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [VehicleEntity] {
        return loadVehicles()
    }

    /// Must stay nil: a widget without a configured vehicle follows the *active* one
    /// (`WidgetData.loadFromUserDefaults(vehicleId: nil)`), the only mode that keeps working on
    /// MQTT-only servers, where the app alone supplies the data. Defaulting to the first vehicle
    /// would pin every new widget to it.
    func defaultResult() async -> VehicleEntity? {
        return nil
    }

    private func loadVehicles() -> [VehicleEntity] {
        guard let saved = SavedVehicles.load() else {
            if let activeVehicleId = UserDefaults(suiteName: "group.CrashOverride.OVMS")?
                .string(forKey: "active_vehicle_id") {
                widgetLog("Widget: Using active_vehicle_id as fallback")
                return [VehicleEntity(id: activeVehicleId, displayName: activeVehicleId)]
            }
            return []
        }

        return saved
            .map { VehicleEntity(id: $0.id, displayName: $0.displayName) }
            .sorted { $0.displayName < $1.displayName }
    }
}

// MARK: - Configuration Intent

/// Everything one widget can be set to. The defaults reproduce the look from before the settings
/// existed, so widgets placed then keep it.
@available(iOS 16.0, *)
struct ConfigurationAppIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Widget Settings" }
    static var description: IntentDescription { "Choose the vehicle, the values and the look of this widget." }

    @Parameter(title: "Vehicle")
    var vehicle: VehicleEntity?

    @Parameter(title: "Field 1", default: .rangeAuto)
    var field1: WidgetField

    @Parameter(title: "Field 2", default: .batteryTemp)
    var field2: WidgetField

    @Parameter(title: "Field 3", default: .chargePower)
    var field3: WidgetField

    @Parameter(title: "Theme", default: .dark)
    var theme: WidgetTheme

    @Parameter(title: "Accent Color", default: .soc)
    var accent: WidgetAccent

    @Parameter(title: "Battery Display", default: .auto)
    var socStyle: WidgetSocStyle

    @Parameter(title: "Range Type", default: .estimated)
    var rangeVariant: WidgetRangeVariant

    @Parameter(title: "Open on Tap", default: .overview)
    var tap: WidgetTapTarget

    var fields: [WidgetField] { [field1, field2, field3] }

    func perform() async throws -> some IntentResult {
        return .result()
    }
}
