import SwiftUI

/// The "freed" moment: a black island hanging from the top edge with a green ring that completes
/// and the amount of disk space that was reclaimed.
struct FreedIslandView: View {
    static let size = CGSize(width: 300, height: 150)

    let summary: FreedSummary
    /// When false the ring is drawn completed immediately (snapshots).
    var animated: Bool = true

    @State private var progress: Double = 0
    private let green = Color(hex: 0x2BE37A)

    var body: some View {
        let parts = ByteFormatter.parts(summary.bytes)

        ZStack(alignment: .top) {
            IslandShape().fill(Color.black)

            HStack(spacing: 14) {
                ZStack {
                    ProgressRing(
                        fraction: progress,
                        color: green,
                        track: Color(hex: 0x222222),
                        size: 64,
                        lineWidth: 6.5
                    )
                    .shadow(color: green.opacity(0.4 * progress), radius: 7)

                    CheckMark()
                        .trim(from: 0, to: max(0, (progress - 0.55) / 0.45))
                        .stroke(green, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 26, height: 20)
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text("Freed")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(green)

                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(parts.value)
                            .font(.system(size: 40, weight: .bold))
                            .tracking(-1.2)
                        Text(parts.unit)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.62))
                    }
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                    Text(summary.detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }
            .padding(.top, 36)
            .padding(.horizontal, 36)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.text), \(summary.detail)")
        .onAppear {
            if animated {
                withAnimation(.easeInOut(duration: 0.9).delay(0.3)) { progress = 1 }
            } else {
                progress = 1
            }
        }
    }
}

private struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.05))
        p.addLine(to: CGPoint(x: rect.width * 0.36, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
    }
}
