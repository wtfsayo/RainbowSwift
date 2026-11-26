import Foundation
import Observation

/// Send sheet params (RN Routes.SEND_SHEET params: address, asset, nativeAmount from scanner / asset sheet / deeplinks).
struct SendPrefill: Equatable {
  var recipient: String?
  var assetAddress: String?
  var chainId: Int?
  /// Token amount in display units (EIP-681 `value` already converted by the caller).
  var amount: Decimal?
  var nft: UniqueToken?

  static func == (lhs: SendPrefill, rhs: SendPrefill) -> Bool {
    lhs.recipient == rhs.recipient && lhs.assetAddress == rhs.assetAddress &&
      lhs.chainId == rhs.chainId && lhs.amount == rhs.amount && lhs.nft?.id == rhs.nft?.id
  }
}

/// Swap screen params (RN `navigateToSwaps({ inputAsset, outputAsset })` from the expanded asset sheet and other entry points).
struct SwapPrefill: Equatable {
  var inputAsset: WalletAsset?
  var outputAsset: WalletAsset?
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

  /// Consumed by SwapScreen when `.swap` is presented.
  private(set) var swapPrefill: SwapPrefill?

  func presentSwap(_ prefill: SwapPrefill?) {
    swapPrefill = prefill
    sheet = .swap
  }

  func clearSwapPrefill() { swapPrefill = nil }

  /// SwipeNavigator focused route. Lives here (Observation) so the tab bar, the scene switcher and any screen that
  /// navigates to a tab route (e.g. "Discover more") all observe one value.
  var selectedTab: RainbowTab = .wallet

  /// Bumped when the focused tab is pressed again (RN tabPress on the active route → scroll to top / reset).
  private(set) var reselections: [RainbowTab: Int] = [:]

  /// Tab press: focus `tab`, or signal a reselection when it is already focused.
  func press(_ tab: RainbowTab) {
    if tab == selectedTab { reselections[tab, default: 0] += 1 } else { selectedTab = tab }
  }
}
