import XCTest

final class ByteFormatterTests: XCTestCase {
    func testFormatsAcrossUnits() {
        XCTAssertEqual(ByteFormatter.format(-100), "0 B")
        XCTAssertEqual(ByteFormatter.format(0), "0 B")
        XCTAssertEqual(ByteFormatter.format(512), "512 B")
        XCTAssertEqual(ByteFormatter.format(1_500), "1.5 KB")
        XCTAssertEqual(ByteFormatter.format(48_200), "48 KB")
        XCTAssertEqual(ByteFormatter.format(4_500_000), "4.5 MB")
        XCTAssertEqual(ByteFormatter.format(587_000_000), "587 MB")
        XCTAssertEqual(ByteFormatter.format(1_100_000_000), "1.1 GB")
        XCTAssertEqual(ByteFormatter.format(1_600_000_000), "1.6 GB")
        XCTAssertEqual(ByteFormatter.format(11_800_000_000), "11.8 GB")
        XCTAssertEqual(ByteFormatter.format(1_250_000_000_000), "1.3 TB")
    }
}
