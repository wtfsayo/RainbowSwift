// Port of src/features/polymarket/constants.ts
import Foundation

/// Trading constants. Source: rainbow/src/features/polymarket/constants.ts plus the contract configs inside
/// @polymarket/clob-client-v2 1.2.0 (config.ts MATIC_CONTRACTS) and @polymarket/builder-relayer-client 0.0.10 (config/index.ts POL).
enum PolymarketConfig {
  static let chainID = 137

  // constants.ts: RAINBOW_POLYMARKET_PROXY_URL = `${PLATFORM_BASE_URL}/v1/polymarket`
  static let proxyURL = Env.platformBaseURL + "/v1/polymarket"
  static let clobURL = proxyURL + "/clob"
  static let relayerURL = proxyURL + "/relayer"
  static let signingURL = proxyURL + "/sign"

  static let usdcAddress = "0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174"
  static let usdcDecimals = 6
  static let pusdAddress = "0xC011a7E12a19f7B1f670d46F03B03f3342E82DFB"
  static let pusdDecimals = 6

  static let positionManager = "0x006F54F7f9A22e0000CC2AB60031000000ae9fEF"
  static let exchangeV3 = "0xe3333700cA9d93003F00f0F71f8515005F6c00Aa"
  static let ctf = "0x4D97DCd97eC945f40cF65F87097ACe5EA0476045"
  static let ctfExchange = "0xE111180000d2663C0091e4f400237545B87B996B"
  static let negRiskCtfExchange = "0xe2222d279d744050d28e00520010520000310F59"
  static let negRiskAdapter = "0xd91E80cF2E7be2e162c6513ceD06f1dD0dA35296"

  static let collateralOnramp = "0x93070a847efEf7F70739046A929D47a521F5B8ee"
  static let collateralOfframp = "0x2957922Eb93258b93368531d39fAcCA3B4dC5854"

  static let depositWalletFactory = "0x00000000000Fb5C9ADea0298D729A0CB3823Cc07"
  static let depositWalletImplementation = "0x58CA52ebe0DadfdF531Cde7062e76746de4Db1eB"
  static let safeFactory = "0xaacFeEa03eb1561C4e67d661e40682Bd20E3541b"
  static let safeMultisend = "0xA238CBeb142c10Ef7Ad8442C6D1f9E89e07e7761"

  static let rainbowFeeRecipient = "0x757758506d6a4F8a433F8BECaFd52545f9Cb050a"
  static let builderCode = "0xabce5abdc189cba6fb85edb9170e3e6e41607e946b06d112b7f87e2f2977020c"

  /// polymarketOrderExecution.ts DELAYED_ORDER_SLIPPAGE_USD.
  static let delayedOrderSlippageUsd = "0.01"
  /// polymarketOrderExecution.ts FILL_VISIBILITY_GRACE (2 s).
  static let fillVisibilityGrace: TimeInterval = 2
  /// relayExecution / polymarketWallet.ts: "magic number from the Polymarket team. <= 600 causes problems with the relayer."
  static let depositWalletBatchDeadlineSeconds = 900
  /// confirmation.ts CONFIRMATION_TIMEOUT (1 minute).
  static let confirmationTimeout: TimeInterval = 60
}

enum PolymarketWalletKind: String, Sendable {
  case safe
  case depositWallet
}

/// RN `PolymarketWalletDescriptor` (polymarketWalletKindStore.ts): the proxy wallet that holds funds and positions.
struct PolymarketWalletDescriptor: Equatable, Sendable {
  typealias Kind = PolymarketWalletKind

  /// EIP-55 address of the Safe or deposit wallet (the CLOB funder / order maker).
  let address: String
  let kind: Kind
  /// EIP-55 address of the EOA that owns and signs for the wallet.
  let owner: String

  /// clob-client-v2 SignatureTypeV2: POLY_GNOSIS_SAFE = 2, POLY_1271 = 3.
  var signatureType: Int { kind == .safe ? 2 : 3 }
}

/// One call in a relayed batch (RN `SafeTransaction` with operation Call).
struct PolymarketCall: Equatable, Sendable {
  let to: String
  /// 0x-prefixed calldata.
  let data: String
  /// Decimal wei value; the relayer paths RN uses always send "0".
  let value: String

  init(to: String, data: String, value: String = "0") {
    self.to = to
    self.data = data
    self.value = value
  }
}

enum PolymarketMarketVersion: String, Sendable {
  case v1
  case v2
}

enum PolymarketSide: String, Sendable {
  case buy = "BUY"
  case sell = "SELL"

  var orderValue: Int { self == .buy ? 0 : 1 }
}
