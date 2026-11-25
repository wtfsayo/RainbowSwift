import XCTest
@testable import RainbowSwift

final class RewardsDecodeTests: XCTestCase {
  private func fixture(_ name: String) throws -> Data {
    try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/\(name).json"))
  }

  func testBalanceResponse() throws {
    let response = try JSONDecoder().decode(RewardsResponse<RewardsBalance>.self, from: fixture("RewardsBalance"))
    XCTAssertEqual(response.result.claimableRnbw, "123456000000000000000")
    XCTAssertEqual(response.result.decimals, 18)
    XCTAssertEqual(response.result.tokenAmount, "123.4")
    XCTAssertTrue(response.result.hasClaimableRewards)
    XCTAssertFalse(response.result.hasPendingClaim)
  }

  func testEstimateResponse() throws {
    let response = try JSONDecoder().decode(RewardsResponse<RewardsEstimate>.self, from: fixture("RewardsEstimate"))
    XCTAssertTrue(response.result.eligible)
    XCTAssertEqual(response.result.rewardRnbw, "1200000000000000000")
    XCTAssertEqual(response.result.rewardsValueInCurrency, "0.25")
  }

  func testMissingRequiredBalanceFieldFails() {
    let data = Data("{\"result\":{\"claimableRnbw\":\"0\"}}".utf8)
    XCTAssertThrowsError(try JSONDecoder().decode(RewardsResponse<RewardsBalance>.self, from: data))
  }
}
