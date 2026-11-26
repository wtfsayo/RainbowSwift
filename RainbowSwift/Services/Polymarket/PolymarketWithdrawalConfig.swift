// Port of src/features/polymarket/withdrawalConfig.ts (POLYMARKET_WITHDRAWAL_CONFIG) and the framework helpers it relies on in
// src/systems/funding: utils/withdrawalSwap.ts (getWithdrawalSwapRequirement, resolveTokenAddressForChain),
// stores/createWithdrawalTokenStore.ts (createTokenNetworksStore), stores/createWithdrawalStore.ts (default + persisted chain),
// and the collateral balance read of stores/polymarketBalanceStore.ts (pUSD + USDC.e, truncated to USD_DECIMALS).
import Foundation

enum PolymarketWithdrawalConfig {
  /// withdrawalConfig.ts `id`; also the persisted-chain storage key prefix (`${id}-withdrawalStore`).
  static let id = "polymarketWithdrawal"
  /// withdrawalConfig.ts `amountDecimals: USD_DECIMALS`.
  static let amountDecimals = 2
  /// withdrawalConfig.ts `route.from.chainId` (ChainId.polygon) and `from.token` (POLYGON_USDC_ADDRESS / DECIMALS, USDC.e).
  static let polygonChainID = PolymarketConfig.chainID
  static let usdcAddress = PolymarketConfig.usdcAddress
  static let usdcDecimals = PolymarketConfig.usdcDecimals
  /// withdrawalConfig.ts `route.to.token`: USDC on mainnet (references/constants.ts USDC_ADDRESS); its `networks` map drives the chain list.
  static let targetTokenAddress = "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48"
  static let targetTokenChainID = 1
  /// withdrawalConfig.ts `route.to.defaultChain` (ChainId.base).
  static let defaultChainID = 8453
  /// withdrawalConfig.ts `route.quote: { feeBps: 0, slippage: 1 }`; the quote API reads slippage in percent.
  static let feeBasisPoints = 0
  static let quoteSlippage = "1"
  /// systems/funding/constants.ts INITIAL_SLIDER_PROGRESS (25 of SLIDER_MAX 100).
  static let initialSliderProgress = 25.0
  static let sliderMax = 100.0
  /// polymarket/constants.ts:64-66 POLYMARKET_ACCENT_COLOR / BACKGROUND_DARK / BACKGROUND_LIGHT.
  static let accentHex: UInt32 = 0xC55DE7
  static let backgroundDarkHex: UInt32 = 0x0C060D
  static let backgroundLightHex: UInt32 = 0xF5F5F7
  /// features/perps/constants.ts:70 USDC_ICON_URL (the slider icon, USDC_ASSET).
  static let usdcIconURL = URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668633498/assets/ethereum/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.png")
  /// The relayer descriptions of withdrawalConfig.ts.
  static let sameChainDescription = "Withdraw USDC.e to wallet"
  static let quotedDescription = "Withdrawal via swaps"
  /// `ETH_ADDRESS`: the buy-token address RN sends to the quote API for a chain's native asset.
  static let nativeAddress = "0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  private static let selectedChainKey = "\(id)-withdrawalStore.selectedChainId"

  /// createWithdrawalStore: the chain defaults to `defaultChain` and (`persistSelectedChain: true`) is remembered.
  static var persistedChainID: Int {
    let stored = UserDefaults.standard.integer(forKey: selectedChainKey)
    return stored > 0 ? stored : defaultChainID
  }

  static func persistChainID(_ chainID: Int) {
    UserDefaults.standard.set(chainID, forKey: selectedChainKey)
  }
}

// MARK: - Errors

enum PolymarketWithdrawalError: LocalizedError {
  case noWallet
  case missingQuote
  case invalidQuote
  case noValidQuote
  case insufficientBalance
  case invalidAmount
  case quote(String)
  case crosschainRecipient

  var errorDescription: String? {
    switch self {
    case .noWallet: "No wallet connected"
    case .missingQuote: "Missing quote for cross-chain withdrawal"
    case .invalidQuote: "No valid quote for quoted withdrawal"
    case .noValidQuote: "No valid quote available for withdrawal"
    case .insufficientBalance: "Insufficient balance for withdrawal"
    case .invalidAmount: "Invalid withdrawal amount"
    case .quote(let message): message
    case .crosschainRecipient: "Crosschain quote did not target recipient"
    }
  }
}

// MARK: - Swap requirement

/// utils/withdrawalSwap.ts `getWithdrawalSwapRequirement`.
enum PolymarketWithdrawalRoute {
  case none
  case sameChain
  case crossChain

  var requiresQuote: Bool { self != .none }

  /// `enableSameChainSwap: true`: a Polygon target swaps unless the buy token is already USDC.e.
  static func requirement(buyToken: String?, targetChainID: Int?) -> PolymarketWithdrawalRoute {
    guard let targetChainID else { return .none }
    if targetChainID != PolymarketWithdrawalConfig.polygonChainID { return .crossChain }
    if let buyToken, buyToken.lowercased() == PolymarketWithdrawalConfig.usdcAddress.lowercased() { return .none }
    return .sameChain
  }
}

// MARK: - Token networks

/// createTokenNetworksStore: the destination token (USDC, mainnet) and its address per chain, from the metadata graph.
struct PolymarketWithdrawalTokenNetworks: Sendable {
  struct Network: Sendable {
    /// EIP-55 address of the token on the chain.
    let address: String
    let decimals: Int
  }

  let symbol: String?
  let networks: [Int: Network]

  /// resolveTokenAddressForChain
  func address(forChain chainID: Int?) -> String? {
    guard let chainID else { return nil }
    return networks[chainID]?.address
  }

  /// computeAvailableChains (no `allowedChains` for Polymarket): every chain with a token address.
  var availableChainIDs: [Int] { networks.keys.sorted() }

  private actor Cache {
    static let shared = Cache()
    private var value: (tokens: PolymarketWithdrawalTokenNetworks, date: Date)?

    func current() -> PolymarketWithdrawalTokenNetworks? {
      // createTokenNetworksStore staleTime 5 minutes.
      guard let value, Date().timeIntervalSince(value.date) < 300 else { return nil }
      return value.tokens
    }

    func store(_ tokens: PolymarketWithdrawalTokenNetworks) { value = (tokens, Date()) }
  }

  /// tokenNetworksQueryFunction: `externalToken(address, chainId, currency: 'USD')`; nil when the API has no token.
  static func fetch() async throws -> PolymarketWithdrawalTokenNetworks? {
    if let cached = await Cache.shared.current() { return cached }
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { iconUrl networks symbol } }"
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": query, "operationName": "externalToken",
      "variables": [
        "address": PolymarketWithdrawalConfig.targetTokenAddress, "chainId": PolymarketWithdrawalConfig.targetTokenChainID, "currency": "USD",
      ] as [String: Any],
    ] as [String: Any])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.badServerResponse) }
    guard let payload = object["data"] as? [String: Any], let token = payload["token"] as? [String: Any] else { return nil }

    // parseNetworkInfo: entries need a non-empty address and numeric decimals.
    var networks: [Int: Network] = [:]
    for (key, value) in (token["networks"] as? [String: Any]) ?? [:] {
      guard let chainID = Int(key), let info = value as? [String: Any],
            let address = info["address"] as? String, !address.isEmpty, let decimals = (info["decimals"] as? NSNumber)?.intValue,
            let checksummed = try? PolymarketCodec.checksum(address) else { continue }
      networks[chainID] = Network(address: checksummed, decimals: decimals)
    }
    let tokens = PolymarketWithdrawalTokenNetworks(symbol: token["symbol"] as? String, networks: networks)
    await Cache.shared.store(tokens)
    return tokens
  }
}

// MARK: - Balance

/// The collateral read of stores/polymarketBalanceStore.ts `fetchPolymarketBalance` (the store RN's WithdrawalScreen reads and
/// withdrawalConfig.ts refetches). RN's withdrawal applies no optimistic balance change (`beginUpdate` is only used by order
/// execution and redemption); the balance changes only through a forced refetch once the withdrawal has confirmed.
enum PolymarketWithdrawalBalance {
  private final class ConfirmedBlock: @unchecked Sendable {
    private let lock = NSLock()
    private var block = 0
    var value: Int { lock.withLock { block } }
    func record(_ newBlock: Int) { lock.withLock { block = Swift.max(block, newBlock) } }
  }

  private static let confirmed = ConfirmedBlock()

  /// confirmation.ts `getLatestConfirmedPolygonBlockNumber`, as far as withdrawals record it.
  static var latestConfirmedBlock: Int { confirmed.value }

  /// confirmation.ts awaitPolygonConfirmation: `latestConfirmedPolygonBlockNumber = max(latest, receipt.blockNumber)`.
  static func recordConfirmedBlock(_ block: Int) { confirmed.record(block) }


  /// polymarketBalanceStore.ts `getDisplayBalance`: pUSD + USDC.e of the proxy wallet, truncated to USD_DECIMALS. Both reads are
  /// pinned to the same block, `max(latest block, latest confirmed block)`, so a lagging RPC node cannot return a pre-withdrawal state.
  static func available(of address: String) async throws -> Decimal {
    let rpc = PolymarketChain.rpc
    let latest: Int = try await quantity(rpc, method: "eth_blockNumber", params: [String]())
    let tag = "0x" + String(Swift.max(latest, latestConfirmedBlock), radix: 16)
    let data = PolymarketCodec.calldata("balanceOf(address)", [try PolymarketCodec.word(address: address)])
    async let usdc = balance(rpc, token: PolymarketConfig.usdcAddress, data: data, block: tag)
    async let pusd = balance(rpc, token: PolymarketConfig.pusdAddress, data: data, block: tag)
    let (usdcRaw, pusdRaw) = try await (usdc, pusd)
    var total = usdcRaw / pow(Decimal(10), PolymarketConfig.usdcDecimals) + pusdRaw / pow(Decimal(10), PolymarketConfig.pusdDecimals)
    var truncated = Decimal()
    NSDecimalRound(&truncated, &total, PolymarketWithdrawalConfig.amountDecimals, .down)
    return truncated
  }

  private static func balance(_ rpc: EthereumRPC, token: String, data: String, block: String) async throws -> Decimal {
    let result: String = try await request(rpc, method: "eth_call", params: [["to": token, "data": data], block])
    guard let bytes = try? PolymarketCodec.data(hex: result), bytes.count >= 32, let value = Decimal(hexQuantity: result) else {
      throw PolymarketError.failure("[polymarket] Invalid balance")
    }
    return value
  }

  private static func quantity(_ rpc: EthereumRPC, method: String, params: [Any]) async throws -> Int {
    let result: String = try await request(rpc, method: method, params: params)
    guard let value = Decimal(hexQuantity: result), value >= 0, value <= Decimal(Int.max) else { throw RPCError.badResponse }
    return NSDecimalNumber(decimal: value).intValue
  }

  private static func request(_ rpc: EthereumRPC, method: String, params: [Any]) async throws -> String {
    var request = URLRequest(url: rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params] as [String: Any])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw RPCError.badResponse }
    if let error = object["error"] as? [String: Any] { throw RPCError.node(error["message"] as? String ?? "RPC error") }
    guard let result = object["result"] as? String else { throw RPCError.badResponse }
    return result
  }
}
