import SwiftUI

struct StatusPillView: View {
    let safety: SafetyClass
    let label: String
    let tooltip: String
    let palette: ThemePalette
    var showDot: Bool = true

    init(
        safety: SafetyClass,
        label: String? = nil,
        tooltip: String? = nil,
        palette: ThemePalette,
        showDot: Bool = true
    ) {
        self.safety = safety
        self.label = label ?? safety.label
        self.tooltip = tooltip ?? safety.detailedLabel
        self.palette = palette
        self.showDot = showDot
    }

    var body: some View {
        let style = palette.pillStyle(for: safety)

        HStack(spacing: 4.5) {
            if showDot {
                Circle()
                    .fill(style.text)
                    .frame(width: 5, height: 5)
            }

            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(style.text)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Capsule(style: .continuous)
                .fill(style.background)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(style.border, lineWidth: 0.75)
        )
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}
