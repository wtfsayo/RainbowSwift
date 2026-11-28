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

/// Swap screen params (RN `navigateToSwaps({ inputAsset, outputAsset })` from the expanded asset sheet and other entry points).
struct SwapPrefill: Equatable {
  var inputAsset: WalletAsset?
  var outputAsset: WalletAsset?
}

/// App-level modal routes (RN `Routes.*` that any screen can navigate to). MainTabView presents them.
@Observable
final class AppRouter {
  enum Sheet: String, Identifiable {
    case send, receive, changeWallet, settings, swap, activity, connectedApps, importWallet, noNeedWC
    case perps, polymarket, rewards, membership, staking, airdrops, rnbwAirdrop, cash, fiatOnRamp, registerENS, rewardsEstimate
    case restore, notificationPermission, walletError, polymarketDescription, profile, addWallet, chooseWalletGroup, pairHardware, learn, spotExcluded, externalLink, wcNotice
    var id: String { rawValue }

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
      case .send, .receive, .settings, .airdrops, .activity, .connectedApps, .importWallet, .noNeedWC, .registerENS, .rewardsEstimate, .restore, .walletError, .polymarketDescription, .profile, .addWallet, .chooseWalletGroup, .pairHardware, .learn, .spotExcluded, .externalLink, .wcNotice: false
      }
    }
  }

  var sheet: Sheet?
  var polymarketDescription = ""
  var cashInitialScreen: CashFlowScreen.Screen?
  var cashShowPaymentMethods = false
  var notificationProfileAddress = ""
  var learnURL: URL?
  var notificationWCNotice: WalletConnectService.Notice?
  var notificationIconKey: String?
  var importWalletWatch = false
  var notificationProfilePreview = false
  var notificationENSMode: String?
  var notificationENSName: String?
  var notificationENSFocus: String?
  var notificationENSAvatar: URL?
  var notificationTransaction: ActivityRowModel?
  var notificationActivityPresented = false
  private(set) var notificationGeneration = 0
  private(set) var pendingAfterDismiss: Sheet?
  private var actionAfterDismiss: (() -> Void)?
  /// The Activity overlay presentation (by generation) whose dismissal is animating, and the navigation queued behind it.
  private var dismissingNotificationGeneration: Int?
  private var actionsAfterNotificationActivity: [() -> Void] = []

  /// Called once per notification that navigates (Activity or a marketing route): like a newer RN navigation action on
  /// the root stack, it supersedes handoffs still queued behind an older presentation or sheet dismissal.
  @discardableResult
  func notificationNavigationBegan() -> Int {
    notificationGeneration += 1
    dismissingNotificationGeneration = nil
    actionsAfterNotificationActivity.removeAll()
    actionAfterDismiss = nil
    pendingAfterDismiss = nil
    return notificationGeneration
  }

  /// RN pushes these routes on the same root stack as the activity sheet; the port's overlay window must go first.
  private func dismissNotificationActivityThen(_ action: @escaping () -> Void) -> Bool {
    let generation = notificationGeneration
    if dismissingNotificationGeneration == generation {
      actionsAfterNotificationActivity.append(action)
      return true
    }
    // The notification's transaction details cover sits in the same overlay window: it goes too.
    guard notificationActivityPresented || notificationTransaction != nil else { return false }
    dismissingNotificationGeneration = generation
    actionsAfterNotificationActivity = [action]
    withAnimation(.spring(response: 0.3, dampingFraction: 1), completionCriteria: .removed) {
      notificationActivityPresented = false
      notificationTransaction = nil
    } completion: { [self] in
      // A newer notification superseded this presentation; its own dismissal owns the queue now.
      guard dismissingNotificationGeneration == generation else { return }
      dismissingNotificationGeneration = nil
      let actions = actionsAfterNotificationActivity
      actionsAfterNotificationActivity.removeAll()
      actions.forEach { $0() }
    }
    return true
  }
  private(set) var settingsRoute: SettingsRoute = .root

  func presentSettingsAfterPrompt(_ route: SettingsRoute) {
    settingsRoute = route
    pendingAfterDismiss = .settings
    if sheet != nil { sheet = nil }
  }

  func presentSettings(_ route: SettingsRoute = .root) {
    settingsRoute = route
    present(.settings)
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
    cashInitialScreen = nil
    cashShowPaymentMethods = false
    importWalletWatch = false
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
  var isReadOnlyWallet = false
  var watchingAlertPresented = false
  var watchingAlertInSheet = false

  // watchingAlert.ts:6-20; navigateToSwaps.ts:38 and useAddCashRoute.ts:22 gate before presenting.
  func allowsWalletAction(inSheet: Bool = false, isReadOnly: Bool? = nil) -> Bool {
    guard isReadOnly ?? isReadOnlyWallet else { return true }
    watchingAlertInSheet = inSheet
    watchingAlertPresented = true
    return false
  }
  /// Consumed by SendSheet when `.send` is presented; cleared on dismissal.
  private(set) var sendPrefill: SendPrefill?

  func present(_ sheet: Sheet) {
    if dismissNotificationActivityThen({ self.present(sheet) }) { return }
    switch sheet {
    case .send: presentSend(nil)
    case .swap: presentSwap(nil)
    default: self.sheet = sheet
    }
  }

  func presentSend(_ prefill: SendPrefill?) {
    if dismissNotificationActivityThen({ self.presentSend(prefill) }) { return }
    guard allowsWalletAction() else { return }
    sendPrefill = prefill
    sheet = .send
  }

  func clearSendPrefill() { sendPrefill = nil }

  /// Consumed by SwapScreen when `.swap` is presented.
  private(set) var swapPrefill: SwapPrefill?

  func presentSwap(_ prefill: SwapPrefill?) {
    if dismissNotificationActivityThen({ self.presentSwap(prefill) }) { return }
    guard allowsWalletAction() else { return }
    swapPrefill = prefill
    sheet = .swap
  }

  func clearSwapPrefill() { swapPrefill = nil }

  func retrySwap(after generation: Int, prefill: SwapPrefill? = nil) {
    guard generation == notificationGeneration else { return }
    dismissThen {
      guard generation == self.notificationGeneration else { return }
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
    sheet = isCashEnabled ? .cash : .fiatOnRamp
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

  var discoverSearchRequest = 0
  var scannerRequested = false
  enum PerpsDestination {
    case search, searchNewPosition, deposit, withdrawal, history, explain
    case market(PerpsMarket)
  }
  var perpsDestination: PerpsDestination?
  enum PolymarketPage { case browse, portfolio, search }
  var polymarketInitialPage: PolymarketPage = .browse
  enum PolymarketDestination { case deposit, withdrawal, event(String), explain }
  var polymarketDestination: PolymarketDestination?
  enum MembershipDestination { case tiers, unstake, stakingLearn, rewardsClaim }
  var rewardsEstimatedAmount: String = "0"
  var membershipDestination: MembershipDestination?
  var polymarketCategory: String?
  var polymarketSportsScope: String?

  /// Bumped when the focused tab is pressed again (RN tabPress on the active route → scroll to top / reset).
  private(set) var reselections: [RainbowTab: Int] = [:]

  /// Tab press: focus `tab`, or signal a reselection when it is already focused.
  func press(_ tab: RainbowTab) {
    if tab == selectedTab { reselections[tab, default: 0] += 1 } else { selectedTab = tab }
  }
}
