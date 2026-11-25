import XCTest
@testable import RainbowSwift

final class SwapQuoteTests: XCTestCase {
  private let owner = "0xb8c2C29ee19D8307cb7255e1Cd9CbDE883A267d5"
  private let eth = "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE"
  private let usdc = "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48"

  func testSameChainRequestMatchesSDK() throws {
    let request = SwapQuoteRequest(chainId: 1, toChainId: 1, fromAddress: owner, sellTokenAddress: eth,
                                   buyTokenAddress: usdc, sellAmount: "10000000000000000", buyAmount: nil, slippage: "500")
    let url = try request.url(baseURL: "https://example.com")
    XCTAssertEqual(url.path, "/v1/quote")
    XCTAssertEqual(query(url), ["allowFallback": "true", "buyToken": usdc, "chainId": "1", "currency": "USD",
                                "enableNewChainSwaps": "true", "fromAddress": owner, "sellToken": eth,
                                "slippage": "500", "sellAmount": "10000000000000000"])
  }

  func testCrossChainRequestMatchesSDK() throws {
    let request = SwapQuoteRequest(chainId: 1, toChainId: 10, fromAddress: owner, sellTokenAddress: eth,
                                   buyTokenAddress: usdc, sellAmount: "42", buyAmount: nil, slippage: "500")
    XCTAssertEqual(query(try request.url(baseURL: "https://example.com")),
                   ["bridgeVersion": "4", "buyToken": usdc, "chainId": "1", "currency": "usd", "fromAddress": owner,
                    "refuel": "false", "sellAmount": "42", "sellToken": eth, "slippage": "500", "toChainId": "10"])
  }

  func testRecordedQuoteDecodes() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/SwapQuote.json")
    let quote = try JSONDecoder().decode(SwapQuote.self, from: Data(contentsOf: url))
    XCTAssertEqual(quote.chainId, 1)
    XCTAssertEqual(quote.sellAmount, "10000000000000000")
    XCTAssertEqual(quote.buyAmount, "16701732")
    XCTAssertEqual(quote.from, owner)
    XCTAssertFalse(quote.allowanceNeeded ?? true)
    XCTAssertFalse(try SwapSigner.prepare(quote).data.isEmpty)
  }

  private func query(_ url: URL) -> [String: String] {
    Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
  }
}
