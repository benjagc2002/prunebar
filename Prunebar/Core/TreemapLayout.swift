import CoreGraphics
import Foundation

/// Slice-and-dice treemap: the largest item takes one full-height column on the left,
/// the rest are laid out recursively in the remaining area, alternating the split axis.
/// Pure geometry so it is unit-testable without any UI.
enum TreemapLayout {
    /// Returns one rect per input size, in input order. Zero or negative sizes get `.zero`.
    /// Areas are proportional to sizes when `gap == 0`. With a gap, every edge that touches
    /// another block is pulled in by `gap / 2` (edges on the outer frame stay flush).
    static func rects(for sizes: [Double], in frame: CGRect, gap: CGFloat = 0) -> [CGRect] {
        var result = [CGRect](repeating: .zero, count: sizes.count)
        let order = sizes.indices
            .filter { sizes[$0] > 0 }
            .sorted { (sizes[$0], $1) > (sizes[$1], $0) }
        guard !order.isEmpty, frame.width > 0, frame.height > 0 else { return result }

        place(order[...], sizes: sizes, in: frame, horizontal: frame.width >= frame.height, into: &result)

        guard gap > 0 else { return result }
        for index in order {
            result[index] = inset(result[index], within: frame, by: gap / 2)
        }
        return result
    }

    private static func place(
        _ order: ArraySlice<Int>,
        sizes: [Double],
        in rect: CGRect,
        horizontal: Bool,
        into result: inout [CGRect]
    ) {
        guard let first = order.first else { return }
        guard order.count > 1 else {
            result[first] = rect
            return
        }
        let total = order.reduce(0.0) { $0 + sizes[$1] }
        let share = CGFloat(sizes[first] / total)
        let head: CGRect
        let rest: CGRect
        if horizontal {
            let w = rect.width * share
            head = CGRect(x: rect.minX, y: rect.minY, width: w, height: rect.height)
            rest = CGRect(x: rect.minX + w, y: rect.minY, width: rect.width - w, height: rect.height)
        } else {
            let h = rect.height * share
            head = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: h)
            rest = CGRect(x: rect.minX, y: rect.minY + h, width: rect.width, height: rect.height - h)
        }
        result[first] = head
        place(order.dropFirst(), sizes: sizes, in: rest, horizontal: !horizontal, into: &result)
    }

    private static func inset(_ rect: CGRect, within frame: CGRect, by amount: CGFloat) -> CGRect {
        let eps: CGFloat = 0.001
        let left = rect.minX > frame.minX + eps ? amount : 0
        let right = rect.maxX < frame.maxX - eps ? amount : 0
        let top = rect.minY > frame.minY + eps ? amount : 0
        let bottom = rect.maxY < frame.maxY - eps ? amount : 0
        return CGRect(
            x: rect.minX + left,
            y: rect.minY + top,
            width: max(0, rect.width - left - right),
            height: max(0, rect.height - top - bottom)
        )
    }
}
