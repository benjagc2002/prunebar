import Foundation

/// One arc of the hero ring. `start` and `end` are fractions of a full turn (0...1), clockwise from 12 o'clock.
struct RingSegment: Equatable, Sendable {
    let safety: SafetyClass
    let start: Double
    let end: Double

    var fraction: Double { end - start }
}

/// Disk space used by worktrees, split by safety class. Pure value type so the ring math,
/// headline text and grouping are unit-testable without any UI.
struct DiskBreakdown: Equatable, Sendable {
    /// Clockwise order of the ring and of the grouped list: safe first.
    static let displayOrder: [SafetyClass] = [.safe, .review, .unpushed, .dirtyLocked]

    private let bytesByClass: [SafetyClass: Int64]
    private let countsByClass: [SafetyClass: Int]

    init(items: [WorktreeItem]) {
        var bytes: [SafetyClass: Int64] = [:]
        var counts: [SafetyClass: Int] = [:]
        for item in items {
            bytes[item.safety, default: 0] += max(0, item.sizeBytes)
            counts[item.safety, default: 0] += 1
        }
        self.bytesByClass = bytes
        self.countsByClass = counts
    }

    func bytes(for safety: SafetyClass) -> Int64 { bytesByClass[safety] ?? 0 }
    func count(for safety: SafetyClass) -> Int { countsByClass[safety] ?? 0 }

    var totalBytes: Int64 { bytesByClass.values.reduce(0, +) }
    var totalCount: Int { countsByClass.values.reduce(0, +) }
    var safeBytes: Int64 { bytes(for: .safe) }
    var safeCount: Int { count(for: .safe) }
    var isEmpty: Bool { totalCount == 0 }

    // MARK: Ring math

    /// Share of total worktree bytes per class, in `displayOrder`. Sums to 1, or is all zeros when there is nothing to show.
    var fractions: [Double] {
        let total = Double(totalBytes)
        guard total > 0 else { return Self.displayOrder.map { _ in 0 } }
        return Self.displayOrder.map { Double(bytes(for: $0)) / total }
    }

    func fraction(for safety: SafetyClass) -> Double {
        guard let index = Self.displayOrder.firstIndex(of: safety) else { return 0 }
        return fractions[index]
    }

    /// Non-empty arcs laid end to end around the ring.
    var segments: [RingSegment] {
        var cursor = 0.0
        var result: [RingSegment] = []
        for (safety, fraction) in zip(Self.displayOrder, fractions) where fraction > 0 {
            let end = min(1, cursor + fraction)
            result.append(RingSegment(safety: safety, start: cursor, end: end))
            cursor = end
        }
        return result
    }

    /// Fraction of worktree disk usage that is safe to free (drives the menu bar ring).
    var safeFraction: Double { fraction(for: .safe) }

    // MARK: Text

    /// Number and unit shown in the center of the ring.
    var centerParts: (value: String, unit: String) { ByteFormatter.parts(totalBytes) }

    var worktreeCountLabel: String {
        "\(totalCount) \(totalCount == 1 ? "worktree" : "worktrees")"
    }

    /// Big number of the headline, e.g. `3.3 GB`. Nil when there is nothing safe to free.
    var headlineValue: String? {
        safeBytes > 0 ? ByteFormatter.format(safeBytes) : nil
    }

    var headlineSuffix: String {
        if isEmpty { return "No worktrees found" }
        return safeBytes > 0 ? "safe to free" : "Nothing safe to free"
    }

    /// `3.3 GB safe to free`, `Nothing safe to free` or `No worktrees found`.
    var headline: String {
        if let value = headlineValue { return "\(value) \(headlineSuffix)" }
        return headlineSuffix
    }

    /// `Prune 3 safe`, or nil when there is nothing safe to prune.
    var pruneButtonTitle: String? {
        safeCount > 0 ? "Prune \(safeCount) safe" : nil
    }

    // MARK: Grouping

    /// Worktrees grouped by class in `displayOrder` (safe first), largest first inside each group. Empty classes are omitted.
    static func grouped(_ items: [WorktreeItem]) -> [(safety: SafetyClass, items: [WorktreeItem])] {
        displayOrder.compactMap { safety in
            let members = items
                .filter { $0.safety == safety }
                .sorted { ($0.sizeBytes, $1.displayName) > ($1.sizeBytes, $0.displayName) }
            return members.isEmpty ? nil : (safety, members)
        }
    }
}

/// What a successful prune reports to the "freed" island.
struct FreedSummary: Equatable, Sendable {
    let bytes: Int64
    let worktreeCount: Int

    /// `Freed 3.3 GB`
    var text: String { "Freed \(ByteFormatter.format(bytes))" }

    /// `3 worktrees pruned`
    var detail: String { "\(worktreeCount) \(worktreeCount == 1 ? "worktree" : "worktrees") pruned" }
}
