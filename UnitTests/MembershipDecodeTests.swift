import XCTest
@testable import RainbowSwift

final class MembershipDecodeTests: XCTestCase {
  private struct Response: Decodable { let result: StakingPosition }

  func testPositionFixture() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/MembershipPosition.json")
    let position = try JSONDecoder().decode(Response.self, from: Data(contentsOf: url)).result
    XCTAssertEqual(position.allTiers?.count, 2)
    XCTAssertEqual(position.tier?.cashbackBps, 1000)
    XCTAssertEqual(AmountFormatting.decimalAmount(raw: position.stakedRnbw, decimals: position.decimals), 2500)
    XCTAssertEqual(position.pnl?.exchangeRateGain, "2000000000000000000")
  }

  // Rainbow's published fallback tiers: src/features/rnbw-membership/constants.ts.
  func testFallbackTierThresholds() {
    XCTAssertEqual(MembershipTier.fallback.map(\.cashbackBps), [1000, 2500, 5000, 7500, 10000])
    XCTAssertEqual(MembershipTier.fallback.last?.minStakeAmount, "20000000000000000000000")
  }
}
