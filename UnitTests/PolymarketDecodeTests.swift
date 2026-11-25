import XCTest
@testable import RainbowSwift

final class PolymarketDecodeTests: XCTestCase {
  func testGammaEventDecodes() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/PolymarketEvent.json")
    let event = try JSONDecoder().decode(PolymarketEvent.self, from: Data(contentsOf: url))
    XCTAssertEqual(event.id, "2890")
    XCTAssertEqual(event.markets?.first?.id, "239826")
    XCTAssertEqual(event.markets?.first?.outcomeNames, ["Yes", "No"])
    XCTAssertEqual(event.markets?.first?.prices.count, 2)
  }
}
