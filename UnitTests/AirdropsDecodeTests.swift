import XCTest
@testable import RainbowSwift

final class AirdropsDecodeTests: XCTestCase {
  func testAirdropsResponse() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/AirdropsResponse.json")
    let response = try JSONDecoder().decode(AirdropsResponse.self, from: Data(contentsOf: url))
    XCTAssertEqual(response.metadata.status, "ok")
    XCTAssertEqual(response.pagination.currentPage, 1)
    XCTAssertEqual(response.pagination.next, 2)
    XCTAssertEqual(response.pagination.totalElements, 13)
    let airdrop = try XCTUnwrap(response.payload.claimables.first)
    XCTAssertEqual(airdrop.id, "airdrop-1")
    XCTAssertEqual(airdrop.asset.symbol, "COIN")
    XCTAssertEqual(airdrop.claimable.totalValue, Decimal(string: "1.5"))
    XCTAssertEqual(airdrop.claimable.actions?.first?.calldata, "0x12345678")
    XCTAssertEqual(airdrop.claimable.actions?.first?.chainID, 1)
  }

  func testRnbwBalance() throws {
    let json = """
    {"result":{"airdropped":{"amountInDecimal":"5","amountInWei":"5000000000000000000","value":"2"},"available":{"amountInDecimal":"3","amountInWei":"3000000000000000000","value":"1.2"},"rnbwPrice":"0.4","message":"claim message"}}
    """
    let response = try JSONDecoder().decode(RnbwAirdropResponse.self, from: Data(json.utf8))
    XCTAssertEqual(response.result.available.amountInDecimal, "3")
    XCTAssertEqual(response.result.airdropped.amountInWei, "5000000000000000000")
    XCTAssertEqual(response.result.message, "claim message")
  }
}
