import Foundation
import Observation

/// Send sheet params (RN Routes.SEND_SHEET params: address, asset, nativeAmount from scanner / asset sheet / deeplinks).
struct SendPrefill: Equatable {
  var recipient: String?
  var assetAddress: String?
  var chainId: Int?
  /// Token amount in display units (EIP-681 `value` already converted by the caller).
  var amount: Decimal?
}

/// App-level modal routes (RN `Routes.*` that any screen can navigate to). MainTabView presents them.
@Observable
final class AppRouter {
  enum Sheet: String, Identifiable {
    case send, receive, changeWallet, settings, swap
    case perps, polymarket, rewards, membership, staking, airdrops, rnbwAirdrop
    var id: String { rawValue }

    /// Container ids the UI tests query.
    var accessibilityIdentifier: String {
      switch self {
      case .send: "send-sheet"
      case .receive: "receive-modal"
      case .changeWallet: "change-wallet-sheet"
      case .settings: "settings-sheet"
      case .swap: "swap-screen"
      case .perps: "perps-navigator"
      case .polymarket: "polymarket-navigator"
      case .rewards: "rnbw-rewards-screen"
      case .membership: "rnbw-membership-screen"
      case .staking: "rnbw-staking-screen"
      case .airdrops: "airdrops-sheet"
      case .rnbwAirdrop: "rnbw-airdrop-screen"
      }
    }

    /// Native-stack screens in the source (pushed full screen) vs. sheets/panels.
    var isFullScreen: Bool {
      switch self {
      case .swap, .perps, .polymarket, .rewards, .membership, .staking, .rnbwAirdrop: true
      case .send, .receive, .changeWallet, .settings, .airdrops: false
      }
    }
  }

  var sheet: Sheet?
  /// Consumed by SendSheet when `.send` is presented; cleared on dismissal.
  private(set) var sendPrefill: SendPrefill?

  func present(_ sheet: Sheet) { self.sheet = sheet }

  func presentSend(_ prefill: SendPrefill?) {
    sendPrefill = prefill
    sheet = .send
  }

  func clearSendPrefill() { sendPrefill = nil }
}
