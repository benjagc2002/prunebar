import XCTest

final class TreemapLayoutTests: XCTestCase {
    private let frame = CGRect(x: 0, y: 0, width: 400, height: 150)

    func testAreasAreProportionalToSizes() {
        let sizes: [Double] = [30, 100, 10, 60]
        let rects = TreemapLayout.rects(for: sizes, in: frame)
        let total = sizes.reduce(0, +)
        let frameArea = Double(frame.width * frame.height)
        for (size, rect) in zip(sizes, rects) {
            XCTAssertEqual(Double(rect.width * rect.height), frameArea * size / total, accuracy: 0.01)
        }
        XCTAssertEqual(rects.reduce(0.0) { $0 + Double($1.width * $1.height) }, frameArea, accuracy: 0.01)
    }

    func testLargestTakesFullHeightLeftColumn() {
        let rects = TreemapLayout.rects(for: [10, 80, 10], in: frame)
        XCTAssertEqual(rects[1].minX, 0, accuracy: 1e-9)
        XCTAssertEqual(rects[1].height, frame.height, accuracy: 1e-9)
        XCTAssertEqual(rects[0].minX, rects[1].maxX, accuracy: 1e-9)
        XCTAssertEqual(rects[2].minX, rects[1].maxX, accuracy: 1e-9)
    }

    func testZeroSizesGetZeroRectAndSingleItemFillsFrame() {
        let rects = TreemapLayout.rects(for: [0, 5, 0], in: frame)
        XCTAssertEqual(rects[0], .zero)
        XCTAssertEqual(rects[2], .zero)
        XCTAssertEqual(rects[1], frame)
        XCTAssertEqual(TreemapLayout.rects(for: [], in: frame), [])
        XCTAssertEqual(TreemapLayout.rects(for: [0, 0], in: frame), [.zero, .zero])
    }

    func testRectsStayInsideFrameAndDoNotOverlapWithGap() {
        let rects = TreemapLayout.rects(for: [50, 20, 20, 10], in: frame, gap: 3)
        for rect in rects {
            XCTAssertTrue(frame.contains(rect))
        }
        for i in rects.indices {
            for j in rects.indices where j > i {
                XCTAssertTrue(rects[i].intersection(rects[j]).isNull || rects[i].intersection(rects[j]).isEmpty)
            }
        }
        // Outer edge stays flush, inner edges are separated by the full gap.
        XCTAssertEqual(rects[0].minX, 0, accuracy: 1e-9)
        let others = rects.dropFirst().map(\.minX).min() ?? 0
        XCTAssertEqual(others - rects[0].maxX, 3, accuracy: 1e-6)
    }
}
