import SwiftUI

/// Full-bleed disk map: one block per safety class, area proportional to bytes.
struct DiskTreemapView: View {
    let breakdown: DiskBreakdown
    let palette: ThemePalette
    var height: CGFloat = DiskTreemapView.height

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private struct Block: Identifiable {
        let safety: SafetyClass
        let bytes: Int64
        var id: SafetyClass { safety }
    }

    private var blocks: [Block] {
        DiskBreakdown.displayOrder
            .map { Block(safety: $0, bytes: breakdown.bytes(for: $0)) }
            .filter { $0.bytes > 0 }
    }

    static let height: CGFloat = 150
    private let gap: CGFloat = 3
    private let radius: CGFloat = 6

    var body: some View {
        let blocks = self.blocks
        Group {
            if blocks.isEmpty {
                emptyMap
            } else {
                GeometryReader { geo in
                    let frame = CGRect(origin: .zero, size: geo.size)
                    let rects = TreemapLayout.rects(for: blocks.map { Double($0.bytes) }, in: frame, gap: gap)
                    let largest = blocks.indices.max { blocks[$0].bytes < blocks[$1].bytes }
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                            let rect = rects[index]
                            blockView(block, size: rect.size, isLargest: index == largest)
                                .frame(width: rect.width, height: rect.height)
                                .offset(x: rect.minX, y: rect.minY)
                                .scaleEffect(appeared || reduceMotion ? 1 : 0.94)
                                .opacity(appeared || reduceMotion ? 1 : 0)
                        }
                    }
                    .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.12), value: blocks.map(\.bytes))
                    .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.12), value: appeared)
                }
            }
        }
        .frame(height: height)
        .padding(gap)
        .onAppear { appeared = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            blocks.map { "\($0.safety.shortLabel) \(ByteFormatter.format($0.bytes))" }.joined(separator: ", ")
        )
    }

    @ViewBuilder
    private func blockView(_ block: Block, size: CGSize, isLargest: Bool) -> some View {
        let accent = palette.accent(for: block.safety)
        let label = isLargest && block.safety == .safe ? "safe to free" : block.safety.shortLabel.lowercased()
        let valueSize: CGFloat = isLargest ? 30 : 15
        let showValue = size.width >= 54 && size.height >= 26
        let showLabel = size.width >= 70 && size.height >= (isLargest ? 56 : 44)

        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(palette.isLight ? 0.95 : 0.92), accent.opacity(palette.isLight ? 0.72 : 0.62)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(palette.isLight ? 0.35 : 0.18), lineWidth: 0.5)

            if showValue {
                VStack(alignment: .leading, spacing: 1) {
                    if showLabel {
                        Text(label)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.black.opacity(0.62))
                            .lineLimit(1)
                    }
                    Text(ByteFormatter.format(block.bytes))
                        .font(.system(size: valueSize, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.black.opacity(0.85))
                        .tracking(isLargest ? -0.8 : -0.2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(isLargest ? 12 : 8)
            }
        }
        .help("\(block.safety.detailedLabel) — \(ByteFormatter.format(block.bytes))")
    }

    private var emptyMap: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(palette.divider, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .overlay {
                VStack(spacing: 4) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(palette.tertiaryText)
                    Text("Nothing to map yet")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                }
            }
    }
}
