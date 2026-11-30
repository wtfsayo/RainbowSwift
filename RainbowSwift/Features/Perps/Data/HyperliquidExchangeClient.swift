// Port of src/features/perps/services/hyperliquid-exchange-client.ts
// and @nktkas/hyperliquid 0.32.2 api/exchange.
import Foundation

/// All instances share one queue so a later nonce cannot arrive before an earlier one.
actor HyperliquidExchangeClient {
  static let shared = HyperliquidExchangeClient()
  private let endpoint = URL(string: AppEnvironment.hyperliquidAPIBase + "/exchange")!
  private var busy = false
  private var waiters: [CheckedContinuation<Void, Never>] = []
  private var lastNonce: UInt64 = 0

  enum ExchangeError: LocalizedError {
    case wrongWallet, invalidResponse, rejected(String)
    var errorDescription: String? {
      switch self {
      case .wrongWallet: return "The active wallet changed."
      case .invalidResponse: return "Invalid response from Hyperliquid."
      case .rejected(let message): return message
      }
    }
  }

  private func acquire() async {
    if !busy { busy = true; return }
    await withCheckedContinuation { waiters.append($0) }
  }

  private func release() {
    if waiters.isEmpty { busy = false }
    else { waiters.removeFirst().resume() }
  }

  private func nextNonce() -> UInt64 {
    let now = UInt64(Date().timeIntervalSince1970 * 1000)
    lastNonce = max(now, lastNonce + 1)
    return lastNonce
  }

  @MainActor private func assertWallet(_ address: String) throws {
    guard try WalletService.shared.ethereumAddress().caseInsensitiveCompare(address) == .orderedSame else { throw ExchangeError.wrongWallet }
  }

  private func send(action: HyperliquidValue, nonce: UInt64, typedData: String, address: String) async throws -> [String: Any] {
    try await assertWallet(address)
    let signature = try await HyperliquidSigning.sign(typedData)
    try await assertWallet(address)
    try Task.checkCancellation()
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["action": action.json, "nonce": nonce, "signature": signature])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let status = object["status"] as? String else { throw ExchangeError.invalidResponse }
    if status == "err" { throw ExchangeError.rejected(object["response"] as? String ?? "Hyperliquid rejected the request.") }
    guard status == "ok" else { throw ExchangeError.invalidResponse }
    if let body = object["response"] as? [String: Any], let details = body["data"] as? [String: Any] {
      if let statuses = details["statuses"] as? [Any], let failure = statuses.compactMap({ ($0 as? [String: Any])?["error"] as? String }).first { throw ExchangeError.rejected(failure) }
      if let status = details["status"] as? [String: Any], let failure = status["error"] as? String { throw ExchangeError.rejected(failure) }
    }
    return object
  }

  private func executeL1(_ action: HyperliquidValue, address: String) async throws -> [String: Any] {
    await acquire()
    defer { release() }
    try Task.checkCancellation()
    let nonce = nextNonce()
    return try await send(action: action, nonce: nonce, typedData: HyperliquidSigning.l1TypedData(action, nonce: nonce), address: address)
  }

  private func executeUser(type: String, primaryType: String, fields: [(String, String)], values: [(String, HyperliquidValue)], nonceField: String = "nonce", address: String) async throws -> [String: Any] {
    await acquire()
    defer { release() }
    try Task.checkCancellation()
    let nonce = nextNonce()
    let fieldsWithNonce = [("hyperliquidChain", "string")] + fields + [(nonceField, "uint64")]
    let body: [(String, HyperliquidValue)] = [("type", .string(type)), ("signatureChainId", .string("0xa4b1")), ("hyperliquidChain", .string("Mainnet"))] + values + [(nonceField, .uint(nonce))]
    let message = Dictionary(uniqueKeysWithValues: ([("hyperliquidChain", HyperliquidValue.string("Mainnet"))] + values + [(nonceField, .uint(nonce))]).map { ($0.0, $0.1.json) })
    let typed = try HyperliquidSigning.userTypedData(primaryType: primaryType, fields: fieldsWithNonce, message: message, chainID: 42161)
    return try await send(action: .map(body), nonce: nonce, typedData: typed, address: address)
  }
  func withdraw(amount: String, address: String) async throws {
    let parts = amount.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count <= 2, !amount.isEmpty, parts.contains(where: { !$0.isEmpty }),
          parts.allSatisfy({ $0.allSatisfy { $0 >= "0" && $0 <= "9" } }),
          let value = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")), value > 0, !value.isNaN else { throw HyperliquidOrderBuilder.Failure.invalidAmount }
    _ = try await executeUser(type: "withdraw3", primaryType: "HyperliquidTransaction:Withdraw", fields: [("destination", "string"), ("amount", "string")], values: [("destination", .string(address.lowercased())), ("amount", .string(AmountFormatting.plainString(value)))], nonceField: "time", address: address)
  }
  private func approveBuilderFee(address: String) async throws {
    _ = try await executeUser(type: "approveBuilderFee", primaryType: "HyperliquidTransaction:ApproveBuilderFee", fields: [("maxFeeRate", "string"), ("builder", "address")], values: [("maxFeeRate", .string(PerpsRules.builderFeeRate)), ("builder", .string(PerpsRules.builderAddress))], address: address)
  }

  private func setUnifiedAccount(address: String) async throws {
    _ = try await executeUser(type: "userSetAbstraction", primaryType: "HyperliquidTransaction:UserSetAbstraction", fields: [("user", "address"), ("abstraction", "string")], values: [("user", .string(address.lowercased())), ("abstraction", .string("unifiedAccount"))], address: address)
  }

  private func setReferrer(address: String) async throws {
    _ = try await executeL1(.map([("type", .string("setReferrer")), ("code", .string("RNBW"))]), address: address)
  }
  private func updateLeverage(asset: UInt64, leverage: UInt64, address: String) async throws {
    _ = try await executeL1(.map([("type", .string("updateLeverage")), ("asset", .uint(asset)), ("isCross", .bool(false)), ("leverage", .uint(leverage))]), address: address)
  }

  private func order(_ orders: [HyperliquidValue], address: String, leverage: (asset: UInt64, value: UInt64)? = nil) async throws -> [String: Any] {
    try await prepareTrading(address: address)
    if let leverage { try await updateLeverage(asset: leverage.asset, leverage: leverage.value, address: address) }
    return try await executeL1(.map([("type", .string("order")), ("orders", .array(orders)), ("grouping", .string("na")), ("builder", .map([("b", .string(PerpsRules.builderAddress)), ("f", .uint(PerpsRules.builderFee))]))]), address: address)
  }

  func cancel(asset: UInt64, orderID: UInt64, address: String) async throws {
    _ = try await executeL1(.map([("type", .string("cancel")), ("cancels", .array([.map([("a", .uint(asset)), ("o", .uint(orderID))])]))]), address: address)
  }

  func openPosition(market: PerpsMarket, isLong: Bool, margin: String, leverage: Int, address: String, triggers: [(price: String, takeProfit: Bool)] = []) async throws {
    guard leverage >= 1, leverage <= market.asset.maxLeverage else { throw HyperliquidOrderBuilder.Failure.invalidAmount }
    let asset = try await assetID(symbol: market.symbol, dex: market.dex)
    let size = try HyperliquidOrderBuilder.positionSize(margin: margin, leverage: leverage, price: market.price, sizeDecimals: market.asset.szDecimals, assetID: asset)
    let entry = try HyperliquidOrderBuilder.market(assetID: asset, isBuy: isLong, price: market.price, size: size, sizeDecimals: market.asset.szDecimals, reduceOnly: false)
    let triggerOrders = try triggers.map { try HyperliquidOrderBuilder.trigger(assetID: asset, positionIsLong: isLong, triggerPrice: $0.price, sizeDecimals: market.asset.szDecimals, takeProfit: $0.takeProfit) }
    _ = try await order([entry] + triggerOrders, address: address, leverage: (asset, UInt64(leverage)))
  }

  func closePosition(market: PerpsMarket, positionIsLong: Bool, size: String, leverage: Int, address: String) async throws -> Int64? {
    let asset = try await assetID(symbol: market.symbol, dex: market.dex)
    let close = try HyperliquidOrderBuilder.market(assetID: asset, isBuy: !positionIsLong, price: market.price, size: size, sizeDecimals: market.asset.szDecimals, reduceOnly: true, cloid: PerpsRules.closeCloid(leverage: leverage))
    let response = try await order([close], address: address)
    guard let body = response["response"] as? [String: Any],
          let data = body["data"] as? [String: Any],
          let statuses = data["statuses"] as? [[String: Any]],
          let status = statuses.first else { return nil }
    let result = (status["filled"] as? [String: Any]) ?? (status["resting"] as? [String: Any])
    return (result?["oid"] as? NSNumber)?.int64Value
  }

  func createTrigger(market: PerpsMarket, positionIsLong: Bool, triggerPrice: String, takeProfit: Bool, address: String) async throws {
    let asset = try await assetID(symbol: market.symbol, dex: market.dex)
    let trigger = try HyperliquidOrderBuilder.trigger(assetID: asset, positionIsLong: positionIsLong, triggerPrice: triggerPrice,
      sizeDecimals: market.asset.szDecimals, takeProfit: takeProfit)
    _ = try await order([trigger], address: address)
  }

  private struct Referral: Decodable {
    struct Referrer: Decodable {}
    let referredBy: Referrer?
  }

  private func prepareTrading(address: String) async throws {
    let info = HyperliquidInfoClient()
    let mode: String = try await info.request(["type": "userAbstraction", "user": address])
    if mode != "unifiedAccount" { try await setUnifiedAccount(address: address) }
    let fee: Int = try await info.request(["type": "maxBuilderFee", "user": address, "builder": PerpsRules.builderAddress])
    if fee < Int(PerpsRules.builderFee) { try await approveBuilderFee(address: address) }
    let referral: Referral = try await info.request(["type": "referral", "user": address])
    if referral.referredBy == nil { try await setReferrer(address: address) }
  }

  func assetID(symbol: String, dex: String) async throws -> UInt64 {
    let info = HyperliquidInfoClient()
    let meta: PerpsMarketMeta = try await info.request(["type": "meta", "dex": dex])
    guard let index = meta.universe.firstIndex(where: { $0.name == symbol || (dex + ":" + $0.name) == symbol }) else { throw ExchangeError.rejected("Market not found.") }
    if dex.isEmpty { return UInt64(index) }
    let registry: [PerpsDex?] = try await info.request(["type": "perpDexs"])
    guard let dexIndex = registry.firstIndex(where: { $0?.name == dex }), dexIndex > 0 else { throw ExchangeError.rejected("Market exchange not found.") }
    return UInt64(100_000 + dexIndex * 10_000 + index)
  }
}
