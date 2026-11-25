import XCTest
@testable import RainbowSwift

final class ClaimablesDecodeTests: XCTestCase {
  func testRecordedEmptyResponse() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/ClaimablesEmpty.json")
    let response = try JSONDecoder().decode(ClaimablesResponse.self, from: Data(contentsOf: url))
    XCTAssertEqual(response.metadata.status, "ok")
    XCTAssertTrue(response.payload.claimables.isEmpty)
  }

  func testTransactionClaimableDecode() throws {
    let json = """
    {"metadata":{"status":"ok"},"payload":{"claimables":[{
      "name":"Reward","unique_id":"claim-1","type":"merkl_claimable","network":1,
      "dapp":{"name":"Example","url":"https://example.org","icon_url":"https://example.org/icon.png","colors":{"primary":"#ffffff"}},
      "assets":[{"asset":{"asset_code":"0x123","decimals":18,"name":"Token","symbol":"TKN","icon_url":"https://example.org/token.png"},
                 "amount":"1000000000000000000","usd_value":1.5,"value":"1.5"}],
      "claim_action_type":"transaction",
      "claim_action":[{"address_to":"0x123","calldata":"0xabcd","chain_id":1}]
    }]}}
    """
    let response = try JSONDecoder().decode(ClaimablesResponse.self, from: Data(json.utf8))
    let claimable = try XCTUnwrap(response.payload.claimables.first)
    XCTAssertEqual(claimable.id, "claim-1")
    XCTAssertEqual(claimable.totalValue, Decimal(string: "1.5"))
    XCTAssertEqual(claimable.actions?.first?.calldata, "0xabcd")
    XCTAssertEqual(claimable.actions?.first?.chainID, 1)
    XCTAssertEqual(claimable.assets.first?.asset.symbol, "TKN")
  }
}
