// Port of src/__swaps__/utils/quotes.ts
import Foundation

// Request contract: @rainbow-me/swaps 0.41.0 buildRainbowQuoteUrl and
// buildRainbowCrosschainQuoteUrl, called by buildQuoteParams in swaps.ts.
struct SwapQuoteRequest {
  let chainId: Int
  let toChainId: Int
  let fromAddress: String
  let sellTokenAddress: String
  let buyTokenAddress: String
  let sellAmount: String?
  let buyAmount: String?
  let slippage: String
  var currency = "USD"
  var source: String?
  var destReceiver: String?
  var feePercentageBasisPoints: Int?
  var refuel = false

  func url(baseURL: String) throws -> URL {
    guard var components = URLComponents(string: baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/v1/quote") else {
      throw URLError(.badURL)
    }
    let crosschain = chainId != toChainId
    guard chainId > 0, toChainId > 0,
          AddressValidation.isValidAddress(fromAddress),
          AddressValidation.isValidAddress(sellTokenAddress),
          AddressValidation.isValidAddress(buyTokenAddress),
          destReceiver.map(AddressValidation.isValidAddress) ?? true,
          let amount = sellAmount ?? (crosschain ? nil : buyAmount),
          !amount.isEmpty, amount.allSatisfy({ $0 >= "0" && $0 <= "9" }),
          let slip = Decimal(string: slippage, locale: Locale(identifier: "en_US_POSIX")), slip >= 0 else {
      throw URLError(.badURL)
    }
    var items: [URLQueryItem] = []
    func add(_ name: String, _ value: String) { items.append(URLQueryItem(name: name, value: value)) }
    if crosschain { add("bridgeVersion", "4") } else { add("allowFallback", "true") }
    add("buyToken", buyTokenAddress)
    add("chainId", String(chainId))
    add("currency", crosschain ? currency.lowercased() : currency)
    if !crosschain { add("enableNewChainSwaps", "true") }
    add("fromAddress", fromAddress)
    if crosschain { add("refuel", refuel ? "true" : "false") }
    if crosschain { add("sellAmount", amount) }
    add("sellToken", sellTokenAddress)
    add("slippage", slippage)
    if crosschain { add("toChainId", String(toChainId)) }
    if !crosschain {
      if let source, !source.isEmpty { add("source", source) }
      add(sellAmount == nil ? "buyAmount" : "sellAmount", amount)
    }
    if let feePercentageBasisPoints { add("feePercentageBasisPoints", String(feePercentageBasisPoints)) }
    if let destReceiver { add("destReceiver", destReceiver) }
    components.queryItems = items
    guard let url = components.url else { throw URLError(.badURL) }
    return url
  }
}

struct SwapQuote: Decodable {
  let from: String
  let to: String?
  let data: String?
  let value: String?
  let sellAmount: String
  let buyAmount: String
  let buyAmountDisplayMinimum: String?
  let sellAmountDisplay: String?
  let sellAmountMinusFees: String?
  let buyAmountMinusFees: String?
  let sellTokenAddress: String
  let buyTokenAddress: String
  let fee: String?
  let feePercentageBasisPoints: String?
  let feeTokenAsset: FeeTokenAsset?
  let sellTokenAsset: QuoteAsset?
  let buyTokenAsset: QuoteAsset?
  let chainId: Int
  let allowanceTarget: String?
  let allowanceNeeded: Bool?
  let fallback: Bool?
  let swapType: String?
  let defaultGasLimit: String?
  let routes: [Route]?

  struct QuoteAsset: Decodable {
    struct Network: Decodable { let address: String }
    struct Price: Decodable { let value: Decimal? }
    let chainId: LossyInt?
    let networks: [String: Network]?
    let price: Price?
  }

  struct Route: Decodable {
    struct UserTransaction: Decodable {
      struct ApprovalData: Decodable {
        let approvalTokenAddress: String?
        let allowanceTarget: String?
        let owner: String?
      }
      struct GasFees: Decodable { let gasLimit: String? }
      let recipient: String?
      let sender: String?
      let chainId: Int?
      let approvalData: ApprovalData?
      let gasFees: GasFees?
    }
    let recipient: String?
    let serviceTime: Double?
    let userTxs: [UserTransaction]?
  }

  // Port of src/__swaps__/utils/quotes.ts:47-57.
  func targets(_ recipient: String) -> Bool {
    guard let routes else { return false }
    let expected = recipient.lowercased()
    return routes.allSatisfy { route in
      (route.recipient.map { $0.lowercased() == expected } ?? true) &&
      (route.userTxs ?? []).allSatisfy { $0.recipient.map { $0.lowercased() == expected } ?? true }
    }
  }

  struct FeeTokenAsset: Decodable {
    let chainId: LossyInt?
    let networks: [String: QuoteAsset.Network]?
    let decimals: Int?
    let symbol: String?
  }
}

struct SwapQuoteClient {
  func quote(_ parameters: SwapQuoteRequest) async throws -> SwapQuote {
    let url = try parameters.url(baseURL: Env.swapBaseURL)
    let (data, response) = try await URLSession.shared.data(from: url)
    guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    if let failure = try? JSONDecoder().decode(QuoteFailure.self, from: data), failure.error {
      throw failure
    }
    guard (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(SwapQuote.self, from: data)
  }

  struct QuoteFailure: Decodable, LocalizedError {
    let error: Bool
    let message: String?
    let error_code: Int?
    var errorDescription: String? {
      switch error_code ?? 501 {
      case 502: return "Insufficient liquidity"
      case 503: return "Fee on Transfer Token"
      case 504: return "No route found"
      default: return "No quote available"
      }
    }
  }
}
