import XCTest
@testable import RainbowSwift

final class PositionsDecodeTests: XCTestCase {
  private func fixture() throws -> PositionsResponse {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PositionsResponse.json")
    return try JSONDecoder().decode(PositionsResponse.self, from: Data(contentsOf: url))
  }

  func testRecordedPositionsDecodeAndTransform() throws {
    let response = try fixture()
    XCTAssertEqual(response.result?.positions?.first?.chainId.value, 1)
    let transformed = PositionsTransform.transform(response)
    let position = try XCTUnwrap(transformed.positions.first)
    XCTAssertEqual(position.type, "1inch")
    XCTAssertEqual(position.totals.total.display, "$9.21")
    XCTAssertEqual(position.pools.count, 1)
    XCTAssertEqual(position.pools[0].underlying.map(\.asset.symbol), ["ETH", "1INCH"])
    XCTAssertEqual(position.pools[0].rangeStatus, "full_range")
    XCTAssertEqual(position.pools[0].allocation, [50, 50])
    XCTAssertEqual(position.stakes.count, 1)
    XCTAssertNil(position.stakes[0].apy)
    XCTAssertTrue(position.stakes[0].isLocked)
    XCTAssertEqual(position.stakes[0].unlockAt, "2025-06-18T12:15:23Z")
    XCTAssertEqual(transformed.totals.total.display, "$620.81")
  }

  func testEmptyProtobufResult() throws {
    let data = Data(#"{"result":{"stats":{"totals":{"overallTotal":"0"}}}}"#.utf8)
    let decoded = try JSONDecoder().decode(PositionsResponse.self, from: data)
    let result = PositionsTransform.transform(decoded)
    XCTAssertTrue(result.positions.isEmpty)
    XCTAssertEqual(result.totals.total.amount, "0")
  }

  func testFiltersUnsupportedAndTokenPreferredPositions() throws {
    func item(_ json: String) throws -> PositionPortfolioItem {
      try JSONDecoder().decode(PositionPortfolioItem.self, from: Data(json.utf8))
    }
    XCTAssertTrue(PositionsTransform.filtered(try item(#"{"name":"POSITION_NAME_PERPETUALS"}"#)))
    XCTAssertTrue(PositionsTransform.filtered(try item(#"{"detailTypes":["DETAIL_TYPE_UNSPECIFIED"]}"#)))
    XCTAssertTrue(PositionsTransform.filtered(try item(#"{"detail":{"description":"wstETH"}}"#)))
    XCTAssertFalse(PositionsTransform.filtered(try item(#"{"name":"POSITION_NAME_LENDING","detailTypes":["DETAIL_TYPE_LENDING"]}"#)))
  }
}
