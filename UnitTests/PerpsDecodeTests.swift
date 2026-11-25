import XCTest
@testable import RainbowSwift

final class PerpsDecodeTests: XCTestCase {
  private func fixture(_ name: String) throws -> Data {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Perps\(name).json")
    return try Data(contentsOf: url)
  }

  func testMarketSnapshot() throws {
    let snapshot = try JSONDecoder().decode(PerpsMarketSnapshot.self, from: fixture("Markets"))
    XCTAssertEqual(snapshot.meta.universe.map(\.name), ["BTC", "ETH"])
    XCTAssertEqual(snapshot.meta.collateralToken, 0)
    XCTAssertEqual(snapshot.contexts[0].midPx, "59916.5")
    XCTAssertEqual(snapshot.contexts[1].funding, "0.0000125")
  }

  func testClearinghouse() throws {
    let account = try JSONDecoder().decode(PerpsClearinghouse.self, from: fixture("Account"))
    XCTAssertEqual(account.marginSummary.accountValue, "2.0")
    XCTAssertEqual(account.withdrawable, "2.0")
    XCTAssertTrue(account.assetPositions.isEmpty)
  }

  func testTokenMetadata() throws {
    let tokens = try JSONDecoder().decode(PerpsTokensResponse.self, from: fixture("Tokens"))
    XCTAssertEqual(tokens.result["btc:1337"]?.colors.fallbackColor, "#F8C888")
    XCTAssertEqual(tokens.result["btc:1337"]?.symbol, "BTC")
  }

  func testCandles() throws {
    let candles = try JSONDecoder().decode([PerpsCandle].self, from: fixture("Candles"))
    XCTAssertEqual(candles.count, 2)
    XCTAssertEqual(candles[0].c, "60090.0")
    XCTAssertEqual(candles[1].i, "1h")
  }

  func testSpotBalances() throws {
    let spot = try JSONDecoder().decode(PerpsSpotState.self, from: fixture("Spot"))
    XCTAssertEqual(spot.balances.first?.coin, "USDC")
    XCTAssertEqual(spot.balances.first?.total, "7.67147473")
  }

  func testPortfolio() throws {
    let periods = try JSONDecoder().decode([PerpsPortfolioPeriod].self, from: fixture("Portfolio"))
    XCTAssertEqual(periods.first?.period, "day")
    XCTAssertEqual(periods.first?.history.pnlHistory.last?.value, "0.00409")
  }

  func testRejectsMismatchedSnapshot() throws {
    let data = Data("[{\"universe\":[]},[{}]]".utf8)
    XCTAssertThrowsError(try JSONDecoder().decode(PerpsMarketSnapshot.self, from: data))
  }
}
