import WidgetKit
import SwiftUI
import Security

// MARK: - Logging
/// Debug builds only: vehicle ids, positions and metric payloads stay out of release logs, as with
/// `BuildConfig.DEBUG` on Android.
func widgetLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    print(message())
    #endif
}

// MARK: - Unit Conversion
struct UnitConverter {
    static func kmToMiles(_ km: Double) -> Double {
        return km * 0.621371
    }

    static func celsiusToFahrenheit(_ celsius: Double) -> Double {
        return (celsius * 9.0 / 5.0) + 32.0
    }

    /// Grouped by the locale: an odometer reads "77.003 km", not "77003 km".
    static func formatDistance(_ km: Double, useImperial: Bool) -> String {
        let value = useImperial ? kmToMiles(km) : km
        guard let whole = safeInt(value.rounded()) else { return useImperial ? "– mi" : "– km" }
        return "\(whole.formatted()) \(useImperial ? "mi" : "km")"
    }

    static func formatTemperature(_ celsius: Double, useFahrenheit: Bool) -> String {
        if useFahrenheit {
            return String(format: "%.1f°F", celsiusToFahrenheit(celsius))
        } else {
            return String(format: "%.1f°C", celsius)
        }
    }
}

// MARK: - API Configuration
struct WidgetAPIConfig {
    static let metricNames = [
        "v.b.soc",
        "v.b.range.est",
        "v.c.charging",
        "v.c.duration.full",
        "v.b.temp",
        "v.b.power",
        "v.c.power",
        "v.e.on",
        "v.c.duration.soc",
        "v.c.limit.soc",
        "v.p.speed",
        "v.p.odometer",
        "v.c.voltage",
        "v.c.current",
        "v.b.range.ideal",
        "v.b.12v.voltage",
        "v.e.cabintemp",
        "v.e.temp",
        "v.e.locked",
        "m.time.utc"
    ]
}

// MARK: - API Response Models
struct WidgetMetricsResponse: Decodable {
    let vehicleId: String
    let metrics: [String: String]

    enum CodingKeys: String, CodingKey {
        case vehicleId = "vehicle_id"
        case metrics
    }

    /// One metric value as the server sends it: any scalar as text, null and anything else as absent,
    /// like the Dart client (`WidgetMetricsApiService.fetchMetrics`). A plain `[String: String]`
    /// would fail the whole answer on a single number, bool or null.
    private struct LenientValue: Decodable {
        let text: String?

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                text = nil
            } else if let string = try? container.decode(String.self) {
                text = string
            } else if let bool = try? container.decode(Bool.self) {
                text = bool ? "true" : "false"
            } else if let int = try? container.decode(Int.self) {
                text = String(int)
            } else if let double = try? container.decode(Double.self) {
                text = String(double)
            } else {
                text = nil
            }
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        vehicleId = (try? container.decode(String.self, forKey: .vehicleId)) ?? ""
        let raw = (try? container.decode([String: LenientValue].self, forKey: .metrics)) ?? [:]
        metrics = raw.compactMapValues { $0.text }
    }
}

// MARK: - API Service

/// Follows no redirect: the API key header would go along to whatever host it names.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

class WidgetAPIService {
    static func fetchWidgetData(server: String, apiKey: String, vehicleId: String) async -> WidgetData? {
        widgetLog("Widget API: Fetching data for one vehicle")

        // Encode the ID as one path segment: a `/`, `..` or `?` must not send the request, which
        // carries the API key, to another path, and a space must not make the URL unparseable.
        var segmentAllowed = CharacterSet.urlPathAllowed
        segmentAllowed.remove(charactersIn: "/")
        guard !vehicleId.isEmpty, vehicleId != ".", vehicleId != "..",
              let encodedId = vehicleId.addingPercentEncoding(withAllowedCharacters: segmentAllowed)
        else {
            widgetLog("Widget API: Vehicle ID cannot be a path segment")
            return nil
        }

        let urlString: String
        if server.starts(with: "http://") || server.starts(with: "https://") {
            urlString = "\(server)/api/v1/vehicles/\(encodedId)/metrics/query"
        } else {
            urlString = "https://\(server)/api/v1/vehicles/\(encodedId)/metrics/query"
        }

        guard let url = URL(string: urlString) else {
            widgetLog("Widget API: Invalid server URL")
            return nil
        }

        let requestBody: [String: Any] = [
            "metric_names": WidgetAPIConfig.metricNames
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: requestBody) else {
            widgetLog("Widget API: Failed to serialize request body")
            return nil
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        request.httpBody = jsonData
        request.timeoutInterval = 10

        do {
            let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects())

            guard let httpResponse = response as? HTTPURLResponse else {
                widgetLog("Widget API: Invalid response type")
                return nil
            }

            widgetLog("Widget API: Response status: \(httpResponse.statusCode)")

            guard httpResponse.statusCode == 200 else {
                widgetLog("Widget API: HTTP error \(httpResponse.statusCode)")
                return nil
            }

            let decoder = JSONDecoder()
            let metricsResponse = try decoder.decode(WidgetMetricsResponse.self, from: data)

            widgetLog("Widget API: Successfully decoded response with \(metricsResponse.metrics.count) metrics")

            return parseMetricsToWidgetData(metrics: metricsResponse.metrics, vehicleId: vehicleId)

        } catch {
            widgetLog("Widget API: Error fetching data: \(error)")
            return nil
        }
    }

    /// Nil without a state of charge: the stored timestamp would vouch for a "0 %" the car never
    /// reported.
    private static func parseMetricsToWidgetData(metrics: [String: String], vehicleId: String) -> WidgetData? {
        /// Nil, not 0, for a metric never reported: a battery at or below freezing is a real reading.
        func toDouble(_ value: String?) -> Double? {
            guard let value = value, let doubleValue = Double(value) else { return nil }
            return doubleValue.isFinite ? doubleValue : nil
        }

        func toInt(_ value: String?) -> Int {
            guard let value = value else { return 0 }
            return Int(value) ?? 0
        }

        /// Nil when absent, for values whose absence hides a field. Read through `Double`, so
        /// "80.0" is 80.
        func toOptionalInt(_ value: String?) -> Int? {
            guard let doubleValue = toDouble(value),
                  abs(doubleValue) < 1_000_000_000 else { return nil }
            return Int(doubleValue)
        }

        func toBool(_ value: String?) -> Bool {
            guard let value = value else { return false }
            return value.lowercased() == "yes" || value.lowercased() == "true" || value == "1"
        }

        /// Nil when never reported: "unlocked" is not the same as "unknown".
        func toOptionalBool(_ value: String?) -> Bool? {
            guard let value = value else { return nil }
            return toBool(value)
        }

        /// `m.time.utc` ("2025-01-31 12:34:56 UTC") as Unix seconds; nil for anything else and for a
        /// clock never set (before 2020).
        func moduleTime(_ value: String?) -> Int? {
            guard var text = value?.trimmingCharacters(in: .whitespaces) else { return nil }
            if text.hasSuffix("UTC") {
                text = text.dropLast(3).trimmingCharacters(in: .whitespaces)
            }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            guard let seconds = formatter.date(from: text)?.timeIntervalSince1970,
                  seconds >= 1_577_836_800 else { return nil }
            return safeInt(seconds)
        }

        let currentTime = Date().timeIntervalSince1970
        guard let soc = toDouble(metrics["v.b.soc"]) else { return nil }

        return WidgetData(
            vehicleId: vehicleId,
            soc: soc,
            rangeEst: toDouble(metrics["v.b.range.est"]),
            isCharging: toBool(metrics["v.c.charging"]),
            chargeDurationFull: toInt(metrics["v.c.duration.full"]),
            batteryTemp: toDouble(metrics["v.b.temp"]),
            batteryPower: toDouble(metrics["v.b.power"]),
            chargePower: toDouble(metrics["v.c.power"]),
            vehicleOn: toBool(metrics["v.e.on"]),
            chargeDurationSoc: toInt(metrics["v.c.duration.soc"]),
            chargeLimitSoc: toOptionalInt(metrics["v.c.limit.soc"]),
            speed: toDouble(metrics["v.p.speed"]) ?? 0.0,
            odometer: toDouble(metrics["v.p.odometer"]),
            chargeVoltage: toDouble(metrics["v.c.voltage"]) ?? 0.0,
            chargeCurrent: toDouble(metrics["v.c.current"]) ?? 0.0,
            rangeIdeal: toDouble(metrics["v.b.range.ideal"]),
            voltage12v: toDouble(metrics["v.b.12v.voltage"]),
            cabinTemp: toDouble(metrics["v.e.cabintemp"]),
            ambientTemp: toDouble(metrics["v.e.temp"]),
            locked: toOptionalBool(metrics["v.e.locked"]),
            dataTime: moduleTime(metrics["m.time.utc"]),
            timestamp: currentTime.isFinite ? Int(currentTime) : 0
        )
    }
}

// MARK: - Widget Data Model
struct WidgetData {
    let vehicleId: String
    let soc: Double
    /// Nil when never reported: the range field hides rather than draw 0 km.
    let rangeEst: Double?
    let isCharging: Bool
    let chargeDurationFull: Int
    /// Nil when the module does not report it; do not collapse to 0.
    let batteryTemp: Double?
    let batteryPower: Double?
    let chargePower: Double?
    let vehicleOn: Bool
    let chargeDurationSoc: Int
    /// Nil when never reported, as are `odometer` and the values from `rangeIdeal` on: absence
    /// hides the field, a 0 would be drawn.
    let chargeLimitSoc: Int?
    let speed: Double
    let odometer: Double?
    let chargeVoltage: Double
    let chargeCurrent: Double
    let rangeIdeal: Double?
    let voltage12v: Double?
    let cabinTemp: Double?
    let ambientTemp: Double?
    let locked: Bool?
    /// When the module reported the data. Nil on a transport without a module clock (V2) and in
    /// older stored data.
    let dataTime: Int?
    /// When the data was stored; decides whether it may still be shown.
    let timestamp: Int

    /// The time the shown age counts from. The server answers with what it last heard, so
    /// [timestamp] alone would read "Just now" for a car silent for days.
    var shownTime: Int {
        guard let dataTime, dataTime > 0, dataTime <= timestamp else { return timestamp }
        return dataTime
    }

    /// How old cached data may be before the widget shows "No Data". Keep in step with
    /// `MAX_DATA_AGE_SECONDS` in `android/.../OVMSWidgetProvider.kt`.
    static let maxDataAge: TimeInterval = 24 * 60 * 60

    static let placeholder = WidgetData(
        vehicleId: "DEMO",
        soc: 75.0,
        rangeEst: 280.0,
        isCharging: true,
        chargeDurationFull: 45,
        batteryTemp: 24.5,
        batteryPower: -11.2,
        chargePower: 11.5,
        vehicleOn: false,
        chargeDurationSoc: 30,
        chargeLimitSoc: 80,
        speed: 0.0,
        odometer: 12543.2,
        chargeVoltage: 230.0,
        chargeCurrent: 16.0,
        rangeIdeal: 310.0,
        voltage12v: 12.6,
        cabinTemp: 21.0,
        ambientTemp: 14.5,
        locked: true,
        dataTime: nil,
        timestamp: Int(Date().timeIntervalSince1970)
    )

    /// Reads the cached metrics for one widget. The app writes every metric as
    /// `widget_<metric>_<vehicleId>` and as bare `widget_<metric>`; the bare keys describe the vehicle
    /// named by `widget_vehicle_id`, written in the same batch.
    ///
    /// The bare keys only serve a widget that follows the active vehicle (`vehicleId` nil), and only
    /// while `widget_vehicle_id` names that car: `active_vehicle_id` moves at the switch, the bare
    /// keys with the new car's first write. Otherwise another car's numbers would show.
    static func loadFromUserDefaults(vehicleId: String?) -> WidgetData? {
        guard let sharedDefaults = UserDefaults(suiteName: "group.CrashOverride.OVMS") else {
            widgetLog("Widget: Failed to access App Group")
            return nil
        }

        let followsActiveVehicle = vehicleId == nil
        let targetVehicleId = vehicleId
            ?? sharedDefaults.string(forKey: "active_vehicle_id")
            ?? "Vehicle"

        widgetLog("Widget: Loading cached data for one vehicle")

        func stored(_ key: String) -> Any? {
            if let value = sharedDefaults.object(forKey: "\(key)_\(targetVehicleId)") { return value }
            guard followsActiveVehicle,
                  sharedDefaults.string(forKey: "widget_vehicle_id") == targetVehicleId
            else { return nil }
            return sharedDefaults.object(forKey: key)
        }

        /// Nil when absent, so a genuine 0 is not mistaken for a missing reading.
        func getDouble(_ key: String) -> Double? {
            guard let value = stored(key) as? NSNumber else { return nil }
            let result = value.doubleValue
            return result.isFinite ? result : nil
        }

        func getInt(_ key: String) -> Int {
            (stored(key) as? NSNumber)?.intValue ?? 0
        }

        func getOptionalInt(_ key: String) -> Int? {
            (stored(key) as? NSNumber)?.intValue
        }

        func getBool(_ key: String) -> Bool {
            (stored(key) as? NSNumber)?.boolValue ?? false
        }

        func getOptionalBool(_ key: String) -> Bool? {
            (stored(key) as? NSNumber)?.boolValue
        }

        let timestamp = getInt("widget_timestamp")

        widgetLog("Widget: Loaded data with timestamp \(timestamp)")

        if timestamp == 0 || Date().timeIntervalSince1970 - Double(timestamp) > maxDataAge {
            widgetLog("Widget: Data is stale or missing")
            return nil
        }

        // The SOC must be there too: a vehicle selected before it ever reported has a timestamp
        // without a reading, and "0 %" would be wrong. Mirrors `hasValidData` in
        // `android/.../OVMSWidgetProvider.kt`.
        guard let soc = getDouble("widget_soc") else {
            widgetLog("Widget: No state of charge stored for this vehicle")
            return nil
        }

        return WidgetData(
            vehicleId: targetVehicleId,
            soc: soc,
            rangeEst: getDouble("widget_range_est"),
            isCharging: getBool("widget_is_charging"),
            chargeDurationFull: getInt("widget_charge_duration_full"),
            batteryTemp: getDouble("widget_battery_temp"),
            batteryPower: getDouble("widget_battery_power"),
            chargePower: getDouble("widget_charge_power"),
            vehicleOn: getBool("widget_vehicle_on"),
            chargeDurationSoc: getInt("widget_charge_duration_soc"),
            chargeLimitSoc: getOptionalInt("widget_charge_limit_soc"),
            speed: getDouble("widget_speed") ?? 0.0,
            odometer: getDouble("widget_odometer"),
            chargeVoltage: getDouble("widget_charge_voltage") ?? 0.0,
            chargeCurrent: getDouble("widget_charge_current") ?? 0.0,
            rangeIdeal: getDouble("widget_range_ideal"),
            voltage12v: getDouble("widget_voltage_12v"),
            cabinTemp: getDouble("widget_cabin_temp"),
            ambientTemp: getDouble("widget_ambient_temp"),
            locked: getOptionalBool("widget_locked"),
            dataTime: getOptionalInt("widget_data_time"),
            timestamp: timestamp
        )
    }
}

// MARK: - Timeline Entry
@available(iOS 16.0, *)
struct OVMSWidgetEntry: TimelineEntry {
    let date: Date
    let widgetData: WidgetData?
    let configuration: ConfigurationAppIntent
    let useImperial: Bool
    let useFahrenheit: Bool
    /// The app's exported theme, for the `app` theme and accent.
    let appTheme: AppThemeExport
    /// The shown vehicle's own map colour (`rrggbb`), for the `vehicle` accent.
    let vehicleColorHex: String?
    /// The shown vehicle's name as the app lists it; the large widget's title.
    let vehicleName: String?

    var fieldContext: WidgetFieldContext {
        WidgetFieldContext(useImperial: useImperial, useFahrenheit: useFahrenheit,
                           rangeVariant: configuration.rangeVariant)
    }

    /// Each slot's value, with stand-ins for idle charging-only fields.
    var slotFields: [WidgetFieldValue?] {
        guard let widgetData else { return [] }
        return widgetData.resolveSlots(configuration.fields, fieldContext)
    }

    /// The slots that have something to show, in slot order.
    var resolvedFields: [WidgetFieldValue] { slotFields.compactMap { $0 } }

    /// The value of the first slot, the one the compact sizes show.
    var primaryField: WidgetFieldValue? { slotFields.first ?? nil }
}

// MARK: - Widget Credentials
/// Reads the API key for the widget's own refresh. It allows remote vehicle control, so it is in the
/// Keychain, not in the App Group defaults, which travel in device backups. The app writes it via
/// flutter_secure_storage with the app group as access group; the attributes must match the
/// plugin's: `kSecClassGenericPassword`, account = key name, service = the plugin default.
enum WidgetCredentials {
    private static let appGroupId = "group.CrashOverride.OVMS"
    private static let keychainService = "flutter_secure_storage_service"
    private static let apiKeyAccount = "widget_api_key"

    static func apiKey() -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: keychainService,
            kSecAttrAccount: apiKeyAccount,
            kSecAttrAccessGroup: appGroupId,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess,
           let data = item as? Data,
           let value = String(data: data, encoding: .utf8),
           !value.isEmpty {
            return value
        }
        if status != errSecItemNotFound {
            widgetLog("Widget: Keychain read failed with status \(status)")
        }
        // Legacy location, until the first launch after an app update migrates the key.
        let legacy = UserDefaults(suiteName: appGroupId)?.string(forKey: apiKeyAccount)
        if let legacy, !legacy.isEmpty {
            widgetLog("Widget: Using legacy API key location; app has not migrated yet")
            return legacy
        }
        return nil
    }
}

// MARK: - Timeline Provider
@available(iOS 16.0, *)
struct OVMSWidgetProvider: AppIntentTimelineProvider {
    private func getUnitPreference() -> Bool {
        guard let sharedDefaults = UserDefaults(suiteName: "group.CrashOverride.OVMS") else {
            return false
        }
        return sharedDefaults.bool(forKey: "widget_use_imperial")
    }

    private func getTemperaturePreference() -> Bool {
        guard let sharedDefaults = UserDefaults(suiteName: "group.CrashOverride.OVMS") else {
            return false
        }
        return sharedDefaults.bool(forKey: "widget_use_fahrenheit")
    }

    /// Builds an entry with everything a view needs besides the system's environment. The vehicle is
    /// the one shown, so its name and colour match the numbers.
    private func makeEntry(date: Date, widgetData: WidgetData?, configuration: ConfigurationAppIntent) -> OVMSWidgetEntry {
        let vehicle = SavedVehicles.vehicle(withId: widgetData?.vehicleId ?? configuration.vehicle?.id)
        return OVMSWidgetEntry(
            date: date,
            widgetData: widgetData,
            configuration: configuration,
            useImperial: getUnitPreference(),
            useFahrenheit: getTemperaturePreference(),
            appTheme: AppThemeExport.load(),
            vehicleColorHex: vehicle?.mapIconColor,
            vehicleName: vehicle?.displayName ?? configuration.vehicle?.displayName
        )
    }

    func placeholder(in context: Context) -> OVMSWidgetEntry {
        makeEntry(date: Date(), widgetData: WidgetData.placeholder, configuration: ConfigurationAppIntent())
    }

    func snapshot(for configuration: ConfigurationAppIntent, in context: Context) async -> OVMSWidgetEntry {
        if context.isPreview {
            return makeEntry(date: Date(), widgetData: WidgetData.placeholder, configuration: configuration)
        } else {
            let vehicleId = configuration.vehicle?.id
            let widgetData = WidgetData.loadFromUserDefaults(vehicleId: vehicleId)
            return makeEntry(date: Date(), widgetData: widgetData, configuration: configuration)
        }
    }

    func timeline(for configuration: ConfigurationAppIntent, in context: Context) async -> Timeline<OVMSWidgetEntry> {
        let currentDate = Date()
        var vehicleId = configuration.vehicle?.id

        widgetLog("Widget Timeline: Configured vehicle present: \(vehicleId != nil)")

        var widgetData: WidgetData? = nil

        if let sharedDefaults = UserDefaults(suiteName: "group.CrashOverride.OVMS"),
           let server = sharedDefaults.string(forKey: "widget_api_server"),
           let apiKey = WidgetCredentials.apiKey(),
           !server.isEmpty {

            if vehicleId == nil {
                vehicleId = sharedDefaults.string(forKey: "active_vehicle_id")
                widgetLog("Widget Timeline: No vehicle configured, using active vehicle")
            }

            let cachedData = WidgetData.loadFromUserDefaults(vehicleId: configuration.vehicle?.id)
            let calculatedAge = cachedData.map { Date().timeIntervalSince1970 - Double($0.timestamp) } ?? Double.infinity
            let cacheAge = calculatedAge.isFinite ? calculatedAge : Double.infinity

            widgetLog("Widget: Cache age \(cacheAge.isFinite ? String(Int(cacheAge)) : "invalid") seconds")

            // Fetch only when the cache is over 5 minutes old or missing: all widgets share it.
            if cacheAge > 300, let targetVehicleId = vehicleId, !targetVehicleId.isEmpty {
                widgetLog("Widget: Cache is stale, fetching from API")
                widgetData = await WidgetAPIService.fetchWidgetData(server: server, apiKey: apiKey, vehicleId: targetVehicleId)

                if let data = widgetData {
                    widgetLog("Widget: API fetch successful, saving to UserDefaults")
                    saveWidgetDataToUserDefaults(data: data, vehicleId: targetVehicleId)
                } else {
                    widgetLog("Widget: API fetch failed, will use cached data")
                    // Even if stale.
                    widgetData = cachedData
                }
            } else if cacheAge <= 300 {
                widgetLog("Widget: Using fresh cached data (\(Int(cacheAge))s old)")
                widgetData = cachedData
            } else {
                widgetLog("Widget: No vehicle ID available for API fetch")
            }
        } else {
            widgetLog("Widget: No API configuration - server is MQTT-only or not configured. Using cached data from when app was running.")
        }

        // The API fetch failed or was skipped.
        if widgetData == nil {
            widgetLog("Widget Timeline: Loading cached data")
            widgetData = WidgetData.loadFromUserDefaults(vehicleId: configuration.vehicle?.id)
        }

        if widgetData == nil {
            widgetLog("Widget Timeline: No data available, will show 'No Data' state")
        }

        let entry = makeEntry(date: currentDate, widgetData: widgetData, configuration: configuration)

        // Refresh every 15 minutes
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: currentDate)!
        return Timeline(entries: [entry], policy: .after(nextUpdate))
    }

    private func saveWidgetDataToUserDefaults(data: WidgetData, vehicleId: String) {
        guard let sharedDefaults = UserDefaults(suiteName: "group.CrashOverride.OVMS") else {
            widgetLog("Widget: Failed to access App Group for saving")
            return
        }

        // Vehicle-specific keys only: the bare keys belong to the active vehicle and are the app's
        // to write.
        func saveValue(_ key: String, _ value: Any) {
            sharedDefaults.set(value, forKey: "\(key)_\(vehicleId)")
        }

        // An absent value removes the key; the last one must not stand under a fresh timestamp.
        func saveOptional(_ key: String, _ value: Any?) {
            guard let value else {
                sharedDefaults.removeObject(forKey: "\(key)_\(vehicleId)")
                return
            }
            saveValue(key, value)
        }

        saveValue("widget_soc", data.soc)
        saveOptional("widget_range_est", data.rangeEst)
        saveValue("widget_is_charging", data.isCharging)
        saveValue("widget_charge_duration_full", data.chargeDurationFull)
        saveOptional("widget_battery_temp", data.batteryTemp)
        saveOptional("widget_battery_power", data.batteryPower)
        saveOptional("widget_charge_power", data.chargePower)
        saveValue("widget_vehicle_on", data.vehicleOn)
        saveValue("widget_charge_duration_soc", data.chargeDurationSoc)
        saveOptional("widget_charge_limit_soc", data.chargeLimitSoc)
        saveValue("widget_speed", data.speed)
        saveOptional("widget_odometer", data.odometer)
        saveValue("widget_charge_voltage", data.chargeVoltage)
        saveValue("widget_charge_current", data.chargeCurrent)
        saveOptional("widget_range_ideal", data.rangeIdeal)
        saveOptional("widget_voltage_12v", data.voltage12v)
        saveOptional("widget_cabin_temp", data.cabinTemp)
        saveOptional("widget_ambient_temp", data.ambientTemp)
        saveOptional("widget_locked", data.locked)
        saveOptional("widget_data_time", data.dataTime)
        saveValue("widget_timestamp", data.timestamp)

        widgetLog("Widget: Saved data to UserDefaults for one vehicle")
    }
}

// MARK: - Helper Functions

/// Nil for NaN, infinity and anything outside Int's range: `Int(_: Double)` traps on those, taking
/// the widget extension down.
func safeInt(_ value: Double) -> Int? {
    // Double(Int.max) rounds up to 2^63, itself out of range, hence `<`.
    guard value.isFinite, value >= Double(Int.min), value < Double(Int.max) else { return nil }
    return Int(value)
}

/// Like `safeInt`, but 0 instead of nil.
func safeIntConvert(_ value: Double) -> Int {
    return safeInt(value) ?? 0
}

func formatDuration(_ minutes: Int) -> String {
    if minutes < 60 {
        return "\(minutes)m"
    } else {
        let hours = minutes / 60
        let mins = minutes % 60
        return "\(hours)h \(mins)m"
    }
}

func lastUpdateText(timestamp: Int) -> String {
    let updateDate = Date(timeIntervalSince1970: TimeInterval(timestamp))
    let diff = Date().timeIntervalSince(updateDate)

    guard diff.isFinite else {
        return String(localized: "Unknown")
    }

    if diff < 60 {
        return String(localized: "Just now")
    } else if diff < 3600 {
        return String(localized: "\(safeIntConvert(diff / 60)) min ago")
    } else if diff < 2 * 86400 {
        return String(localized: "\(safeIntConvert(diff / 3600)) h ago")
    } else {
        return String(localized: "\(safeIntConvert(diff / 86400)) d ago")
    }
}
