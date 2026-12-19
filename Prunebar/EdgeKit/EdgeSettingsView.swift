import SwiftUI

/// Maps a click or drag on the mini screen diagram to a placement. Pure, so it can be tested.
enum EdgeSpotPicker {
    static let cornerReach: CGFloat = 34
    static let edgeBand: CGFloat = 26
    static let notchHalfWidth: CGFloat = 46
    /// Edge positions are measured between these margins so the marker never sits on a corner spot.
    static let edgeMargin: CGFloat = 40

    static func placement(at p: CGPoint, in size: CGSize) -> EdgePlacement? {
        let l = p.x <= cornerReach, r = p.x >= size.width - cornerReach
        let t = p.y <= cornerReach, b = p.y >= size.height - cornerReach
        if t && l { return .topLeft }
        if t && r { return .topRight }
        if b && l { return .bottomLeft }
        if b && r { return .bottomRight }
        if p.y <= edgeBand, abs(p.x - size.width / 2) <= notchHalfWidth { return .notch }
        if p.x <= edgeBand { return .left(position: fraction(p.y, size.height)) }
        if p.x >= size.width - edgeBand { return .right(position: fraction(p.y, size.height)) }
        if p.y >= size.height - edgeBand { return .bottom(position: fraction(p.x, size.width)) }
        return nil
    }

    static func fraction(_ v: CGFloat, _ length: CGFloat) -> Double {
        let span = max(1, length - 2 * edgeMargin)
        return Double(min(1, max(0, (v - edgeMargin) / span)))
    }

    static func offset(_ position: Double, _ length: CGFloat) -> CGFloat {
        edgeMargin + CGFloat(position) * max(1, length - 2 * edgeMargin)
    }
}

/// The settings section: a mini screen to click a spot, size, display, full screen, on/off and warnings.
/// Drop it inside a grouped `Form`.
struct EdgeSettingsView: View {
    @Bindable var controller: EdgeController

    var body: some View {
        EdgeSettingsSection(configuration: $controller.configuration, warnings: controller.warnings,
                            displayNames: controller.displayNames, accent: controller.model.accent)
            .onAppear { controller.refreshSystem() }
    }
}

/// Plain-value version of the section (no controller), used by `EdgeSettingsView` and the snapshots.
struct EdgeSettingsSection: View {
    @Binding var configuration: EdgeConfiguration
    var warnings: [EdgeWarning]
    var displayNames: [String]
    var accent: Color

    var body: some View {
        Section {
            Toggle(EdgeL10n.t("edge.settings.enabled"), isOn: $configuration.enabled)

            VStack(alignment: .leading, spacing: 6) {
                EdgeSpotDiagram(placement: $configuration.placement, accent: accent)
                    .frame(height: 168)
                Text(EdgeL10n.t("edge.settings.spotHelp"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .disabled(!configuration.enabled)

            Picker(EdgeL10n.t("edge.settings.spot"), selection: spotBinding) {
                ForEach(Array(EdgePlacement.pickerSpots.enumerated()), id: \.offset) { _, spot in
                    Text(EdgeSettingsLabels.name(of: spot)).tag(spot.shapeKind)
                }
            }

            if let position = configuration.placement.position {
                LabeledContent(EdgeL10n.t("edge.settings.position")) {
                    Slider(value: Binding(get: { position }, set: { configuration.placement = configuration.placement.withPosition($0) }),
                           in: 0...1)
                        .frame(maxWidth: 220)
                        .accessibilityValue(Text("\(Int((position * 100).rounded()))%"))
                }
            }

            Picker(EdgeL10n.t("edge.settings.size"), selection: $configuration.size) {
                ForEach(EdgeSize.allCases, id: \.self) { size in
                    Text(EdgeSettingsLabels.short(size)).tag(size)
                        .accessibilityLabel(Text(EdgeSettingsLabels.name(of: size)))
                }
            }
            .pickerStyle(.segmented)

            Picker(EdgeL10n.t("edge.settings.display"), selection: $configuration.display) {
                Text(EdgeL10n.t("edge.display.menuBar")).tag(EdgeDisplayChoice.menuBar)
                Text(EdgeL10n.t("edge.display.pointer")).tag(EdgeDisplayChoice.pointer)
                ForEach(displayChoices, id: \.self) { name in
                    Text(isConnected(name) ? name : EdgeL10n.f("edge.display.missing", name)).tag(EdgeDisplayChoice.named(name))
                }
            }

            Toggle(EdgeL10n.t("edge.settings.fullScreen"), isOn: $configuration.hideInFullScreen)

            ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                Label {
                    Text(EdgeSettingsLabels.message(for: warning))
                        .font(.system(size: 11.5))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
        } header: {
            Text(EdgeL10n.t("edge.settings.title"))
        }
    }

    private var displayChoices: [String] {
        var names = displayNames
        if case .named(let n) = configuration.display, !names.contains(n) { names.append(n) }
        return names
    }

    private func isConnected(_ name: String) -> Bool { displayNames.contains(name) }

    /// Picker over spots: edges keep their current position when the same edge is re-picked.
    private var spotBinding: Binding<EdgeShapeKind> {
        Binding(get: { configuration.placement.shapeKind }, set: { kind in
            guard let spot = EdgePlacement.pickerSpots.first(where: { $0.shapeKind == kind }) else { return }
            if configuration.placement.shapeKind != kind { configuration.placement = spot }
        })
    }
}

/// The mini screen: click a spot, or drag along an edge.
struct EdgeSpotDiagram: View {
    @Binding var placement: EdgePlacement
    var accent: Color

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                // Menu bar strip.
                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 9)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 10, topTrailingRadius: 10))
                ForEach(Array(EdgePlacement.pickerSpots.enumerated()), id: \.offset) { _, spot in
                    marker(for: spot, in: size)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                guard let next = EdgeSpotPicker.placement(at: g.location, in: size) else { return }
                // Dragging along the current edge slides it; landing on another spot switches to it.
                if next != placement { placement = next }
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(EdgeL10n.t("edge.settings.spot")))
            .accessibilityValue(Text(EdgeSettingsLabels.name(of: placement)))
        }
    }

    @ViewBuilder
    private func marker(for spot: EdgePlacement, in size: CGSize) -> some View {
        let selected = placement.sameSpot(as: spot)
        let color = selected ? accent : Color.white.opacity(0.22)
        switch spot.shapeKind {
        case .notch:
            UnevenRoundedRectangle(bottomLeadingRadius: 7, bottomTrailingRadius: 7)
                .fill(color).frame(width: 52, height: 12)
                .position(x: size.width / 2, y: 6)
        case .corner(let c):
            let left = c == .topLeft || c == .bottomLeft, top = c == .topLeft || c == .topRight
            QuarterDisc(left: left, top: top).fill(color).frame(width: 30, height: 30)
                .position(x: left ? 15 : size.width - 15, y: top ? 15 : size.height - 15)
        case .drawer(let side):
            let position = selected ? (placement.position ?? 0.5) : 0.5
            switch side {
            case .left, .right:
                Capsule().fill(color).frame(width: 6, height: 38)
                    .position(x: side == .left ? 4 : size.width - 4, y: EdgeSpotPicker.offset(position, size.height))
            default:
                Capsule().fill(color).frame(width: 38, height: 6)
                    .position(x: EdgeSpotPicker.offset(position, size.width), y: size.height - 4)
            }
        }
    }
}

private struct QuarterDisc: Shape {
    var left: Bool
    var top: Bool

    func path(in rect: CGRect) -> Path {
        let cx = left ? rect.minX : rect.maxX, cy = top ? rect.minY : rect.maxY
        var p = Path()
        p.move(to: CGPoint(x: cx, y: cy))
        let start: Angle = left ? (top ? .degrees(0) : .degrees(270)) : (top ? .degrees(90) : .degrees(180))
        p.addArc(center: CGPoint(x: cx, y: cy), radius: rect.width, startAngle: start, endAngle: start + .degrees(90), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// Human-readable names for spots, sizes and warnings (all localized).
enum EdgeSettingsLabels {
    static func name(of placement: EdgePlacement) -> String {
        switch placement {
        case .notch: EdgeL10n.t("edge.spot.notch")
        case .topLeft: EdgeL10n.t("edge.spot.topLeft")
        case .topRight: EdgeL10n.t("edge.spot.topRight")
        case .bottomLeft: EdgeL10n.t("edge.spot.bottomLeft")
        case .bottomRight: EdgeL10n.t("edge.spot.bottomRight")
        case .left: EdgeL10n.t("edge.spot.left")
        case .right: EdgeL10n.t("edge.spot.right")
        case .bottom: EdgeL10n.t("edge.spot.bottom")
        }
    }

    static func short(_ size: EdgeSize) -> String {
        switch size {
        case .small: EdgeL10n.t("edge.size.s")
        case .medium: EdgeL10n.t("edge.size.m")
        case .large: EdgeL10n.t("edge.size.l")
        }
    }

    static func name(of size: EdgeSize) -> String {
        switch size {
        case .small: EdgeL10n.t("edge.size.small")
        case .medium: EdgeL10n.t("edge.size.medium")
        case .large: EdgeL10n.t("edge.size.large")
        }
    }

    static func side(_ s: EdgeSide) -> String { EdgeL10n.t("edge.side.\(s.rawValue)") }

    static func message(for warning: EdgeWarning) -> String {
        switch warning {
        case .hotCorner(let c): EdgeL10n.f("edge.warning.hotCorner", EdgeL10n.t("edge.spot.\(c.rawValue)"))
        case .dockAutohide(let s): EdgeL10n.f("edge.warning.dockAutohide", side(s))
        case .spotReserved: EdgeL10n.t("edge.warning.reserved")
        }
    }
}
