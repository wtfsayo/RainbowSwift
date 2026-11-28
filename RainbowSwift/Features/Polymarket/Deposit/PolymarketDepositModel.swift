// Port of src/features/polymarket/depositConfig.ts
// (POLYMARKET_DEPOSIT_CONFIG) and the framework quote path in
// src/systems/funding: stores/createDepositQuoteStore.ts, utils/sameChainQuote.ts, utils/crosschainQuote.ts,
// utils/quotes.ts, execution/strategy.ts; quote guards from src/__swaps__/utils/quotes.ts.
import SwiftUI

enum PolymarketDepositConfig {
  /// depositConfig.ts:15 `id`.
  static let id = "polymarketDeposit"
  /// depositConfig.ts:25 `to.chainId` (ChainId.polygon).
  static let polygonChainID = 137
  /// polymarket/constants.ts:10-11 POLYGON_USDC_ADDRESS / POLYGON_USDC_DECIMALS (USDC.e).
  static let usdcAddress = "0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174"
  static let usdcDecimals = 6
  /// depositConfig.ts:26-32 `to.token` (`symbol` 'USDC', iconUrl USDC_ICON_URL from perps/constants.ts:70).
  static let usdcSymbol = "USDC"
  static let usdcIconURL = URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668633498/assets/ethereum/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.png")
  /// polymarket/constants.ts:29 POLYMARKET_COLLATERAL_ONRAMP_ADDRESS (wrap USDC.e -> pUSD).
  static let collateralOnramp = "0x93070a847efEf7F70739046A929D47a521F5B8ee"
  /// depositConfig.ts:21-22 `quote: { feeBps: 0, slippage: 1 }`; the quote API reads slippage in percent.
  static let quoteSlippage = "1"
  static let feeBasisPoints = 0
  /// depositConfig.ts:47 `refresh.delays` [1s, 3s, 6s].
  static let refreshDelays: [Duration] = [.seconds(1), .seconds(3), .seconds(6)]
  /// references/constants.ts:30 REFERRER, appended to executed swap and bridge calldata by @rainbow-me/swaps.
  static let referrer = "native-app"
  /// functions of `INITIAL_SLIDER_PROGRESS` (systems/funding/constants.ts:17).
  static let initialSliderProgress = 0.25
  /// polymarket/constants.ts:80-82.
  static let accent = Color(hex: 0xC55DE7)
  static let backgroundDark = Color(hex: 0x0C060D)
  static let backgroundLight = Color(hex: 0xF5F5F7)

  static func isUSDC(_ address: String, chainID: Int) -> Bool {
    chainID == polygonChainID && address.lowercased() == usdcAddress.lowercased()
  }
}

// MARK: - Quote result

/// `@rainbow-me/swaps` cross-chain quote fields not modelled by `SwapQuote`: `routes[].recipient` and `userTxs[]`.
/// Used for `crosschainQuoteTargetsRecipient` (__swaps__/utils/quotes.ts:47-55) and `getCrosschainSwapDefaultGasLimit`
/// (raps/actions/crosschainSwap.ts:35).
struct PolymarketDepositRoutes: Decodable {
  struct Route: Decodable {
    struct UserTx: Decodable {
      struct GasFees: Decodable { let gasLimit: FlexibleString? }
      let recipient: String?
      let gasFees: GasFees?
    }
    let recipient: String?
    let userTxs: [UserTx]?
  }

  /// A JSON string or number, read as its decimal text.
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
enum PolymarketDepositPlan {
  case transfer(rawAmount: String)
  case swap(SwapQuote)
  case bridge(SwapQuote, routes: PolymarketDepositRoutes)

  /// Raw source-token amount spent.
  var sellAmount: String {
    switch self {
    case .transfer(let amount): amount
    case .swap(let quote), .bridge(let quote, _): quote.sellAmount
    }
  }

  /// Raw USDC.e quoted to arrive (quote.buyAmount; createAmountToReceiveStore.ts:98-100).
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

enum PolymarketDepositError: LocalizedError {
  case noQuote
  case quote(String)
  case invalidRoute
  case missingRecipient
  case noWallet
  case insufficientGas
  case unsupportedNetwork
  case invalidQuote
  case timedOut

  var errorDescription: String? {
    switch self {
    case .noQuote: L.t("perps.deposit.quote_error")
    case .quote(let message): message
    case .invalidRoute: L.t("perps.deposit.invalid_route_recipient_error")
    case .missingRecipient: L.t("perps.deposit.missing_recipient_error")
    case .noWallet: L.t("perps.deposit.no_wallet_connected")
    case .insufficientGas: L.t("perps.deposit.insufficient_gas")
    case .unsupportedNetwork: L.t("walletconnect.errors.request_unsupported_network")
    case .invalidQuote: L.t("perps.deposit.quote_error")
    case .timedOut: L.t("perps.deposit.unknown_execution_error")
    }
  }
}

// MARK: - Quote client

/// createDepositQuoteStore.ts createQuoteFetcher: synthetic transfer, same-chain quote, or cross-chain quote
/// (`refuel: true`) with `destReceiver` set to the Polymarket wallet.
struct PolymarketDepositQuoteClient {
  var baseURL = Env.swapBaseURL

  /// nil mirrors RN `null` (no amount / no quote); thrown errors mirror RN `throw new Error(result.message)`.
  func plan(owner: String, recipient: String, asset: WalletAsset, amount: Decimal) async throws -> PolymarketDepositPlan? {
    let raw = Units.baseUnits(amount, decimals: asset.decimals)
    guard raw != "0" else { return nil }
    let sellToken = asset.isNativeAsset ? SwapSigner.native : asset.address
    let crosschain = asset.chainId != PolymarketDepositConfig.polygonChainID

    if !crosschain, !asset.isNativeAsset, PolymarketDepositConfig.isUSDC(asset.address, chainID: asset.chainId) {
      return .transfer(rawAmount: raw)
    }

    let request = SwapQuoteRequest(
      chainId: asset.chainId, toChainId: PolymarketDepositConfig.polygonChainID, fromAddress: owner,
      sellTokenAddress: sellToken, buyTokenAddress: PolymarketDepositConfig.usdcAddress,
      sellAmount: raw, buyAmount: nil, slippage: PolymarketDepositConfig.quoteSlippage,
      destReceiver: recipient, feePercentageBasisPoints: PolymarketDepositConfig.feeBasisPoints, refuel: crosschain)
    let (data, _) = try await URLSession.shared.data(from: try request.url(baseURL: baseURL))
    try Task.checkCancellation()

    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    if object["error"] as? Bool == true {
      let message = object["message"] as? String ?? L.t("perps.deposit.quote_error")
      // sameChainQuote.ts / crosschainQuote.ts shouldSuppressQuoteError
      if message == "error parsing sellAmount" { return nil }
      throw PolymarketDepositError.quote(message)
    }
    guard object["sellAmount"] != nil, object["buyAmount"] != nil else { return nil }
    let quote = try JSONDecoder().decode(SwapQuote.self, from: data)

    guard quote.chainId == asset.chainId, quote.from.lowercased() == owner.lowercased(),
          quote.sellTokenAddress.lowercased() == sellToken.lowercased(),
          quote.buyTokenAddress.lowercased() == PolymarketDepositConfig.usdcAddress.lowercased(),
          quote.sellAmount == raw else { throw PolymarketDepositError.invalidQuote }

    if crosschain {
      // isCrosschainQuote: swapType must be cross-chain.
      guard quote.swapType == "cross-chain" else { return nil }
      let routes = try JSONDecoder().decode(PolymarketDepositRoutes.self, from: data)
      // fetchAndValidateCrosschainQuote: destReceiver must be targeted by every route.
      guard routes.targets(recipient) else { throw PolymarketDepositError.invalidRoute }
      guard let target = quote.to, AddressValidation.looksLikeAddress(target),
            target.lowercased() != "0x0000000000000000000000000000000000000000" else { throw PolymarketDepositError.invalidQuote }
      return .bridge(quote, routes: routes)
    }
    // sameChainQuote.ts: `{ ...result, swapType: SwapType.normal }`; wrap/unwrap can never produce USDC.e.
    guard quote.swapType != "wrap", quote.swapType != "unwrap" else { throw PolymarketDepositError.invalidQuote }
    return .swap(quote)
  }
}
