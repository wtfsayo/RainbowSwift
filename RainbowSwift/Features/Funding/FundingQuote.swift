// Port of src/systems/funding/utils/quotes.ts
import Foundation

struct FundingQuoteClient {
  func quote(_ request: SwapQuoteRequest, recipient: String) async throws -> SwapQuote {
    let quote = try await SwapQuoteClient().quote(request)
    guard quote.chainId == request.chainId,
          quote.from.caseInsensitiveCompare(request.fromAddress) == .orderedSame,
          quote.sellTokenAddress.caseInsensitiveCompare(request.sellTokenAddress) == .orderedSame,
          quote.buyTokenAddress.caseInsensitiveCompare(request.buyTokenAddress) == .orderedSame,
          request.sellAmount.map({ quote.sellAmount == $0 }) ?? true,
          (request.chainId == request.toChainId || quote.swapType == "cross-chain"),
          quote.targets(recipient) else { throw SwapExecutionError.invalidQuote }
    return quote
  }
}

enum FundingQuoteResponse {
  static func payload(_ data: Data, defaultMessage: String) throws -> [String: Any]? {
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    if object["error"] as? Bool == true {
      let message = object["message"] as? String ?? defaultMessage
      if message == "error parsing sellAmount" { return nil }
      throw ProviderError(message: message)
    }
    return object
  }

  struct ProviderError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
  }
}
// MARK: - Quote result

/// `@rainbow-me/swaps` cross-chain quote fields not modelled by `SwapQuote`: `routes[].recipient` and `userTxs[]`.
/// Used for `crosschainQuoteTargetsRecipient` (__swaps__/utils/quotes.ts:47-55) and `getCrosschainSwapDefaultGasLimit`
/// (raps/actions/crosschainSwap.ts:35).
struct FundingRoutes: Decodable {
  struct Route: Decodable {
    struct UserTx: Decodable {
      struct GasFees: Decodable { let gasLimit: FlexibleString? }
      let recipient: String?
      let gasFees: GasFees?
    }
    let recipient: String?
    let userTxs: [UserTx]?
  }

  struct FlexibleString: Decodable {
    let value: String
    init(from decoder: Decoder) throws {
      let container = try decoder.singleValueContainer()
      if let text = try? container.decode(String.self) {
        value = text
      } else if let number = try? container.decode(Int.self) {
        value = String(number)
      } else {
        value = AmountFormatting.plainString(Decimal(try container.decode(Double.self)))
      }
    }
  }

  let routes: [Route]?

  /// crosschainQuoteTargetsRecipient: empty routes are valid; every route and user transaction recipient (when present) must match.
  func targets(_ recipient: String) -> Bool {
    guard let routes, !routes.isEmpty else { return true }
    let expected = recipient.lowercased()
    return routes.allSatisfy { route in
      (route.recipient.map { $0.lowercased() == expected } ?? true)
        && (route.userTxs ?? []).allSatisfy { $0.recipient.map { $0.lowercased() == expected } ?? true }
    }
  }

  /// `quote.routes[0].userTxs[0].gasFees.gasLimit`
  var firstRouteGasLimit: Int? {
    routes?.first?.userTxs?.first?.gasFees?.gasLimit.flatMap { Int($0.value) }
  }
}
/// The executable plan behind a deposit quote (execution/strategy.ts determineStrategy):
/// direct ERC-20 transfer, same-chain swap, or cross-chain bridge.
enum FundingDepositPlan {
  case transfer(rawAmount: String)
  case swap(SwapQuote)
  case bridge(SwapQuote, routes: FundingRoutes)

  /// Raw source-token amount spent.
  var sellAmount: String {
    switch self {
    case .transfer(let amount): amount
    case .swap(let quote), .bridge(let quote, _): quote.sellAmount
    }
  }

  /// Raw target-token amount quoted to arrive (createAmountToReceiveStore.ts:98-100).
  var buyAmount: String {
    switch self {
    case .transfer(let amount): amount
    case .swap(let quote), .bridge(let quote, _): quote.buyAmount
    }
  }

  /// DepositSubmitContext.expectedRawTargetAmount (useDepositHandler.ts: buyAmountDisplayMinimum ?? buyAmount).
  var expectedMinimum: String {
    switch self {
    case .transfer(let amount): amount
    case .swap(let quote), .bridge(let quote, _): quote.buyAmountDisplayMinimum ?? quote.buyAmount
    }
  }

  var isDirectTransfer: Bool {
    if case .transfer = self { return true }
    return false
  }
}
