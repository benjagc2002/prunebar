import SwiftUI

/// What Prunebar shows inside the open edge shape, laid out per shape kind. Always on a dark surface.
struct PrunebarEdgeContent: View {
    let summary: EdgeSummary
    let kind: EdgeShapeKind
    let size: CGSize

    var body: some View {
        switch kind {
        case .notch:
            EdgeNotchContent(summary: summary, size: size)
        case .corner(let corner):
            EdgeCornerContent(summary: summary, corner: corner)
        case .drawer:
            EdgeDrawerContent(summary: summary, size: size)
        }
    }
}

private enum EdgeInk {
    static let primary = Color.white
    static let secondary = Color.white.opacity(0.66)
    static let tertiary = Color.white.opacity(0.46)
    static let hairline = Color.white.opacity(0.10)
    static let green = Color(hex: 0x2BE37A)
    static let red = Color(hex: 0xFF453A)
    static let palette = ThemePalette(resolved: .dark, increaseContrast: false)
}

private func t(_ key: String) -> String { NSLocalizedString(key, comment: "") }

private func freeText(_ summary: EdgeSummary) -> String? {
    summary.freeBytes.map { String(format: t("prunebar.edge.free"), ByteFormatter.format($0)) }
}

private func totalLine(_ summary: EdgeSummary) -> String {
    let count = summary.breakdown.totalCount
    return String(format: t(count == 1 ? "prunebar.edge.summaryOne" : "prunebar.edge.summary"),
                  ByteFormatter.format(summary.breakdown.totalBytes), count)
}

private struct EdgeHeader: View {
    let summary: EdgeSummary

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(t("prunebar.edge.title").uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(EdgeInk.secondary)
            Spacer(minLength: 6)
            if let free = freeText(summary) {
                Text(free)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(summary.needsAttention ? EdgeInk.red : EdgeInk.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}

/// Thin stacked bar: one capsule segment per safety class, width proportional to bytes.
private struct EdgeStackedBar: View {
    let breakdown: DiskBreakdown
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            let segments = breakdown.segments
            let gap: CGFloat = 2
            let usable = max(0, proxy.size.width - gap * CGFloat(max(0, segments.count - 1)))
            HStack(spacing: gap) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    Capsule()
                        .fill(EdgeInk.palette.accent(for: segment.safety))
                        .frame(width: max(3, usable * segment.fraction))
                }
                if segments.isEmpty {
                    Capsule().fill(EdgeInk.hairline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height)
    }
}

private struct EdgeCleanBadge: View {
    let summary: EdgeSummary
    var compact = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: compact ? 18 : 26, weight: .semibold))
                .foregroundStyle(EdgeInk.green)
            VStack(alignment: .leading, spacing: 1) {
                Text(t("prunebar.edge.clean"))
                    .font(.system(size: compact ? 13 : 17, weight: .semibold))
                    .foregroundStyle(EdgeInk.primary)
                Text(t("prunebar.edge.cleanDetail"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(EdgeInk.secondary)
                    .lineLimit(1)
            }
        }
    }
}

private struct EdgeNotchContent: View {
    let summary: EdgeSummary
    let size: CGSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            EdgeHeader(summary: summary)
            if summary.isClean {
                EdgeCleanBadge(summary: summary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(ByteFormatter.format(summary.safeBytes))
                        .font(.system(size: 36, weight: .semibold, design: .monospaced))
                        .tracking(-1.6)
                        .foregroundStyle(EdgeInk.green)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(t("prunebar.edge.safeLabel"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(EdgeInk.secondary)
                        .lineLimit(1)
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
            EdgeStackedBar(breakdown: summary.breakdown)
            if !summary.isClean {
                Text(totalLine(summary))
                    .font(.system(size: 10.5))
                    .foregroundStyle(EdgeInk.tertiary)
                    .lineLimit(1)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }
}

private struct EdgeCornerContent: View {
    let summary: EdgeSummary
    let corner: EdgeCorner

    private var onRight: Bool { corner == .topRight || corner == .bottomRight }
    private var onBottom: Bool { corner == .bottomLeft || corner == .bottomRight }

    var body: some View {
        VStack(alignment: onRight ? .trailing : .leading, spacing: 1) {
            Text(t("prunebar.edge.title").uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(EdgeInk.secondary)
            if summary.isClean {
                Text(t("prunebar.edge.clean"))
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(EdgeInk.green)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(summary.breakdown.isEmpty ? t("prunebar.edge.cleanDetail") : totalLine(summary))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(EdgeInk.secondary)
                    .lineLimit(1)
            } else {
                Text(ByteFormatter.format(summary.safeBytes))
                    .font(.system(size: 32, weight: .semibold, design: .monospaced))
                    .tracking(-1.5)
                    .foregroundStyle(EdgeInk.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("\(t("prunebar.edge.safeLabel")) · \(summary.safeCount)")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(EdgeInk.green)
                    .lineLimit(1)
            }
            if summary.needsAttention {
                Text(t("prunebar.edge.lowDisk"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(EdgeInk.red)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity,
               alignment: Alignment(horizontal: onRight ? .trailing : .leading, vertical: onBottom ? .bottom : .top))
    }
}

private struct EdgeDrawerContent: View {
    let summary: EdgeSummary
    let size: CGSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            EdgeHeader(summary: summary)
            if summary.breakdown.isEmpty || summary.isClean {
                EdgeCleanBadge(summary: summary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                DiskTreemapView(breakdown: summary.breakdown, palette: EdgeInk.palette,
                                height: max(70, size.height - 68))
                    .padding(-3)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            HStack(alignment: .center) {
                if !summary.breakdown.isEmpty {
                    Text(totalLine(summary))
                        .font(.system(size: 10.5))
                        .foregroundStyle(EdgeInk.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                if summary.safeCount > 0 {
                    Text(String(format: t("prunebar.edge.prune"), summary.safeCount))
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: EdgePruneButton.size.width, height: EdgePruneButton.size.height)
                        .background(Capsule(style: .continuous).fill(EdgeInk.green))
                }
            }
            .frame(height: EdgePruneButton.size.height)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }
}
