import SwiftUI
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


/// App-level modal routes (RN `Routes.*` that any screen can navigate to). MainTabView presents them.
@MainActor
@Observable
final class AppRouter {
  private let app: AppModel

  init(app: AppModel) {
    self.app = app
  }

  enum Sheet: Identifiable, Equatable {
    case send(SendPrefill?), swap(SwapPrefill?)
    case perps(PerpsDestination?)
    case polymarket(page: PolymarketPage, destination: PolymarketDestination?, category: String?, sportsScope: String?)
    case membership(MembershipDestination?)
    case cash(initialScreen: CashFlowScreen.Screen?, showPaymentMethods: Bool)
    case registerENS(mode: String?, name: String?, focus: String?, avatar: URL?)
    case profile(address: String, isPreview: Bool), polymarketDescription(String)
    case importWallet(watch: Bool), learn(URL), externalLink(URL), wcNotice(WalletConnectService.Notice)
    case rewardsEstimate(String)
    case iconUnlock(SettingsAppIcon)
    case settings(SettingsRoute)
    case receive, changeWallet, activity, connectedApps, noNeedWC
    case rewards, staking, airdrops, rnbwAirdrop, fiatOnRamp
    case restore, notificationPermission, walletError, addWallet, chooseWalletGroup, pairHardware, spotExcluded
    var id: String { accessibilityIdentifier }
    static func == (lhs: Sheet, rhs: Sheet) -> Bool { lhs.id == rhs.id }

    /// Container ids the UI tests query.
    var accessibilityIdentifier: String {
      switch self {
      case .send: "send-sheet"
      case .receive: "receive-modal"
      case .changeWallet: "change-wallet-sheet"
      case .settings: "settings-sheet"
      case .activity: "activity-sheet-screen"
      case .swap: "swap-screen"
      case .perps: "perps-navigator"
      case .polymarket: "polymarket-navigator"
      case .rewards: "rnbw-rewards-screen"
      case .membership: "rnbw-membership-screen"
      case .staking: "rnbw-staking-screen"
      case .airdrops: "airdrops-sheet"
      case .rnbwAirdrop: "rnbw-airdrop-screen"
      case .connectedApps: "connected-apps-sheet"
      case .importWallet: "import-wallet-sheet"
      case .cash: "cash-flow"
      case .fiatOnRamp: "fiat-on-ramp-sheet"
      case .registerENS: "register-ens-navigator"
      case .rewardsEstimate: "rnbw-rewards-estimate-sheet"
      case .restore: "restore-sheet"
      case .notificationPermission: "notification-permission-screen"
      case .walletError: "wallet-error-sheet"
      case .polymarketDescription: "polymarket-market-description-sheet"
      case .profile: "profile-sheet"
      case .addWallet: "add-wallet-sheet"
      case .iconUnlock: "app-icon-unlock-sheet"
      case .chooseWalletGroup: "choose-wallet-group"
      case .pairHardware: "pair-hardware-wallet-navigator"
      case .learn: "learn-web-view-screen"
      case .spotExcluded: "spot-pnl-excluded-tokens-sheet"
      case .externalLink: "external-link-warning-sheet"
      case .wcNotice: "wallet-connect-redirect-sheet"
      case .noNeedWC: "wc-redirect-sheet"
      }
    }

    /// Native-stack screens in the source (pushed full screen) vs. sheets/panels. The wallet switcher and the cash
    /// panels are floating panels over a dimmed backdrop (change-wallet ListPanel, cash PanelSheet), drawn by the screen
    /// itself on a clear cover.
    var isFullScreen: Bool {
      switch self {
      case .swap, .perps, .polymarket, .rewards, .membership, .staking, .rnbwAirdrop, .changeWallet, .fiatOnRamp, .cash, .notificationPermission: true
      case .send, .receive, .settings, .airdrops, .activity, .connectedApps, .importWallet, .noNeedWC, .registerENS, .rewardsEstimate, .restore, .walletError, .polymarketDescription, .profile, .addWallet, .chooseWalletGroup, .pairHardware, .learn, .spotExcluded, .externalLink, .wcNotice, .iconUnlock: false
      }
    }
  }

  var sheet: Sheet?
  let notificationOverlay = NotificationOverlayCoordinator()
  private(set) var pendingAfterDismiss: Sheet?
  private var actionAfterDismiss: (() -> Void)?

  /// Called once per notification that navigates (Activity or a marketing route): like a newer RN navigation action on
  /// the root stack, it supersedes handoffs still queued behind an older presentation or sheet dismissal.
  @discardableResult
  func notificationNavigationBegan() -> Int {
    let generation = notificationOverlay.navigationBegan()
    actionAfterDismiss = nil
    pendingAfterDismiss = nil
    return generation
  }

  private func dismissNotificationActivityThen(_ action: @escaping () -> Void) -> Bool {
    notificationOverlay.dismissThen(action)
  }

  func presentSettingsAfterPrompt(_ route: SettingsRoute) {
    pendingAfterDismiss = .settings(route)
    if sheet != nil { sheet = nil }
  }

  func presentSettings(_ route: SettingsRoute = .root) {
    present(.settings(route))
  }
  func dismissThen(_ action: @escaping () -> Void) {
    if dismissNotificationActivityThen({ self.dismissThen(action) }) { return }
    guard sheet != nil else { action(); return }
    actionAfterDismiss = action
    pendingAfterDismiss = nil
    sheet = nil
  }


  func presentAfterDismiss(_ next: Sheet) {
    if dismissNotificationActivityThen({ self.presentAfterDismiss(next) }) { return }
    pendingAfterDismiss = next
    sheet = nil
  }

  func sheetDidDismiss() {
    if let action = actionAfterDismiss {
      actionAfterDismiss = nil
      action()
      return
    }
    if let next = pendingAfterDismiss {
      pendingAfterDismiss = nil
      selectedTab = .wallet
      present(next)
    }
  }
  var watchingAlertPresented = false
  var watchingAlertInSheet = false

  // watchingAlert.ts:6-20; navigateToSwaps.ts:38 and useAddCashRoute.ts:22 gate before presenting.
  func allowsWalletAction(inSheet: Bool = false, isReadOnly: Bool? = nil) -> Bool {
    guard isReadOnly ?? (app.account?.isReadOnly == true) else { return true }
    watchingAlertInSheet = inSheet
    watchingAlertPresented = true
    return false
  }
  func present(_ sheet: Sheet) {
    if dismissNotificationActivityThen({ self.present(sheet) }) { return }
    switch sheet {
    case .send(let prefill): presentSend(prefill)
    case .swap(let prefill): presentSwap(prefill)
    default: self.sheet = sheet
    }
  }

  func presentSend(_ prefill: SendPrefill?) {
    if dismissNotificationActivityThen({ self.presentSend(prefill) }) { return }
    guard allowsWalletAction() else { return }
    sheet = .send(prefill)
  }


  func presentSwap(_ prefill: SwapPrefill?) {
    if dismissNotificationActivityThen({ self.presentSwap(prefill) }) { return }
    guard allowsWalletAction() else { return }
    sheet = .swap(prefill)
  }


  func retrySwap(after generation: Int, prefill: SwapPrefill? = nil) {
    guard generation == notificationOverlay.generation else { return }
    dismissThen {
      guard generation == self.notificationOverlay.generation else { return }
      self.selectedTab = .wallet
      self.presentSwap(prefill)
    }
  }

  // useIsCashEnabled.ts: remote `cash_enabled` or the CASH experimental override.
  var isCashEnabled: Bool { RemoteConfigStore.shared.bool("cash_enabled") || ExperimentalFlags.isOn(.cash) }

  // useAddCashRoute.ts:20-27 gates the add-cash route before navigation.
  func presentBuy() {
    if dismissNotificationActivityThen({ self.presentBuy() }) { return }
    guard allowsWalletAction() else { return }
    sheet = isCashEnabled ? .cash(initialScreen: nil, showPaymentMethods: false) : .fiatOnRamp
  }

  /// SwipeNavigator focused route. Lives here (Observation) so the tab bar, the scene switcher and any screen that
  /// navigates to a tab route (e.g. "Discover more") all observe one value.
  var selectedTab: RainbowTab = .wallet {
    didSet {
      let destination = selectedTab
      if dismissNotificationActivityThen({ self.selectedTab = destination }) {
        selectedTab = oldValue
      }
    }
  }

  var scannerRequested = false
  enum PerpsDestination {
    case search, searchNewPosition, deposit, withdrawal, history, explain
    case market(PerpsMarket)
  }
  enum PolymarketPage { case browse, portfolio, search }
  enum PolymarketDestination { case deposit, withdrawal, event(String), explain }
  enum MembershipDestination { case tiers, unstake, stakingLearn, rewardsClaim }

  /// Bumped when the focused tab is pressed again (RN tabPress on the active route → scroll to top / reset).
  private(set) var reselections: [RainbowTab: Int] = [:]

  /// Tab press: focus `tab`, or signal a reselection when it is already focused.
  func press(_ tab: RainbowTab) {
    if tab == selectedTab { reselections[tab, default: 0] += 1 } else { selectedTab = tab }
  }
}
