// Port of src/__swaps__/utils/quotes.ts:35-57 and @rainbow-me/swaps quote URL construction.
import Foundation
import XCTest
@testable import RainbowSwift

final class SwapQuoteParityTests: XCTestCase {
  private let owner = "0x1111111111111111111111111111111111111111"
  private let sell = "0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  private let buy = "0x2222222222222222222222222222222222222222"

  func testCrosschainRequestUsesSourceAndDestinationChains() throws {
    let request = SwapQuoteRequest(chainId: 1, toChainId: 8453, fromAddress: owner, sellTokenAddress: sell,
                                   buyTokenAddress: buy, sellAmount: "100", buyAmount: nil, slippage: "1")
    let url = try request.url(baseURL: "https://example.com")
    let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
    let parameters = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    XCTAssertEqual(parameters["chainId"], "1")
    XCTAssertEqual(parameters["toChainId"], "8453")
    XCTAssertEqual(parameters["bridgeVersion"], "4")
    XCTAssertEqual(parameters["sellAmount"], "100")
  }

  func testCrosschainRecipientsMustMatchOwner() throws {
    func quote(_ recipient: String) throws -> SwapQuote {
      let json: [String: Any] = ["from": owner, "sellAmount": "100", "buyAmount": "99", "sellTokenAddress": sell,
                                 "buyTokenAddress": buy, "chainId": 1, "swapType": "cross-chain",
                                 "routes": [["recipient": owner, "userTxs": [["recipient": recipient]]]]]
      return try JSONDecoder().decode(SwapQuote.self, from: JSONSerialization.data(withJSONObject: json))
    }
    XCTAssertTrue(try quote(owner).targets(owner))
    XCTAssertFalse(try quote(buy).targets(owner))
  }

  func testTokenSearchPreservesStablecoinMetadataAcrossNetworks() throws {
    let payload: [String: Any] = [
      "address": buy, "chainId": 1, "name": "Dai", "symbol": "DAI", "decimals": 18,
      "type": "stablecoin", "price": ["value": 1.01, "relative_change_24h": 0.2],
      "colors": ["primary": "#F0B340"], "networks": ["8453": ["address": buy, "decimals": 18]]
    ]
    let token = try JSONDecoder().decode(DiscoverToken.self, from: JSONSerialization.data(withJSONObject: payload))
    let asset = token.walletAsset(networks: [:])
    XCTAssertEqual(asset.type, "stablecoin")
    XCTAssertEqual(asset.priceUSD, 1.01)
    XCTAssertEqual(asset.primaryColor, "#F0B340")
    let bridged = try XCTUnwrap(token.onNetwork(8453))
    XCTAssertEqual(bridged.walletAsset(networks: [:]).type, "stablecoin")
  }

  func testStablecoinOutputKeepsTwoPlacesAndRoundsDown() {
    XCTAssertEqual(SwapAmountFormatter.quote(Decimal(string: "16693.599")!, nativePrice: 1, assetType: "stablecoin"), "16,693.59")
    XCTAssertEqual(SwapAmountFormatter.quote(Decimal(string: "10")!, nativePrice: 1, assetType: "stablecoin"), "10.00")
    XCTAssertEqual(SwapAmountFormatter.quote(Decimal(string: "0.123456")!, nativePrice: 1, assetType: "stablecoin"), "0.12")
  }
}
