//
//  WidgetPalette.swift
//  OVMSWidget
//
//  The widget's colours: built-in dark and light themes, the app's exported theme, the accent
//  presets, and how they resolve for one widget.
//

import SwiftUI
import WidgetKit
import Foundation

// MARK: - Theme Colours

/// The colour roles of one theme, mirroring the palette the app exports
/// (`widget_app_palette_dark` / `_light`).
struct WidgetThemeColors {
    let backgroundTop: Color
    let backgroundBottom: Color
    let text: Color
    let textSecondary: Color
    let textTertiary: Color
    /// What the `app` accent resolves to, and the colour of `info` icons under the `soc` accent.
    let accent: Color
    let success: Color
    let warning: Color
    let danger: Color

    /// The default look.
    static let dark = WidgetThemeColors(
        backgroundTop: Color(hex: "1A1A1A"),
        backgroundBottom: Color(hex: "0D0D0D"),
        text: .white,
        textSecondary: Color(hex: "999999"),
        textTertiary: Color(hex: "666666"),
        accent: Color(hex: "00D9FF"),
        success: Color(hex: "39FF14"),
        warning: Color(hex: "FFA500"),
        danger: Color(hex: "FF0000")
    )

    /// Darker than the dark theme's neon colours, which are illegible on white.
    static let light = WidgetThemeColors(
        backgroundTop: Color(hex: "F2F2F7"),
        backgroundBottom: Color(hex: "FFFFFF"),
        text: Color(hex: "1C1C1E"),
        textSecondary: Color(hex: "6C6C70"),
        textTertiary: Color(hex: "8E8E93"),
        accent: Color(hex: "007AFF"),
        success: Color(hex: "248A3D"),
        warning: Color(hex: "C93400"),
        danger: Color(hex: "D70015")
    )

    static func builtIn(dark: Bool) -> WidgetThemeColors { dark ? .dark : .light }

    /// Parses the app's exported palette. Nil when any role is missing or not six hex digits: a
    /// partial palette would mix two themes.
    init?(exportedJson: String?) {
        guard let exportedJson,
              let data = exportedJson.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        func color(_ key: String) -> Color? {
            guard let hex = json[key] as? String, hex.count == 6,
                  hex.allSatisfy({ $0.isHexDigit }) else { return nil }
            return Color(hex: hex)
        }
        guard let background = color("background"),
              let text = color("text"),
              let textSecondary = color("textSecondary"),
              let textTertiary = color("textTertiary"),
              let accent = color("accent"),
              let success = color("success"),
              let warning = color("warning"),
              let danger = color("danger") else {
            return nil
        }
        self.init(
            backgroundTop: background,
            backgroundBottom: background,
            text: text,
            textSecondary: textSecondary,
            textTertiary: textTertiary,
            accent: accent,
            success: success,
            warning: warning,
            danger: danger
        )
    }

    init(backgroundTop: Color, backgroundBottom: Color, text: Color, textSecondary: Color,
         textTertiary: Color, accent: Color, success: Color, warning: Color, danger: Color) {
        self.backgroundTop = backgroundTop
        self.backgroundBottom = backgroundBottom
        self.text = text
        self.textSecondary = textSecondary
        self.textTertiary = textTertiary
        self.accent = accent
        self.success = success
        self.warning = warning
        self.danger = danger
    }
}

// MARK: - App Theme Export

/// The app's theme as last exported: its mode and both palettes. Read by the provider but resolved
/// in the view, as only the view knows the system's colour scheme.
struct AppThemeExport {
    /// `system`, `light` or `dark`; missing counts as `system`.
    let mode: String
    let dark: WidgetThemeColors?
    let light: WidgetThemeColors?

    static let none = AppThemeExport(mode: "system", dark: nil, light: nil)

    static func load() -> AppThemeExport {
        guard let defaults = UserDefaults(suiteName: "group.CrashOverride.OVMS") else { return .none }
        return AppThemeExport(
            mode: defaults.string(forKey: "widget_app_theme_mode") ?? "system",
            dark: WidgetThemeColors(exportedJson: defaults.string(forKey: "widget_app_palette_dark")),
            light: WidgetThemeColors(exportedJson: defaults.string(forKey: "widget_app_palette_light"))
        )
    }

    func isDark(_ colorScheme: ColorScheme) -> Bool {
        switch mode {
        case "dark": return true
        case "light": return false
        default: return colorScheme == .dark
        }
    }

    /// The app's palette for its current mode, or the built-in theme of that mode if none was
    /// exported.
    func colors(_ colorScheme: ColorScheme) -> WidgetThemeColors {
        let dark = isDark(colorScheme)
        return (dark ? self.dark : self.light) ?? .builtIn(dark: dark)
    }

    /// The accent of the app theme in use, or the app's default accent if none was exported.
    func accent(_ colorScheme: ColorScheme) -> Color {
        let dark = isDark(colorScheme)
        return (dark ? self.dark : self.light)?.accent ?? Color(hex: "00D9FF")
    }
}

// MARK: - Accent Presets

@available(iOS 16.0, *)
extension WidgetAccent {
    var presetHex: String? {
        switch self {
        case .blue: return "2196F3"
        case .cyan: return "00D9FF"
        case .green: return "39FF14"
        case .orange: return "FFA500"
        case .red: return "FF3B30"
        case .purple: return "AF52DE"
        case .pink: return "FF2D55"
        case .soc, .app, .vehicle: return nil
        }
    }
}

// MARK: - Palette

/// The kind of value a row icon stands for. Each has its own colour under the `soc` accent; any
/// other accent colours them all alike.
enum WidgetTone {
    case info, success, warning
}

/// The colours of one widget in the current rendering mode. Theme and accent apply only in
/// `.fullColor`. In the tinted (home screen, iOS 18+) and vibrant (lock screen) modes the system
/// desaturates the view, so the palette defers to `.primary`/`.secondary`.
@available(iOS 16.0, *)
struct WidgetPalette {
    let renderingMode: WidgetRenderingMode
    let theme: WidgetThemeColors
    /// Nil under the `soc` accent (and `vehicle` without a vehicle colour): the gauge then follows the
    /// SOC bands and icons keep their own colours.
    let accentOverride: Color?

    var isFullColor: Bool { renderingMode == .fullColor }

    var primaryText: Color { isFullColor ? theme.text : .primary }
    var secondaryText: Color { isFullColor ? theme.textSecondary : .secondary }
    var tertiaryText: Color { isFullColor ? theme.textTertiary : .secondary }
    /// Neutral in every theme, so only the filled part is coloured.
    var gaugeTrack: Color { isFullColor ? Color.gray.opacity(0.3) : Color.primary.opacity(0.25) }

    /// The bolt and the charging badge.
    var chargingColor: Color {
        guard isFullColor else { return .primary }
        return accentOverride ?? theme.success
    }

    func iconColor(_ tone: WidgetTone) -> Color {
        guard isFullColor else { return .primary }
        if let accentOverride { return accentOverride }
        switch tone {
        case .info: return theme.accent
        case .success: return theme.success
        case .warning: return theme.warning
        }
    }

    /// The gauge's colour. `soc` accent: green while charging, otherwise the SOC band. Any other
    /// accent: the accent, but always red below 20 %. Mirrors `gaugeColor` in
    /// `android/.../OVMSWidgetProvider.kt`.
    func socColor(_ soc: Double, isCharging: Bool) -> Color {
        guard isFullColor else { return .primary }
        if let accentOverride {
            return soc < 20 ? theme.danger : accentOverride
        }
        if isCharging { return theme.success }
        if soc < 20 { return theme.danger }
        if soc < 50 { return theme.warning }
        return theme.success
    }

    @ViewBuilder
    var background: some View {
        if isFullColor {
            LinearGradient(
                gradient: Gradient(colors: [theme.backgroundTop, theme.backgroundBottom]),
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            // The system paints its own tinted ground and would flatten anything drawn here.
            Color.clear
        }
    }

    static func resolve(
        configuration: ConfigurationAppIntent,
        appTheme: AppThemeExport,
        vehicleColorHex: String?,
        colorScheme: ColorScheme,
        renderingMode: WidgetRenderingMode
    ) -> WidgetPalette {
        let theme: WidgetThemeColors
        switch configuration.theme {
        case .dark: theme = .dark
        case .light: theme = .light
        case .system: theme = .builtIn(dark: colorScheme == .dark)
        case .app: theme = appTheme.colors(colorScheme)
        }

        let accentOverride: Color?
        switch configuration.accent {
        case .soc: accentOverride = nil
        case .app: accentOverride = appTheme.accent(colorScheme)
        case .vehicle: accentOverride = vehicleColorHex.map { Color(hex: $0) }
        default: accentOverride = configuration.accent.presetHex.map { Color(hex: $0) }
        }

        return WidgetPalette(renderingMode: renderingMode, theme: theme, accentOverride: accentOverride)
    }
}

// MARK: - Color Extension
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
