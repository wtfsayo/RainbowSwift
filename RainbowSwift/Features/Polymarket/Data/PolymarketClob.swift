// Port of src/features/polymarket/stores/derived/usePolymarketClients.ts
import CryptoKit
import Foundation

// MARK: - Models

struct PolymarketApiCredentials: Sendable {
  let key: String
  let secret: String
  let passphrase: String
}

/// clob-client-v2 `OrderResponse`.
struct PolymarketOrderResponse: Sendable {
  var success: Bool
  var errorMsg: String
  var orderID: String
  var transactionsHashes: [String]?
  var tradeIDs: [String]?
  var status: String?
  var takingAmount: String
  var makingAmount: String

  init(json: [String: Any]) {
    success = json["success"] as? Bool ?? false
    errorMsg = json["errorMsg"] as? String ?? ""
    orderID = json["orderID"] as? String ?? ""
    transactionsHashes = json["transactionsHashes"] as? [String]
    tradeIDs = json["tradeIDs"] as? [String]
    status = json["status"] as? String
    takingAmount = PolymarketClobClient.text(json["takingAmount"])
    makingAmount = PolymarketClobClient.text(json["makingAmount"])
  }
}

/// clob-client-v2 `OpenOrder` (the fields RN reads).
struct PolymarketOpenOrder: Sendable {
  let status: String?
  let sizeMatched: String?
  let price: String?
  let associateTrades: [String]
}

/// clob-client-v2 `Trade` (the fields RN reads).
struct PolymarketTrade: Sendable {
  struct Maker: Sendable {
    let assetID: String
    let matchedAmount: String
    let price: String
  }

  let id: String
  let takerOrderID: String
  let assetID: String
  let size: String
  let price: String
  let status: String
  let transactionHash: String?
  let makerOrders: [Maker]
}

enum PolymarketOrderAsset: Sendable {
  /// V1 CTF markets are traded by `tokenID` on the V2 exchanges (version 2).
  case tokenID(String)
  /// V2 markets are traded by `positionID` on ExchangeV3 (version 3).
  case positionID(String)

  var id: String {
    switch self {
    case .tokenID(let id), .positionID(let id): id
    }
  }
}

struct PolymarketMarketOrder: Sendable {
  let side: PolymarketSide
  let asset: PolymarketOrderAsset
  /// BUY: USD to spend. SELL: shares to sell.
  var amount: Double
  var price: Double
  /// BUY only: the wallet's collateral, used by `adjustBuyAmountForFees`.
  var userUSDCBalance: Double?
}

// MARK: - Credentials cache

private actor PolymarketCredentialStore {
  static let shared = PolymarketCredentialStore()
  private var credentials: [String: PolymarketApiCredentials] = [:]

  func credentials(for owner: String) -> PolymarketApiCredentials? { credentials[owner.lowercased()] }
  func store(_ value: PolymarketApiCredentials, for owner: String) { credentials[owner.lowercased()] = value }
}

// MARK: - Public conveniences

enum PolymarketClob {
  /// syncClobCollateralBalance.ts: asks the CLOB to refresh its view of the wallet's collateral. Failures only warn.
  static func syncCollateralBalance(wallet: PolymarketWalletDescriptor, signer: PolymarketSigner? = nil) async {
    do {
      let signer = try await resolve(signer)
      let client = PolymarketClobClient(wallet: wallet, signer: signer)
      try await client.updateBalanceAllowance(assetType: "COLLATERAL")
    } catch {
      Log.warn("[polymarket] Failed to sync CLOB balance: \(error.localizedDescription)")
    }
  }

  private static func resolve(_ signer: PolymarketSigner?) async throws -> PolymarketSigner {
    if let signer { return signer }
    return try await PolymarketSigner.authenticated()
  }
}

// MARK: - Client

/// Port of @polymarket/clob-client-v2 1.2.0 `ClobClient` for the calls RN makes through `usePolymarketClients`
/// (host = Rainbow's CLOB proxy, `signatureType` = the wallet's type, `funderAddress` = the proxy wallet,
/// `builderConfig.builderCode` = POLYMARKET_BUILDER_CODE, `useServerTime: false`).
actor PolymarketClobClient {
  private enum Response {
    case ok(Any)
    case failure(message: String, status: Int?)
  }

  private struct MarketInfo {
    let tickSize: Double
    let negRisk: Bool
    let feeRate: Double
    let feeExponent: Double
  }

  private static let initialCursor = "MA=="
  private static let endCursor = "LTE="
  private static let versionMismatch = "order_version_mismatch"
  private static let orderTypeString =
    "Order(uint256 salt,address maker,address signer,uint256 tokenId,uint256 makerAmount,uint256 takerAmount,uint8 side,uint8 signatureType,uint256 timestamp,bytes32 metadata,bytes32 builder)"
  private static let bytes32Zero = "0x0000000000000000000000000000000000000000000000000000000000000000"

  private let host: String
  private let wallet: PolymarketWalletDescriptor
  private let signer: PolymarketSigner
  private var credentialsCache: PolymarketApiCredentials?
  private var tokenCondition: [String: String] = [:]
  private var marketInfo: [String: MarketInfo] = [:]
  private var builderTakerFeeRates: [String: Double] = [:]

  init(wallet: PolymarketWalletDescriptor, signer: PolymarketSigner, host: String = PolymarketConfig.clobURL) {
    self.wallet = wallet
    self.signer = signer
    self.host = host.hasSuffix("/") ? String(host.dropLast()) : host
  }

  // MARK: Transport

  static func text(_ value: Any?) -> String {
    if let string = value as? String { return string }
    if let number = value as? NSNumber { return number.stringValue }
    return ""
  }

  private func nowSeconds() -> Int { Int(Date().timeIntervalSince1970) }

  private func request(
    _ method: String, _ path: String, query: [String: String] = [:], headers: [String: String] = [:], body: String? = nil
  ) async -> Response {
    var headers = headers
    headers["User-Agent"] = "@polymarket/clob-client"
    headers["Accept"] = "*/*"
    headers["Content-Type"] = "application/json"
    do {
      let (data, status) = try await PolymarketHTTP.send(method, try PolymarketHTTP.url(host, path, query: query), headers: headers, body: body)
      let parsed: Any? = data.isEmpty ? nil : (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
      let text: Any? = String(data: data, encoding: .utf8)
      if (200..<300).contains(status) { return .ok(parsed ?? text ?? "") }
      return Self.failure(from: parsed ?? text, status: status)
    } catch {
      return .failure(message: error.localizedDescription, status: nil)
    }
  }

  /// http-helpers `errorHandling`.
  private static func failure(from data: Any?, status: Int) -> Response {
    guard let data, !(data is NSNull) else { return .failure(message: "Request failed with status code \(status)", status: status) }
    if let text = data as? String {
      return .failure(message: text.isEmpty ? "Request failed with status code \(status)" : text, status: status)
    }
    if let object = data as? [String: Any], let error = object["error"] {
      return .failure(message: describe(error), status: status)
    }
    return .failure(message: describe(data), status: status)
  }

  private static func describe(_ value: Any) -> String {
    if let text = value as? String { return text }
    return (try? PolymarketHTTP.json(value)) ?? "\(value)"
  }

  // MARK: Auth headers

  /// headers/index.ts createL1Headers (nonce 0).
  private func l1Headers() throws -> [String: String] {
    let timestamp = nowSeconds()
    let digest = try PolymarketEIP712.clobAuthDigest(address: signer.address, timestamp: String(timestamp), nonce: 0)
    return [
      "POLY_ADDRESS": signer.address,
      "POLY_SIGNATURE": try signer.signHex(digest: digest),
      "POLY_TIMESTAMP": String(timestamp),
      "POLY_NONCE": "0",
    ]
  }

  /// headers/index.ts createL2Headers + signing/hmac.ts buildPolyHmacSignature.
  private func l2Headers(method: String, path: String, body: String? = nil) async throws -> [String: String] {
    let credentials = try await credentials()
    let timestamp = String(nowSeconds())
    let message = timestamp + method + path + (body ?? "")
    var normalized = credentials.secret.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    normalized += String(repeating: "=", count: (4 - normalized.count % 4) % 4)
    guard let secret = Data(base64Encoded: normalized) else {
      throw PolymarketError.failure("buildPolyHmacSignature: secret is empty")
    }
    let mac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: SymmetricKey(data: secret))
    let signature = Data(mac).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    return [
      "POLY_ADDRESS": signer.address,
      "POLY_SIGNATURE": signature,
      "POLY_TIMESTAMP": timestamp,
      "POLY_API_KEY": credentials.key,
      "POLY_PASSPHRASE": credentials.passphrase,
    ]
  }

  // MARK: API credentials

  /// usePolymarketClients.getOrCreateApiCredentials: derive first, create when the derived key is incomplete.
  func credentials() async throws -> PolymarketApiCredentials {
    if let credentialsCache { return credentialsCache }
    if let stored = await PolymarketCredentialStore.shared.credentials(for: signer.address) {
      credentialsCache = stored
      return stored
    }

    var derived = parseCredentials(await request("GET", "/auth/derive-api-key", headers: try l1Headers()))
    if derived == nil {
      derived = parseCredentials(await request("POST", "/auth/api-key", headers: try l1Headers()))
    }
    guard let resolved = derived else { throw PolymarketError.failure("[Polymarket] Failed to obtain valid API credentials") }

    credentialsCache = resolved
    await PolymarketCredentialStore.shared.store(resolved, for: signer.address)
    return resolved
  }

  private func parseCredentials(_ response: Response) -> PolymarketApiCredentials? {
    guard case .ok(let value) = response, let object = value as? [String: Any],
          let key = object["apiKey"] as? String, !key.isEmpty,
          let secret = object["secret"] as? String, !secret.isEmpty,
          let passphrase = object["passphrase"] as? String, !passphrase.isEmpty else { return nil }
    return PolymarketApiCredentials(key: key, secret: secret, passphrase: passphrase)
  }

  // MARK: Authenticated reads

  /// client.updateBalanceAllowance; `assetType` is COLLATERAL, CONDITIONAL or CONDITIONAL-V2.
  /// The CLOB reports failures as response bodies (not thrown), so those only surface as a warning here.
  func updateBalanceAllowance(assetType: String, tokenID: String? = nil) async throws {
    let path = "/balance-allowance/update"
    let headers = try await l2Headers(method: "GET", path: path)
    var query = ["asset_type": assetType, "signature_type": String(wallet.signatureType)]
    if let tokenID { query["token_id"] = tokenID }
    if case .failure(let message, _) = await request("GET", path, query: query, headers: headers) {
      Log.warn("[polymarket] balance-allowance/update failed: \(message)")
    }
  }

  /// client.getOrder. Error bodies resolve to nil, like the RN `.catch(() => null)` callers.
  func getOrder(_ orderID: String) async throws -> PolymarketOpenOrder? {
    let path = "/data/order/\(orderID)"
    let headers = try await l2Headers(method: "GET", path: path)
    guard case .ok(let value) = await request("GET", path, headers: headers), let object = value as? [String: Any] else { return nil }
    return PolymarketOpenOrder(
      status: object["status"] as? String,
      sizeMatched: object["size_matched"] as? String,
      price: object["price"] as? String,
      associateTrades: object["associate_trades"] as? [String] ?? []
    )
  }

  /// client.getTrades({ market | id }, onlyFirstPage).
  func getTrades(market: String? = nil, id: String? = nil, onlyFirstPage: Bool = false) async throws -> [PolymarketTrade] {
    let path = "/data/trades"
    let headers = try await l2Headers(method: "GET", path: path)
    var results: [PolymarketTrade] = []
    var cursor = Self.initialCursor

    while cursor != Self.endCursor, cursor == Self.initialCursor || !onlyFirstPage {
      var query = ["next_cursor": cursor]
      if let market { query["market"] = market }
      if let id { query["id"] = id }
      switch await request("GET", path, query: query, headers: headers) {
      case .failure(let message, _):
        throw PolymarketError.failure(message)
      case .ok(let value):
        guard let page = value as? [String: Any], let data = page["data"] as? [[String: Any]] else {
          throw PolymarketError.failure("[polymarket] Invalid trades response")
        }
        results += data.map(Self.trade)
        cursor = page["next_cursor"] as? String ?? Self.endCursor
      }
    }
    return results
  }

  private static func trade(_ object: [String: Any]) -> PolymarketTrade {
    let makers = (object["maker_orders"] as? [[String: Any]] ?? []).map {
      PolymarketTrade.Maker(assetID: text($0["asset_id"]), matchedAmount: text($0["matched_amount"]), price: text($0["price"]))
    }
    return PolymarketTrade(
      id: text(object["id"]), takerOrderID: text(object["taker_order_id"]), assetID: text(object["asset_id"]),
      size: text(object["size"]), price: text(object["price"]), status: text(object["status"]),
      transactionHash: object["transaction_hash"] as? String, makerOrders: makers
    )
  }

  // MARK: Market info

  private func ensureMarketInfo(for tokenID: String) async throws -> MarketInfo {
    if let info = marketInfo[tokenID] { return info }
    let conditionID: String
    if let known = tokenCondition[tokenID] {
      conditionID = known
    } else {
      switch await request("GET", "/markets-by-token/\(tokenID)") {
      case .failure(let message, _):
        throw PolymarketError.failure(message)
      case .ok(let value):
        guard let object = value as? [String: Any], let id = object["condition_id"] as? String, !id.isEmpty else {
          throw PolymarketError.failure("failed to resolve condition id for token \(tokenID)")
        }
        conditionID = id
        tokenCondition[tokenID] = id
      }
    }

    switch await request("GET", "/clob-markets/\(conditionID)") {
    case .failure(let message, _):
      throw PolymarketError.failure(message)
    case .ok(let value):
      guard let object = value as? [String: Any], let tokens = object["t"] as? [[String: Any]],
            let tickSize = (object["mts"] as? NSNumber)?.doubleValue else {
        throw PolymarketError.failure("failed to fetch market info for condition id \(conditionID)")
      }
      let fees = object["fd"] as? [String: Any]
      let info = MarketInfo(
        tickSize: tickSize,
        negRisk: object["nr"] as? Bool ?? false,
        feeRate: (fees?["r"] as? NSNumber)?.doubleValue ?? 0,
        feeExponent: (fees?["e"] as? NSNumber)?.doubleValue ?? 0
      )
      for token in tokens {
        let id = Self.text(token["t"])
        if id.isEmpty { continue }
        tokenCondition[id] = conditionID
        marketInfo[id] = info
      }
      guard let result = marketInfo[tokenID] else {
        throw PolymarketError.failure("failed to resolve market info for token \(tokenID)")
      }
      return result
    }
  }

  /// client.ensureBuilderFeeRateCached / getBuilderTakerFeeRate.
  private func builderTakerFeeRate(_ builderCode: String) async throws -> Double {
    if builderCode == Self.bytes32Zero { return 0 }
    if let cached = builderTakerFeeRates[builderCode] { return cached }
    switch await request("GET", "/fees/builder-fees/\(builderCode)") {
    case .failure(let message, _):
      throw PolymarketError.failure(message)
    case .ok(let value):
      guard let object = value as? [String: Any], let bps = (object["builder_taker_fee_rate_bps"] as? NSNumber)?.doubleValue else {
        throw PolymarketError.failure("[polymarket] Invalid builder fee response")
      }
      let rate = bps / 10_000
      builderTakerFeeRates[builderCode] = rate
      return rate
    }
  }

  // MARK: Orders

  /// client.createAndPostMarketOrder(order, { version, negRisk }, FOK). `negRisk` is ignored for positionID (ExchangeV3) orders.
  /// A rejected order throws `PolymarketError.failure(<CLOB error text>)`, the message RN shows/branches on.
  func createAndPostMarketOrder(_ order: PolymarketMarketOrder, negRisk: Bool, orderType: String = "FOK") async throws -> PolymarketOrderResponse {
    // _retryOnVersionUpdate: one retry after an order_version_mismatch.
    for attempt in 0..<2 {
      do {
        let signed = try await createMarketOrder(order, negRisk: negRisk)
        return try await postOrder(signed, orderType: orderType)
      } catch let error as PolymarketError {
        guard attempt == 0, error.localizedDescription.contains(Self.versionMismatch) else { throw error }
        _ = await request("GET", "/version")
      }
    }
    throw PolymarketError.failure("order_version_mismatch")
  }

  private struct SignedOrder {
    let salt: String
    let maker: String
    let signer: String
    let tokenID: String
    let makerAmount: String
    let takerAmount: String
    let side: PolymarketSide
    let signatureType: Int
    let timestamp: String
    let expiration: String
    let metadata: String
    let builder: String
    var signature: String
  }

  private static func roundingConfig(tickSize: Double) throws -> (price: Int, size: Int, amount: Int) {
    switch tickSize {
    case 0.1: return (1, 2, 3)
    case 0.01: return (2, 2, 4)
    case 0.005: return (3, 2, 5)
    case 0.0025: return (4, 2, 6)
    case 0.001: return (3, 2, 5)
    case 0.0001: return (4, 2, 6)
    default: throw PolymarketError.failure("invalid tick size \(PolymarketNumber.jsString(tickSize))")
    }
  }

  /// client.createMarketOrder + order-builder (createMarketOrder.ts, getMarketOrderRawAmounts.ts, exchangeOrderBuilderV2.ts).
  private func createMarketOrder(_ userOrder: PolymarketMarketOrder, negRisk: Bool) async throws -> SignedOrder {
    let assetID = userOrder.asset.id
    guard !assetID.trimmingCharacters(in: .whitespaces).isEmpty else {
      throw PolymarketError.failure("Exactly one of tokenID or positionID must be provided as a non-empty string")
    }
    let info = try await ensureMarketInfo(for: assetID)
    let tickSize = info.tickSize

    let price = userOrder.price == 0 ? 1 : userOrder.price
    guard price >= tickSize, price <= 1 - tickSize else {
      throw PolymarketError.failure(
        "invalid price (\(PolymarketNumber.jsString(userOrder.price))), min: \(PolymarketNumber.jsString(tickSize)) - max: \(PolymarketNumber.jsString(1 - tickSize))"
      )
    }

    let builderCode = PolymarketConfig.builderCode
    var amount = userOrder.amount
    let builderFeeRate = try await builderTakerFeeRate(builderCode)
    if userOrder.side == .buy, let balance = userOrder.userUSDCBalance {
      amount = Self.adjustBuyAmountForFees(
        amount: amount, price: price, balance: balance, feeRate: info.feeRate, feeExponent: info.feeExponent, builderTakerFeeRate: builderFeeRate
      )
    }

    let exchangeVersion: Int
    let exchange: String
    switch userOrder.asset {
    case .positionID:
      exchangeVersion = 3
      exchange = PolymarketConfig.exchangeV3
    case .tokenID:
      exchangeVersion = 2
      exchange = negRisk ? PolymarketConfig.negRiskCtfExchange : PolymarketConfig.ctfExchange
    }

    let config = try Self.roundingConfig(tickSize: tickSize)
    let (rawMaker, rawTaker) = Self.rawAmounts(side: userOrder.side, amount: amount, price: price, config: config)
    let makerAmount = try PolymarketNumber.parseUnits(PolymarketNumber.jsString(rawMaker), decimals: PolymarketConfig.pusdDecimals)
    let takerAmount = try PolymarketNumber.parseUnits(PolymarketNumber.jsString(rawTaker), decimals: PolymarketConfig.pusdDecimals)

    // POLY_1271: the deposit wallet is both maker and signer; otherwise the owner EOA signs for the funder.
    let maker = wallet.address
    let orderSigner = wallet.signatureType == 3 ? maker : signer.address
    let timestampMs = Int(Date().timeIntervalSince1970 * 1000)
    // utils.ts generateOrderSalt: Math.round(Math.random() * Date.now())
    let salt = String(Int((Double.random(in: 0..<1) * Double(timestampMs)).rounded()))

    var order = SignedOrder(
      salt: salt, maker: maker, signer: orderSigner, tokenID: assetID, makerAmount: makerAmount, takerAmount: takerAmount,
      side: userOrder.side, signatureType: wallet.signatureType, timestamp: String(timestampMs), expiration: "0",
      metadata: Self.bytes32Zero, builder: builderCode, signature: ""
    )
    order.signature = try sign(order, exchange: exchange, domainVersion: String(exchangeVersion))
    return order
  }

  /// getMarketOrderRawAmounts.ts.
  private static func rawAmounts(side: PolymarketSide, amount: Double, price: Double, config: (price: Int, size: Int, amount: Int)) -> (Double, Double) {
    let rawPrice = PolymarketNumber.roundDown(price, config.price)
    let rawMaker = PolymarketNumber.roundDown(amount, config.size)
    var rawTaker = side == .buy ? rawMaker / rawPrice : rawMaker * rawPrice
    if PolymarketNumber.decimalPlaces(rawTaker) > config.amount {
      rawTaker = PolymarketNumber.roundUp(rawTaker, config.amount + 4)
      if PolymarketNumber.decimalPlaces(rawTaker) > config.amount {
        rawTaker = PolymarketNumber.roundDown(rawTaker, config.amount)
      }
    }
    return (rawMaker, rawTaker)
  }

  /// fees/index.ts adjustBuyAmountForFees (feeSlippage 0).
  static func adjustBuyAmountForFees(
    amount: Double, price: Double, balance: Double, feeRate: Double, feeExponent: Double, builderTakerFeeRate: Double
  ) -> Double {
    let effectivePlatformFeeRate = feeRate * pow(price * (1 - price), feeExponent)
    let feeBase = min(amount, balance)
    let platformFee = feeBase / price * effectivePlatformFeeRate
    let builderFee = feeBase * builderTakerFeeRate
    if balance <= amount + platformFee + builderFee { return max(balance - platformFee - builderFee, 0) }
    return amount
  }

  // MARK: Order signing

  private func orderWords(_ order: SignedOrder) throws -> [Data] {
    [
      try PolymarketCodec.word(decimal: order.salt),
      try PolymarketCodec.word(address: order.maker),
      try PolymarketCodec.word(address: order.signer),
      try PolymarketCodec.word(decimal: order.tokenID),
      try PolymarketCodec.word(decimal: order.makerAmount),
      try PolymarketCodec.word(decimal: order.takerAmount),
      PolymarketCodec.word(uint: order.side.orderValue),
      PolymarketCodec.word(uint: order.signatureType),
      try PolymarketCodec.word(decimal: order.timestamp),
      try PolymarketCodec.word(bytes32: order.metadata),
      try PolymarketCodec.word(bytes32: order.builder),
    ]
  }

  /// exchangeOrderBuilderV2.ts buildOrderSignature.
  private func sign(_ order: SignedOrder, exchange: String, domainVersion: String) throws -> String {
    let domainSeparator = try PolymarketEIP712.domainSeparator(name: "Polymarket CTF Exchange", version: domainVersion, verifyingContract: exchange)
    let contentsHash = PolymarketEIP712.hashStruct(Self.orderTypeString, try orderWords(order))

    if order.signatureType != 3 {
      return try signer.signHex(digest: PolymarketEIP712.digest(domainSeparator: domainSeparator, structHash: contentsHash))
    }

    // ERC-7739 TypedDataSign wrapper for the deposit wallet.
    let wrapped = PolymarketEIP712.hashStruct(
      "TypedDataSign(Order contents,string name,string version,uint256 chainId,address verifyingContract,bytes32 salt)" + Self.orderTypeString,
      [
        contentsHash, PolymarketEIP712.hashString("DepositWallet"), PolymarketEIP712.hashString("1"),
        PolymarketCodec.word(uint: PolymarketConfig.chainID), try PolymarketCodec.word(address: order.signer), Data(repeating: 0, count: 32),
      ]
    )
    let inner = try signer.sign(digest: PolymarketEIP712.digest(domainSeparator: domainSeparator, structHash: wrapped))
    let typeBytes = Data(Self.orderTypeString.utf8)
    let length = Data.bigEndianInt(typeBytes.count)
    let lengthSuffix = Data(repeating: 0, count: 2 - length.count) + length
    return PolymarketCodec.hex(inner + domainSeparator + contentsHash + typeBytes + lengthSuffix)
  }

  // MARK: Posting

  /// client.postOrder (orderToJsonV2 payload, L2-authenticated, `deferExec` false). Throws the CLOB's error text for rejections.
  private func postOrder(_ order: SignedOrder, orderType: String) async throws -> PolymarketOrderResponse {
    let credentials = try await credentials()
    let json = PolymarketHTTP.jsonString
    let salt = Int(order.salt) ?? 0
    let orderFields = [
      "\"salt\":\(salt)",
      "\"maker\":\(json(order.maker))",
      "\"signer\":\(json(order.signer))",
      "\"tokenId\":\(json(order.tokenID))",
      "\"makerAmount\":\(json(order.makerAmount))",
      "\"takerAmount\":\(json(order.takerAmount))",
      "\"side\":\(json(order.side.rawValue))",
      "\"signatureType\":\(order.signatureType)",
      "\"timestamp\":\(json(order.timestamp))",
      "\"expiration\":\(json(order.expiration))",
      "\"metadata\":\(json(order.metadata))",
      "\"builder\":\(json(order.builder))",
      "\"signature\":\(json(order.signature))",
    ].joined(separator: ",")
    let body = "{\"deferExec\":false,\"postOnly\":false,\"order\":{\(orderFields)},\"owner\":\(json(credentials.key)),\"orderType\":\(json(orderType))}"

    let path = "/order"
    let headers = try await l2Headers(method: "POST", path: path, body: body)
    switch await request("POST", path, headers: headers, body: body) {
    case .failure(let message, _):
      throw PolymarketError.failure(message)
    case .ok(let value):
      guard let object = value as? [String: Any] else { throw PolymarketError.failure("[polymarket] Invalid order response") }
      if let error = object["error"] { throw PolymarketError.failure(Self.describe(error)) }
      return await resolveTransactionHashes(PolymarketOrderResponse(json: object))
    }
  }

  /// client.resolveTransactionsHashes: when the order matched without hashes, wait (<= 30 s) for its trades to carry them.
  private func resolveTransactionHashes(_ response: PolymarketOrderResponse) async -> PolymarketOrderResponse {
    if let hashes = response.transactionsHashes, !hashes.isEmpty { return response }
    var seen = Set<String>()
    let tradeIDs = (response.tradeIDs ?? []).filter { !$0.isEmpty && seen.insert($0).inserted }
    if tradeIDs.isEmpty { return response }

    var resolved: [String: PolymarketTrade] = [:]
    let deadline = Date().addingTimeInterval(30)
    while true {
      for id in tradeIDs where resolved[id] == nil {
        let trades = (try? await getTrades(id: id, onlyFirstPage: true)) ?? []
        for trade in trades where trade.id == id {
          if trade.status.uppercased() == "FAILED" || !(trade.transactionHash ?? "").isEmpty { resolved[id] = trade }
        }
      }
      if resolved.count == tradeIDs.count || Date() >= deadline { break }
      // RN dependency @polymarket/clob-client-v2 1.2.0, client.js:23-24 polls every 250 ms.
      try? await Task.sleep(for: .milliseconds(250))
    }

    let hashes = tradeIDs.compactMap { resolved[$0] }
      .filter { $0.status.uppercased() != "FAILED" }
      .compactMap { $0.transactionHash }
      .filter { !$0.isEmpty }
    if hashes.isEmpty { return response }
    var updated = response
    updated.transactionsHashes = hashes
    return updated
  }
}
