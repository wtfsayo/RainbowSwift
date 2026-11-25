import XCTest
@testable import RainbowSwift

final class NFTStoreTests: XCTestCase {
  private func fixture(_ key: String) throws -> Data {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/NFTResponses.json")
    let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    return try JSONSerialization.data(withJSONObject: XCTUnwrap(root[key]))
  }

  func testCollectionsPage() throws {
    let response = try JSONDecoder().decode(NFTGraphQLResponse<NFTCollectionsPayload>.self, from: fixture("collections"))
    let page = try XCTUnwrap(response.data?.nftCollections)
    XCTAssertEqual(page.data.first?.totalCount, "2")
    XCTAssertEqual(page.nextPageKey, "next-page")
    XCTAssertEqual(page.totalCollections, 2)
  }

  func testUniqueTokenIdentities() throws {
    let response = try JSONDecoder().decode(NFTGraphQLResponse<NFTTokensPayload>.self, from: fixture("tokens"))
    let tokens = try XCTUnwrap(response.data?.nftsByCollection)
    XCTAssertEqual(tokens.count, 2)
    XCTAssertEqual(tokens[0].id, "ethereum_0xabc_42")
    XCTAssertEqual(tokens[0].network, "ethereum")
    XCTAssertEqual(tokens[0].contractAddress, "0xAbC")
    XCTAssertEqual(tokens[0].tokenId, "42")
    XCTAssertEqual(tokens[1].contractAddress, "0xDef")
    XCTAssertNil(tokens[1].network)
    XCTAssertEqual(tokens[1].tokenId, "7")
  }
}
