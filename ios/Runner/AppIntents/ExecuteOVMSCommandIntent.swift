//
//  ExecuteOVMSCommandIntent.swift
//  Runner
//
//  OVMS Connect - Execute Command via Shortcuts
//

import AppIntents
import Foundation

/// The command parameters with the PIN and the command's arguments masked. NSLog goes to the system
/// log (Console.app, sysdiagnose archives), and a raw command can carry a secret too
/// (`config set modem pincode 1234`), so only its verb is logged.
func ovmsRedactedForLog(_ params: [String: Any]) -> [String: Any] {
    var redacted = params
    if redacted["pin"] != nil { redacted["pin"] = "***" }
    if let command = redacted["commandString"] as? String {
        redacted["commandString"] = ovmsCommandForLog(command)
    }
    return redacted
}

/// A shell command as it may be logged: the verb, and the rest by its length.
func ovmsCommandForLog(_ command: String?) -> String {
    guard let command = command else { return "nil" }
    let trimmed = command.trimmingCharacters(in: .whitespaces)
    guard let space = trimmed.firstIndex(of: " ") else { return trimmed }
    let rest = trimmed[trimmed.index(after: space)...]
    return "\(trimmed[..<space]) <\(rest.count) chars>"
}

@available(iOS 16.0, *)
public struct ExecuteOVMSCommandIntent: AppIntent {
    public static var title: LocalizedStringResource = "Execute OVMS Command"
    public static var description = IntentDescription("Send a command to your OVMS vehicle")
    // Acts on the vehicle: never from a locked phone (Siri's default would allow it).
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    @Parameter(title: "Command Name", description: "Name of a custom command to execute")
    var commandName: String?

    @Parameter(title: "Command String", description: "Raw OVMS command string to execute")
    var commandString: String?

    @Parameter(title: "PIN", description: "PIN for PIN-protected commands (optional)")
    var pin: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Execute \(\.$commandName) on \(\.$vehicleId)") {
            \.$commandString
            \.$pin
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        NSLog("🔵 OVMS ExecuteOVMSCommandIntent: Starting perform()")
        NSLog("🔵 OVMS Parameters - vehicleId: \(vehicleId ?? "nil"), commandName: \(commandName ?? "nil"), commandString: \(ovmsCommandForLog(commandString))")

        let messenger = ShortcutsMessenger.shared

        var params: [String: Any] = [:]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }
        if let commandName = commandName, !commandName.isEmpty {
            params["commandName"] = commandName
        }
        if let commandString = commandString, !commandString.isEmpty {
            params["commandString"] = commandString
        }
        if let pin = pin, !pin.isEmpty {
            params["pin"] = pin
        }

        NSLog("🔵 OVMS Prepared params: \(ovmsRedactedForLog(params))")

        let hasCommandName = !(commandName?.isEmpty ?? true)
        let hasCommandString = !(commandString?.isEmpty ?? true)

        NSLog("🔵 OVMS Validation - hasCommandName: \(hasCommandName), hasCommandString: \(hasCommandString)")

        if !hasCommandName && !hasCommandString {
            NSLog("🔴 OVMS Missing both commandName and commandString")
            return .result(dialog: "❌ Please provide either Command Name or Command String")
        }

        do {
            NSLog("🔵 OVMS Calling messenger.executeCommand()")
            let result = try await messenger.executeCommand(params: params)
            NSLog("🟢 OVMS Got result, success: \(result["success"] as? Bool ?? false)")

            let success = result["success"] as? Bool ?? false
            let message = result["message"] as? String ?? "Unknown result"
            let response = result["response"] as? String

            if success {
                let dialogMessage = response ?? message
                return .result(dialog: "✓ \(dialogMessage)")
            } else {
                return .result(dialog: "✗ \(message)")
            }
        } catch {
            NSLog("🔴 OVMS Error: \(error)")
            return .result(dialog: "❌ \(error.localizedDescription)")
        }
    }
}

// MARK: - Custom Error Types
@available(iOS 16.0, *)
enum ExecuteCommandError: Error, LocalizedError {
    case missingCommand
    case executionFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingCommand:
            return "Either Command Name or Command String must be provided"
        case .executionFailed(let message):
            return message
        }
    }
}

// MARK: - Shortcuts Messenger
/// Sends commands to Flutter over a MethodChannel.
@available(iOS 16.0, *)
class ShortcutsMessenger {
    static let shared = ShortcutsMessenger()

    private let channelName = "com.ovms.connect/shortcuts"

    /// How long to wait for the implicit engine when the intent finds none. A connecting scene brings
    /// one up within this; a process launched in the background for the intent never gets one.
    private let engineWait: TimeInterval = 5

    /// Backstop for a reply that never comes: an engine torn down mid-call drops its reply block. Must
    /// exceed the Dart side's worst case (three connection attempts of 15/20/25 s plus a 30 s reply
    /// window).
    private let replyTimeout: TimeInterval = 120

    private init() {}

    /// The engine's messenger, waiting up to [engineWait] for one.
    @MainActor
    private func awaitMessenger(_ appDelegate: AppDelegate) async -> FlutterBinaryMessenger? {
        let deadline = Date().addingTimeInterval(engineWait)
        while true {
            if let messenger = appDelegate.flutterBinaryMessenger {
                return messenger
            }
            if Date() >= deadline {
                return nil
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    @MainActor
    func executeCommand(params: [String: Any]) async throws -> [String: Any] {
        NSLog("🔵 OVMS ShortcutsMessenger: executeCommand called with params: \(ovmsRedactedForLog(params))")

        guard let appDelegate = UIApplication.shared.delegate as? AppDelegate else {
            NSLog("🔴 OVMS ShortcutsMessenger: AppDelegate not available")
            throw ExecuteCommandError.executionFailed("App not available")
        }

        guard let flutterBinaryMessenger = await awaitMessenger(appDelegate) else {
            NSLog("🔴 OVMS ShortcutsMessenger: no Flutter engine (process started in the background)")
            throw ExecuteCommandError.executionFailed("App is not running. Please open the app first.")
        }
        NSLog("🟢 OVMS ShortcutsMessenger: Got Flutter binary messenger")

        let methodChannel = FlutterMethodChannel(
            name: channelName,
            binaryMessenger: flutterBinaryMessenger
        )
        NSLog("🟢 OVMS ShortcutsMessenger: Created method channel: \(channelName)")

        return try await withCheckedThrowingContinuation { continuation in
            // The reply and the timeout both run on the main queue, so this flag needs no lock.
            var resumed = false
            func finish(_ outcome: Result<[String: Any], Error>) {
                guard !resumed else { return }
                resumed = true
                continuation.resume(with: outcome)
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + replyTimeout) {
                if !resumed {
                    NSLog("🔴 OVMS ShortcutsMessenger: no reply within \(Int(self.replyTimeout)) s")
                }
                finish(.failure(ExecuteCommandError.executionFailed("The app did not respond in time.")))
            }

            NSLog("🔵 OVMS ShortcutsMessenger: Invoking method channel...")
            methodChannel.invokeMethod("executeCommand", arguments: params) { result in
                // Never log the result: the module's text can echo what the command carried.
                NSLog("🔵 OVMS ShortcutsMessenger: Method channel returned")
                DispatchQueue.main.async {
                    if let error = result as? FlutterError {
                        NSLog("🔴 OVMS ShortcutsMessenger: FlutterError: \(error.code)")
                        finish(.failure(ExecuteCommandError.executionFailed(error.message ?? "Unknown error")))
                    } else if let resultDict = result as? [String: Any] {
                        NSLog("🟢 OVMS ShortcutsMessenger: Success with result dict")
                        finish(.success(resultDict))
                    } else if result == nil {
                        NSLog("🔴 OVMS ShortcutsMessenger: Result is nil - handler might not be set")
                        finish(.failure(ExecuteCommandError.executionFailed("App is not responding. Please open the app first.")))
                    } else {
                        NSLog("🔴 OVMS ShortcutsMessenger: Invalid response type: \(type(of: result))")
                        finish(.failure(ExecuteCommandError.executionFailed("Invalid response from app")))
                    }
                }
            }
        }
    }
}

// MARK: - Specific Command Intents

@available(iOS 16.0, *)
public struct LockVehicleIntent: AppIntent {
    public static var title: LocalizedStringResource = "Lock Vehicle"
    public static var description = IntentDescription("Lock your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    @Parameter(title: "PIN", description: "PIN for authentication")
    var pin: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "lock"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }
        if let pin = pin, !pin.isEmpty {
            params["pin"] = pin
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct UnlockVehicleIntent: AppIntent {
    public static var title: LocalizedStringResource = "Unlock Vehicle"
    public static var description = IntentDescription("Unlock your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    @Parameter(title: "PIN", description: "PIN for authentication")
    var pin: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "unlock"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }
        if let pin = pin, !pin.isEmpty {
            params["pin"] = pin
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct WakeUpVehicleIntent: AppIntent {
    public static var title: LocalizedStringResource = "Wake Up Vehicle"
    public static var description = IntentDescription("Wake up your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "wakeup"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct StartClimateIntent: AppIntent {
    public static var title: LocalizedStringResource = "Start Climate Control"
    public static var description = IntentDescription("Start climate control in your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "climatecontrol on"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct StopClimateIntent: AppIntent {
    public static var title: LocalizedStringResource = "Stop Climate Control"
    public static var description = IntentDescription("Stop climate control in your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "climatecontrol off"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct StartChargingIntent: AppIntent {
    public static var title: LocalizedStringResource = "Start Charging"
    public static var description = IntentDescription("Start charging your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "charge start"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct StopChargingIntent: AppIntent {
    public static var title: LocalizedStringResource = "Stop Charging"
    public static var description = IntentDescription("Stop charging your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "charge stop"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct ChargeCooldownIntent: AppIntent {
    public static var title: LocalizedStringResource = "Charge Cooldown"
    public static var description = IntentDescription("Run charge cooldown for your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "charge cooldown"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct EnableValetIntent: AppIntent {
    public static var title: LocalizedStringResource = "Enable Valet Mode"
    public static var description = IntentDescription("Enable valet mode for your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    @Parameter(title: "PIN", description: "PIN for authentication")
    var pin: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "valet"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }
        if let pin = pin, !pin.isEmpty {
            params["pin"] = pin
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct DisableValetIntent: AppIntent {
    public static var title: LocalizedStringResource = "Disable Valet Mode"
    public static var description = IntentDescription("Disable valet mode for your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    @Parameter(title: "PIN", description: "PIN for authentication")
    var pin: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "unvalet"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }
        if let pin = pin, !pin.isEmpty {
            params["pin"] = pin
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct Homelink1Intent: AppIntent {
    public static var title: LocalizedStringResource = "Trigger Homelink 1"
    public static var description = IntentDescription("Trigger Homelink 1 on your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "homelink 1"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct Homelink2Intent: AppIntent {
    public static var title: LocalizedStringResource = "Trigger Homelink 2"
    public static var description = IntentDescription("Trigger Homelink 2 on your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "homelink 2"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

@available(iOS 16.0, *)
public struct Homelink3Intent: AppIntent {
    public static var title: LocalizedStringResource = "Trigger Homelink 3"
    public static var description = IntentDescription("Trigger Homelink 3 on your OVMS vehicle")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Vehicle ID", description: "The ID of the vehicle (optional, uses active vehicle if empty)")
    var vehicleId: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        var params: [String: Any] = ["commandString": "homelink 3"]
        if let vehicleId = vehicleId, !vehicleId.isEmpty {
            params["vehicleId"] = vehicleId
        }

        let result = try await ShortcutsMessenger.shared.executeCommand(params: params)

        let success = result["success"] as? Bool ?? false
        let message = result["message"] as? String ?? "Unknown result"
        let response = result["response"] as? String

        if success {
            return .result(dialog: "✓ \(response ?? message)")
        } else {
            return .result(dialog: "✗ \(message)")
        }
    }
}

// MARK: - App Intent Provider
/// The Siri phrases and shortcuts offered to the system.
@available(iOS 16.0, *)
public struct OVMSShortcutsProvider: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        return [
            AppShortcut(
                intent: LockVehicleIntent(),
                phrases: [
                    "Lock my vehicle with \(.applicationName)",
                    "Lock car with \(.applicationName)",
                ],
                shortTitle: "Lock Vehicle",
                systemImageName: "lock.fill"
            ),

            AppShortcut(
                intent: UnlockVehicleIntent(),
                phrases: [
                    "Unlock my vehicle with \(.applicationName)",
                    "Unlock car with \(.applicationName)",
                ],
                shortTitle: "Unlock Vehicle",
                systemImageName: "lock.open.fill"
            ),

            AppShortcut(
                intent: WakeUpVehicleIntent(),
                phrases: [
                    "Wake up my vehicle with \(.applicationName)",
                    "Wake car with \(.applicationName)",
                ],
                shortTitle: "Wake Up Car",
                systemImageName: "bolt.fill"
            ),

            AppShortcut(
                intent: StartClimateIntent(),
                phrases: [
                    "Start climate control with \(.applicationName)",
                    "Turn on AC with \(.applicationName)",
                ],
                shortTitle: "Start Climate",
                systemImageName: "snowflake"
            ),

            AppShortcut(
                intent: StopClimateIntent(),
                phrases: [
                    "Stop climate control with \(.applicationName)",
                    "Turn off AC with \(.applicationName)",
                ],
                shortTitle: "Stop Climate",
                systemImageName: "wind"
            ),

            AppShortcut(
                intent: StartChargingIntent(),
                phrases: [
                    "Start charging with \(.applicationName)",
                    "Begin charging car with \(.applicationName)",
                ],
                shortTitle: "Start Charging",
                systemImageName: "bolt.car.fill"
            ),

            AppShortcut(
                intent: StopChargingIntent(),
                phrases: [
                    "Stop charging with \(.applicationName)",
                    "End charging car with \(.applicationName)",
                ],
                shortTitle: "Stop Charging",
                systemImageName: "xmark.circle.fill"
            ),

            AppShortcut(
                intent: EnableValetIntent(),
                phrases: [
                    "Enable valet mode with \(.applicationName)",
                    "Turn on valet with \(.applicationName)",
                ],
                shortTitle: "Enable Valet",
                systemImageName: "parkingsign.circle.fill"
            ),

            AppShortcut(
                intent: DisableValetIntent(),
                phrases: [
                    "Disable valet mode with \(.applicationName)",
                    "Turn off valet with \(.applicationName)",
                ],
                shortTitle: "Disable Valet",
                systemImageName: "parkingsign.circle"
            ),

            // For advanced users: homelink and any other command.
            AppShortcut(
                intent: ExecuteOVMSCommandIntent(),
                phrases: [
                    "Execute \(.applicationName) command",
                    "Send command with \(.applicationName)",
                    "Control my vehicle with \(.applicationName)",
                ],
                shortTitle: "Execute Command",
                systemImageName: "terminal.fill"
            ),
        ]
    }
}
