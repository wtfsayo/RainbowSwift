// Port of src/features/polymarket/utils/polymarketOrderExecution.ts
// :129-222 and marketProtocol.ts:71-88
import Foundation

struct PolymarketSellOrder: Sendable {
  let tokenID: String
  let conditionID: String
  let proxyWallet: String
  let version: PolymarketMarketVersion
  let negRisk: Bool
  let secondsDelay: Int
  let minTickSize: Double
  let bookTickSize: Double?
  let size: Double
  let quote: PolymarketOrderQuote
}

enum PolymarketSellExecution {
  /// marketProtocol.ts: held assets may remain on the old ledger after a market migration.
  static func heldVersion(tokenID: String, market: PolymarketMarket) async throws -> PolymarketMarketVersion {
    if market.tokenIDs.contains(tokenID), let name = market.version, let version = PolymarketMarketVersion(rawValue: name) {
      return version
    }
    struct Token: Decodable { let token_id: String; let module: String }
    struct Response: Decodable { let data: [Token] }
    var components = URLComponents(string: "https://data-api.polymarket.com/v2/tokens")!
    components.queryItems = [URLQueryItem(name: "token_id", value: tokenID)]
    guard let url = components.url else { throw URLError(.badURL) }
    let (data, response) = try await URLSession.shared.data(from: url)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
    switch try JSONDecoder().decode(Response.self, from: data).data.first(where: { $0.token_id == tokenID })?.module {
    case "v1_ctf": return .v1
    case "binary", "neg_risk", "directional": return .v2
    default: throw PolymarketError.failure("Unknown Polymarket position ledger")
    }
  }

  static func submit(_ order: PolymarketSellOrder) async throws -> PolymarketOrderSubmission {
    guard !order.tokenID.isEmpty, order.tokenID.allSatisfy({ $0.isASCII && $0.isNumber }),
          order.size.isFinite, order.size > 0 else { throw PolymarketError.invalidInput("Invalid sell position") }
    let signer = try await PolymarketSigner.authenticated()
    let wallet = try await PolymarketWalletResolver.descriptor(owner: signer.address)
    guard wallet.address.caseInsensitiveCompare(order.proxyWallet) == .orderedSame else {
      throw PolymarketError.failure("Position belongs to a different Polymarket wallet")
    }
    let client = PolymarketClobClient(wallet: wallet, signer: signer)
    _ = try await client.credentials()
    try await PolymarketTrading.ensureTradingApprovals(client: client, wallet: wallet, version: order.version, side: .sell, signer: signer)
    try await client.updateBalanceAllowance(assetType: order.version == .v2 ? "CONDITIONAL-V2" : "CONDITIONAL", tokenID: order.tokenID)
    let limit = order.secondsDelay > 0 ? order.quote.orderPriceUsd - (Decimal(string: PolymarketConfig.delayedOrderSlippageUsd) ?? 0) : order.quote.orderPriceUsd
    let price = order.secondsDelay > 0 ? max(order.bookTickSize ?? order.minTickSize, PolymarketNumber.double(limit)) : PolymarketNumber.double(limit)
    let asset: PolymarketOrderAsset = order.version == .v1 ? .tokenID(order.tokenID) : .positionID(order.tokenID)
    let result = try await client.createAndPostMarketOrder(
      PolymarketMarketOrder(side: .sell, asset: asset, amount: order.size, price: price, userUSDCBalance: nil), negRisk: order.negRisk)
    guard result.success, result.errorMsg.isEmpty else {
      throw PolymarketError.failure(result.errorMsg.isEmpty ? "Order was not successful" : result.errorMsg)
    }
    var response = result
    var pending: Task<PolymarketOrderFill, Error>?
    if result.status?.lowercased() == "delayed" {
      let fill = Task { try await PolymarketOrderReconciler.waitForDelayedOrder(client: client, orderID: result.orderID, market: order.conditionID, secondsDelay: order.secondsDelay) }
      pending = fill
      let visible: PolymarketOrderFill? = try await withCheckedThrowingContinuation { continuation in
        let gate = PolymarketResumeGate()
        Task {
          do { let value = try await fill.value; if gate.claim() { continuation.resume(returning: value) } }
          catch { if gate.claim() { continuation.resume(throwing: error) } }
        }
        Task {
          try? await Task.sleep(for: .seconds(Double(order.secondsDelay) + PolymarketConfig.fillVisibilityGrace))
          if gate.claim() { continuation.resume(returning: nil) }
        }
      }
      response.status = visible == nil ? "delayed" : "matched"
    }
    let accepted = PolymarketAcceptedOrder(response: response, pendingFill: pending)
    let settlement = Task<PolymarketOrderSettlement, Never> {
      await PolymarketOrderReconciler.reconcileSell(accepted: accepted, quote: order.quote, client: client, wallet: wallet, signer: signer)
    }
    return PolymarketOrderSubmission(response: response, wallet: wallet, settlement: settlement)
  }
}
