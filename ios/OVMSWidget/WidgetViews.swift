//
//  WidgetViews.swift
//  OVMSWidget
//
//  One view per widget size, and the widget that offers them. Values come from `WidgetData.resolve`,
//  colours from `WidgetPalette`.
//

import SwiftUI
import WidgetKit
import Foundation

// MARK: - Entry Helpers

@available(iOS 16.0, *)
extension OVMSWidgetEntry {
    func palette(colorScheme: ColorScheme, renderingMode: WidgetRenderingMode) -> WidgetPalette {
        WidgetPalette.resolve(
            configuration: configuration,
            appTheme: appTheme,
            vehicleColorHex: vehicleColorHex,
            colorScheme: colorScheme,
            renderingMode: renderingMode
        )
    }

    /// Where a tap on this widget leads.
    var tapURL: URL? {
        vehicleURL(widgetData?.vehicleId ?? configuration.vehicle?.id, open: configuration.tap)
    }

    /// Fields 2 and 3 with something to show; the small widget's bottom row.
    var secondaryFields: [WidgetFieldValue] {
        slotFields.dropFirst().compactMap { $0 }
    }
}

// MARK: - SOC Display

/// The SOC style after `auto` is resolved for a size.
enum ResolvedSocStyle {
    case arc, ring, bar, number
}

@available(iOS 16.0, *)
extension WidgetSocStyle {
    func resolved(auto: ResolvedSocStyle) -> ResolvedSocStyle {
        switch self {
        case .auto: return auto
        case .arc: return .arc
        case .ring: return .ring
        case .bar: return .bar
        case .number: return .number
        }
    }
}

/// The state of charge as an arc, a ring, a bar under the number, or the number alone. `center` is
/// the number and whatever goes with it.
struct SocGauge<Center: View>: View {
    let style: ResolvedSocStyle
    let soc: Double
    let color: Color
    let track: Color
    let diameter: CGFloat
    let lineWidth: CGFloat
    let center: Center

    init(style: ResolvedSocStyle, soc: Double, color: Color, track: Color,
         diameter: CGFloat, lineWidth: CGFloat, @ViewBuilder center: () -> Center) {
        self.style = style
        self.soc = soc
        self.color = color
        self.track = track
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.center = center()
    }

    private var fraction: CGFloat {
        guard soc.isFinite else { return 0 }
        return CGFloat(min(max(soc, 0), 100) / 100)
    }

    /// 240° of a full turn, from 8 o'clock over the top to 4 o'clock.
    private static var arcSpan: CGFloat { 240.0 / 360.0 }

    var body: some View {
        switch style {
        case .arc:
            ZStack {
                // Starts at 150° (8 o'clock).
                Circle()
                    .trim(from: 0.0, to: Self.arcSpan)
                    .stroke(track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(150))
                Circle()
                    .trim(from: 0.0, to: fraction * Self.arcSpan)
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(150))
                center
            }
            .frame(width: diameter, height: diameter)
        case .ring:
            ZStack {
                Circle()
                    .stroke(track, lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                center
            }
            .frame(width: diameter, height: diameter)
        case .bar:
            VStack(spacing: 6) {
                center
                ZStack(alignment: .leading) {
                    Capsule().fill(track)
                    Capsule().fill(color).frame(width: diameter * fraction)
                }
                .frame(width: diameter, height: max(lineWidth * 0.6, 4))
            }
        case .number:
            center
        }
    }
}

// MARK: - Small

@available(iOS 16.0, *)
struct OVMSWidgetSmallView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme
    let entry: OVMSWidgetEntry

    var body: some View {
        let palette = entry.palette(colorScheme: colorScheme, renderingMode: renderingMode)

        if let data = entry.widgetData {
            VStack(spacing: 0) {
                // Header Row: Vehicle ID (left) and Charging Status (right)
                HStack {
                    Text(data.vehicleId)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(palette.secondaryText)
                        .lineLimit(1)

                    Spacer()

                    if data.isCharging {
                        HStack(spacing: 2) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 8))
                            Text("Charging")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundColor(palette.chargingColor)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)

                // The bottom row sits in the open foot of the 240° arc. A full ring has none, and its
                // stroke reaches half a line width past its frame, so the ring is drawn smaller and the
                // row moves down.
                let gaugeStyle = entry.configuration.socStyle.resolved(auto: .arc)
                let isRing = gaugeStyle == .ring
                SocGauge(
                    style: gaugeStyle,
                    soc: data.soc,
                    color: palette.socColor(data.soc, isCharging: data.isCharging),
                    track: palette.gaugeTrack,
                    diameter: isRing ? 98 : 110,
                    lineWidth: isRing ? 10 : 12
                ) {
                    VStack(spacing: 2) {
                        Text("\(safeIntConvert(data.soc))%")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(palette.primaryText)

                        if let field = entry.primaryField {
                            WidgetFieldInline(field: field, palette: palette, size: 12)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                .padding(.top, 4)

                let bottom = entry.secondaryFields
                if !bottom.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(bottom.enumerated()), id: \.offset) { _, field in
                            WidgetFieldInline(field: field, palette: palette)
                        }
                    }
                    .padding(.top, isRing ? 8 : 2)
                }

                Spacer()
            }
            .padding(.bottom, 6)
            .padding(.horizontal, 4)
            .containerBackground(for: .widget) { palette.background }
            .widgetURL(entry.tapURL)
        } else {
            OVMSNoDataView(entry: entry)
        }
    }
}

// MARK: - Medium

@available(iOS 16.0, *)
struct OVMSWidgetMediumView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme
    let entry: OVMSWidgetEntry

    var body: some View {
        let palette = entry.palette(colorScheme: colorScheme, renderingMode: renderingMode)

        if let data = entry.widgetData {
            HStack(spacing: 8) {
                SocGauge(
                    style: entry.configuration.socStyle.resolved(auto: .ring),
                    soc: data.soc,
                    color: palette.socColor(data.soc, isCharging: data.isCharging),
                    track: palette.gaugeTrack,
                    diameter: 80,
                    lineWidth: 10
                ) {
                    VStack(spacing: 0) {
                        Text("\(safeIntConvert(data.soc))%")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(palette.primaryText)

                        if data.isCharging {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 10))
                                .foregroundColor(palette.chargingColor)
                        }
                    }
                }
                .frame(width: 80)
                .padding(.leading, 8)

                // Right: the configured fields, laid out as on Android
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(entry.resolvedFields.enumerated()), id: \.offset) { _, field in
                        WidgetFieldRow(field: field, palette: palette)
                    }

                    Spacer()

                    // Last Update
                    Text(lastUpdateText(timestamp: data.shownTime))
                        .font(.system(size: 8))
                        .foregroundColor(palette.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .padding(.trailing, 8)
            }
            .padding(8)
            .containerBackground(for: .widget) { palette.background }
            .widgetURL(entry.tapURL)
        } else {
            OVMSNoDataView(entry: entry)
        }
    }
}

// MARK: - Large

@available(iOS 16.0, *)
struct OVMSWidgetLargeView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme
    let entry: OVMSWidgetEntry

    /// Every drawable value, in the order the grid lists them.
    private static let gridCandidates: [WidgetField] = [
        .range, .timeToFull, .batteryTemp, .chargePower, .odometer,
        .voltage12v, .cabinTemp, .ambientTemp, .lockState, .chargeLimit
    ]

    /// Three rows of two fit the smallest phone that offers the large widget.
    private static let maxGridItems = 6

    /// What the car reports beyond the configured fields, by resolved kind: `range_auto` hides either
    /// range or time to full from the grid.
    private func gridFields(_ data: WidgetData, shown: [WidgetFieldValue]) -> [WidgetFieldValue] {
        let shownKinds = Set(shown.map(\.kind))
        let extras = Self.gridCandidates
            .compactMap { data.resolve($0, entry.fieldContext) }
            .filter { !shownKinds.contains($0.kind) }
        return Array(extras.prefix(Self.maxGridItems))
    }

    var body: some View {
        let palette = entry.palette(colorScheme: colorScheme, renderingMode: renderingMode)

        if let data = entry.widgetData {
            let shown = entry.resolvedFields
            let extras = gridFields(data, shown: shown)
            let rows = stride(from: 0, to: extras.count, by: 2).map { Array(extras[$0..<min($0 + 2, extras.count)]) }

            VStack(alignment: .leading, spacing: 10) {
                // Header: vehicle, charging badge, last update
                HStack(spacing: 6) {
                    Text(entry.vehicleName ?? data.vehicleId)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(palette.primaryText)
                        .lineLimit(1)

                    if data.isCharging {
                        HStack(spacing: 2) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 9))
                            Text("Charging")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(palette.chargingColor)
                    }

                    Spacer()

                    Text(lastUpdateText(timestamp: data.shownTime))
                        .font(.system(size: 10))
                        .foregroundColor(palette.secondaryText)
                }

                // Gauge and the three configured fields
                HStack(spacing: 16) {
                    SocGauge(
                        style: entry.configuration.socStyle.resolved(auto: .ring),
                        soc: data.soc,
                        color: palette.socColor(data.soc, isCharging: data.isCharging),
                        track: palette.gaugeTrack,
                        diameter: 120,
                        lineWidth: 12
                    ) {
                        VStack(spacing: 0) {
                            Text("\(safeIntConvert(data.soc))%")
                                .font(.system(size: 32, weight: .bold))
                                .foregroundColor(palette.primaryText)

                            if data.isCharging {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 12))
                                    .foregroundColor(palette.chargingColor)
                            }
                        }
                    }
                    .frame(width: 120)

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(shown.enumerated()), id: \.offset) { _, field in
                            WidgetFieldRow(field: field, palette: palette, valueSize: 20, labelSize: 11)
                        }
                    }

                    Spacer(minLength: 0)
                }

                // Everything else the car reports
                if !rows.isEmpty {
                    Rectangle()
                        .fill(palette.tertiaryText.opacity(0.3))
                        .frame(height: 1)

                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                            GridRow {
                                ForEach(Array(row.enumerated()), id: \.offset) { _, field in
                                    WidgetFieldRow(field: field, palette: palette, valueSize: 15, labelSize: 10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(4)
            .containerBackground(for: .widget) { palette.background }
            .widgetURL(entry.tapURL)
        } else {
            OVMSNoDataView(entry: entry)
        }
    }
}

// MARK: - Lock Screen / Accessory Views

@available(iOS 16.0, *)
struct OVMSWidgetCircularView: View {
    let entry: OVMSWidgetEntry

    var body: some View {
        // Accessory widgets always render vibrant: use the system's tint, not the theme's colours.
        if let data = entry.widgetData {
            Gauge(value: min(max(data.soc, 0), 100), in: 0...100) {
                Image(systemName: data.isCharging ? "bolt.fill" : "bolt.car")
            } currentValueLabel: {
                Text("\(safeIntConvert(data.soc))")
            }
            .gaugeStyle(.accessoryCircular)
            .containerBackground(for: .widget) { Color.clear }
            .widgetURL(entry.tapURL)
        } else {
            Image(systemName: "bolt.car")
                .containerBackground(for: .widget) { Color.clear }
        }
    }
}

@available(iOS 16.0, *)
struct OVMSWidgetRectangularView: View {
    let entry: OVMSWidgetEntry

    var body: some View {
        if let data = entry.widgetData {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 3) {
                    if data.isCharging {
                        Image(systemName: "bolt.fill").font(.system(size: 11))
                    }
                    Text(data.vehicleId)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                Text("\(safeIntConvert(data.soc))%")
                    .font(.system(size: 22, weight: .bold))
                if let field = entry.primaryField {
                    Text(verbatim: "\(field.value) \(field.label)")
                        .font(.system(size: 11))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color.clear }
            .widgetURL(entry.tapURL)
        } else {
            Text("No Data")
                .containerBackground(for: .widget) { Color.clear }
        }
    }
}

/// One line above the clock: symbol, SOC and the first field.
@available(iOS 16.0, *)
struct OVMSWidgetInlineView: View {
    let entry: OVMSWidgetEntry

    var body: some View {
        if let data = entry.widgetData {
            let soc = "\(safeIntConvert(data.soc)) %"
            let text = entry.primaryField.map { "\(soc) · \($0.value)" } ?? soc
            Label {
                Text(verbatim: text)
            } icon: {
                Image(systemName: data.isCharging ? "bolt.fill" : "bolt.car")
            }
            .containerBackground(for: .widget) { Color.clear }
            .widgetURL(entry.tapURL)
        } else {
            Label {
                Text("No Data")
            } icon: {
                Image(systemName: "bolt.car")
            }
            .containerBackground(for: .widget) { Color.clear }
        }
    }
}

// MARK: - No Data View

@available(iOS 16.0, *)
struct OVMSNoDataView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme
    /// Carries the configured vehicle, so a tap still opens the right car and screen.
    let entry: OVMSWidgetEntry

    var body: some View {
        let palette = entry.palette(colorScheme: colorScheme, renderingMode: renderingMode)

        VStack(spacing: 8) {
            Image(systemName: "car.fill")
                .font(.system(size: 40))
                .foregroundColor(palette.secondaryText)

            Text("No Data")
                .font(.caption)
                .foregroundColor(palette.secondaryText)

            Text("Open app to connect")
                .font(.caption2)
                .foregroundColor(palette.tertiaryText)
        }
        .containerBackground(for: .widget) { palette.background }
        .widgetURL(vehicleURL(entry.configuration.vehicle?.id, open: entry.configuration.tap))
    }
}

// MARK: - Widget Configuration

@available(iOS 16.0, *)
struct OVMSWidget: Widget {
    let kind: String = "OVMSWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ConfigurationAppIntent.self, provider: OVMSWidgetProvider()) { entry in
            OVMSWidgetEntryView(entry: entry)
        }
        .configurationDisplayName(Text("OVMS Status"))
        .description(Text("View your vehicle's battery status, range, and charging information."))
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}

@available(iOS 16.0, *)
struct OVMSWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: OVMSWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            OVMSWidgetSmallView(entry: entry)
        case .systemLarge:
            OVMSWidgetLargeView(entry: entry)
        case .accessoryCircular:
            OVMSWidgetCircularView(entry: entry)
        case .accessoryRectangular:
            OVMSWidgetRectangularView(entry: entry)
        case .accessoryInline:
            OVMSWidgetInlineView(entry: entry)
        default:
            OVMSWidgetMediumView(entry: entry)
        }
    }
}

// MARK: - Preview
@available(iOS 16.0, *)
struct OVMSWidget_Previews: PreviewProvider {
    static func entry(_ configuration: ConfigurationAppIntent = ConfigurationAppIntent()) -> OVMSWidgetEntry {
        OVMSWidgetEntry(
            date: Date(),
            widgetData: WidgetData.placeholder,
            configuration: configuration,
            useImperial: false,
            useFahrenheit: false,
            appTheme: .none,
            vehicleColorHex: nil,
            vehicleName: "Demo"
        )
    }

    static var lightBarConfiguration: ConfigurationAppIntent {
        let configuration = ConfigurationAppIntent()
        configuration.theme = .light
        configuration.accent = .blue
        configuration.socStyle = .bar
        configuration.field2 = .lockState
        configuration.field3 = .voltage12v
        return configuration
    }

    static var previews: some View {
        Group {
            OVMSWidgetSmallView(entry: entry())
                .previewContext(WidgetPreviewContext(family: .systemSmall))
                .previewDisplayName("Small")

            OVMSWidgetSmallView(entry: entry(lightBarConfiguration))
                .previewContext(WidgetPreviewContext(family: .systemSmall))
                .previewDisplayName("Small, light, bar")

            OVMSWidgetMediumView(entry: entry())
                .previewContext(WidgetPreviewContext(family: .systemMedium))
                .previewDisplayName("Medium")

            OVMSWidgetLargeView(entry: entry())
                .previewContext(WidgetPreviewContext(family: .systemLarge))
                .previewDisplayName("Large")

            OVMSWidgetCircularView(entry: entry())
                .previewContext(WidgetPreviewContext(family: .accessoryCircular))
                .previewDisplayName("Circular")

            OVMSWidgetRectangularView(entry: entry())
                .previewContext(WidgetPreviewContext(family: .accessoryRectangular))
                .previewDisplayName("Rectangular")

            OVMSWidgetInlineView(entry: entry())
                .previewContext(WidgetPreviewContext(family: .accessoryInline))
                .previewDisplayName("Inline")
        }
    }
}
