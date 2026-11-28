import XCTest
@testable import RainbowSwift

final class StakingTests: XCTestCase {
  func testPositionAndExitFee() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/StakingPosition.json")
    let response = try JSONDecoder().decode(RewardsResponse<StakingPosition>.self, from: Data(contentsOf: fixture))
    let values = response.result.amounts(exitFeeBps: 1000)
    XCTAssertEqual(values.balance, 1000)
    XCTAssertEqual(values.receive, 900)
    XCTAssertEqual(values.netReturn, -50)
  }

  @MainActor func testContractCallEncoding() throws {
    let amount = Data.bigEndianDecimal("1000000000000000000")
    let stake = try StakingStore.callData("stake(uint256)", words: [amount])
    XCTAssertEqual(stake.hexString, "a694fc3a" + String(repeating: "0", count: 48) + "0de0b6b3a7640000")
    XCTAssertEqual(try StakingStore.callData("unstakeAll()").hexString, "35322f37")
    XCTAssertEqual(try StakingStore.callData("exitFeeBps()").hexString, "57b17a52")
    XCTAssertThrowsError(try StakingStore.callData("stake(uint256)", words: [Data(repeating: 0, count: 33)]))
  }
}
