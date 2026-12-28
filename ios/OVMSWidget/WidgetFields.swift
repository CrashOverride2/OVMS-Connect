//
//  WidgetFields.swift
//  OVMSWidget
//
//  Turns a configured field into what a widget draws, for every size.
//

import SwiftUI
import WidgetKit
import Foundation

/// The concrete value a field resolved to: `range_auto` is either range or time to full. The large
/// widget's grid uses it to leave out what the configured fields already show.
enum WidgetFieldKind: Hashable {
    case range, timeToFull, batteryTemp, chargePower, odometer, voltage12v
    case cabinTemp, ambientTemp, lockState, chargeLimit
}

/// One drawable field; `tone` colours its icon under the `soc` accent.
struct WidgetFieldValue: Identifiable {
    let kind: WidgetFieldKind
    let value: String
    let label: String
    let symbol: String
    let tone: WidgetTone

    var id: WidgetFieldKind { kind }
}

/// The settings a field needs besides the data.
@available(iOS 16.0, *)
struct WidgetFieldContext {
    let useImperial: Bool
    let useFahrenheit: Bool
    let rangeVariant: WidgetRangeVariant
}

@available(iOS 16.0, *)
extension WidgetData {
    /// The value a field shows, or nil when never reported, or not charging for a charging-only one.
    func resolve(_ field: WidgetField, _ context: WidgetFieldContext) -> WidgetFieldValue? {
        switch field {
        case .rangeAuto:
            return resolve(.timeToFull, context) ?? resolve(.range, context)
        case .range:
            guard let km = context.rangeVariant == .ideal ? (rangeIdeal ?? rangeEst) : rangeEst else { return nil }
            return WidgetFieldValue(
                kind: .range,
                value: UnitConverter.formatDistance(km, useImperial: context.useImperial),
                label: String(localized: "range"),
                symbol: "map.fill",
                tone: .info
            )
        case .timeToFull:
            guard isCharging, chargeDurationFull > 0 else { return nil }
            return WidgetFieldValue(
                kind: .timeToFull,
                value: formatDuration(chargeDurationFull),
                label: String(localized: "to full"),
                symbol: "clock.fill",
                tone: .info
            )
        case .batteryTemp:
            return temperature(batteryTemp, kind: .batteryTemp, label: String(localized: "battery"),
                               symbol: "thermometer", context)
        case .cabinTemp:
            return temperature(cabinTemp, kind: .cabinTemp, label: String(localized: "cabin"),
                               symbol: "car.fill", context)
        case .ambientTemp:
            return temperature(ambientTemp, kind: .ambientTemp, label: String(localized: "outside"),
                               symbol: "cloud.sun.fill", context)
        case .chargePower:
            guard isCharging, let chargePower, chargePower > 0 else { return nil }
            return WidgetFieldValue(
                kind: .chargePower,
                value: String(format: "%.1f kW", chargePower),
                label: String(localized: "power"),
                symbol: "bolt.circle.fill",
                tone: .success
            )
        case .odometer:
            guard let odometer else { return nil }
            return WidgetFieldValue(
                kind: .odometer,
                value: UnitConverter.formatDistance(odometer, useImperial: context.useImperial),
                label: String(localized: "odometer"),
                symbol: "speedometer",
                tone: .info
            )
        case .voltage12v:
            guard let voltage12v else { return nil }
            return WidgetFieldValue(
                kind: .voltage12v,
                value: String(format: "%.1f V", voltage12v),
                label: String(localized: "12 V"),
                symbol: "minus.plus.batteryblock.fill",
                tone: .warning
            )
        case .lockState:
            guard let locked else { return nil }
            return WidgetFieldValue(
                kind: .lockState,
                value: locked ? String(localized: "Locked") : String(localized: "Unlocked"),
                label: String(localized: "doors"),
                symbol: locked ? "lock.fill" : "lock.open.fill",
                tone: locked ? .success : .warning
            )
        case .chargeLimit:
            guard let chargeLimitSoc, chargeLimitSoc > 0 else { return nil }
            return WidgetFieldValue(
                kind: .chargeLimit,
                value: String(format: "%d %%", chargeLimitSoc),
                label: String(localized: "limit"),
                symbol: "battery.75percent",
                tone: .success
            )
        case .none:
            return nil
        }
    }

    /// Fields that mean something only while the car charges.
    static let chargingOnly: Set<WidgetField> = [.chargePower, .timeToFull]

    /// Stand-ins for a charging-only field while the car is not charging: the first the car reports
    /// that the widget does not show already. Same list and rule as `STAND_IN_FIELDS` in
    /// `android/.../OVMSWidgetProvider.kt`.
    static let standIns: [WidgetField] = [
        .odometer, .batteryTemp, .range, .voltage12v,
        .ambientTemp, .cabinTemp, .lockState, .chargeLimit
    ]

    /// The value of each configured slot, with stand-ins for idle charging-only fields; nil where a
    /// slot has nothing to show.
    func resolveSlots(_ fields: [WidgetField], _ context: WidgetFieldContext) -> [WidgetFieldValue?] {
        var slots = fields.map { resolve($0, context) }
        var shown = Set(slots.compactMap { $0?.kind })
        for (index, field) in fields.enumerated()
        where slots[index] == nil && Self.chargingOnly.contains(field) {
            guard let standIn = Self.standIns.lazy
                .compactMap({ self.resolve($0, context) })
                .first(where: { !shown.contains($0.kind) }) else { continue }
            slots[index] = standIn
            shown.insert(standIn.kind)
        }
        return slots
    }

    private func temperature(_ celsius: Double?, kind: WidgetFieldKind, label: String,
                             symbol: String, _ context: WidgetFieldContext) -> WidgetFieldValue? {
        guard let celsius else { return nil }
        return WidgetFieldValue(
            kind: kind,
            value: UnitConverter.formatTemperature(celsius, useFahrenheit: context.useFahrenheit),
            label: label,
            symbol: symbol,
            tone: .warning
        )
    }
}

// MARK: - Field Views

/// A field as a row: icon, value over label. Medium and large widgets.
@available(iOS 16.0, *)
struct WidgetFieldRow: View {
    let field: WidgetFieldValue
    let palette: WidgetPalette
    var valueSize: CGFloat = 16
    var labelSize: CGFloat = 10

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: field.symbol)
                .font(.system(size: valueSize * 0.7))
                .foregroundColor(palette.iconColor(field.tone))
                .frame(width: valueSize * 0.9)

            VStack(alignment: .leading, spacing: 0) {
                Text(field.value)
                    .font(.system(size: valueSize, weight: .bold))
                    .foregroundColor(palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(field.label)
                    .font(.system(size: labelSize))
                    .foregroundColor(palette.secondaryText)
                    .lineLimit(1)
            }
        }
    }
}

/// A field as one compact line: icon and value. The small widget.
@available(iOS 16.0, *)
struct WidgetFieldInline: View {
    let field: WidgetFieldValue
    let palette: WidgetPalette
    var size: CGFloat = 10

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: field.symbol)
                .font(.system(size: size))
                .foregroundColor(palette.iconColor(field.tone))
            Text(field.value)
                .font(.system(size: size))
                .foregroundColor(palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}
