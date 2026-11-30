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
    case polymarketAccount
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
    // Routes.ios.tsx:179-350; StackRouter.tsx:357-392 matches route names, not display ids or params.
    var id: String {
      switch self {
      case .send: "SendSheetNavigator"
      case .swap: "Swap"
      case .perps(.deposit): "PerpsDepositScreen"
      case .perps(.withdrawal): "PerpsWithdrawalScreen"
      case .perps(.history): "PerpsTradeHistoryScreen"
      case .perps(.explain): "PerpsExplainSheet"
      case .perps(.market): "PerpsDetailScreen"
      case .perps: "PerpsNavigator"
      case .polymarket(_, .deposit, _, _): "PolymarketDepositScreen"
      case .polymarket(_, .withdrawal, _, _): "PolymarketWithdrawalScreen"
      case .polymarket(_, .event, _, _): "PolymarketEventScreen"
      case .polymarket(_, .explain, _, _): "PolymarketExplainSheet"
      case .polymarket: "PolymarketNavigator"
      case .polymarketAccount: "PolymarketAccountScreen"
      case .membership(.tiers): "RnbwMembershipTiersSheet"
      case .membership(.unstake): "RnbwUnstakeSheet"
      case .membership(.stakingLearn): "RnbwStakingLearnScreen"
      case .membership(.rewardsClaim): "RnbwRewardsClaimSheet"
      case .membership: "RnbwMembershipScreen"
      case .cash(_, true): "CashPaymentMethodsSheet"
      case .cash(.intro, false): "CashDepositIntroPanel"
      case .cash(.setup, false): "CashDepositSetupScreen"
      case .cash(.signIn, false): "CashSignInScreen"
      case .cash(.fiatOnRamp, false): "FiatOnRampSheet"
      case .cash: "AddCashSheet"
      case .profile(_, true): "ProfilePreviewSheet"
      case .profile(_, false): "ProfileSheet"
      case .registerENS: "RegisterEnsNavigator"
      case .polymarketDescription: "PolymarketMarketDescriptionSheet"
      case .importWallet: "ImportOrWatchWalletSheet"
      case .learn: "LearnWebViewScreen"
      case .externalLink: "ExternalLinkWarningSheet"
      case .wcNotice: "WalletConnectRedirectSheet"
      case .rewardsEstimate: "RnbwRewardsEstimateSheet"
      case .iconUnlock: "AppIconUnlockSheet"
      case .settings: "SettingsSheet"
      case .receive: "ReceiveModal"
      case .changeWallet: "ChangeWalletSheet"
      case .activity: "ProfileScreen"
      case .connectedApps: "ConnectedDapps"
      case .noNeedWC: "NoNeedWCSheet"
      case .rewards: "RnbwRewardsScreen"
      case .staking: "RnbwStakingScreen"
      case .airdrops: "AirdropsSheet"
      case .rnbwAirdrop: "RnbwAirdropScreen"
      case .fiatOnRamp: "FiatOnRampSheet"
      case .restore: "RestoreSheet"
      case .notificationPermission: "NotificationPermissionScreen"
      case .walletError: "WalletErrorSheet"
      case .addWallet: "AddWalletNavigator"
      case .chooseWalletGroup: "ChooseWalletGroup"
      case .pairHardware: "PairHardwareWalletNavigator"
      case .spotExcluded: "SpotPnlExcludedTokensSheet"
      }
    }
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
      case .polymarket, .polymarketAccount: "polymarket-navigator"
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

  }

  private(set) var sheets: [Sheet] = []
  /// The focused root route; assigning nil dismisses only that route.
  var sheet: Sheet? {
    get { sheets.last }
    set {
      if let newValue { present(newValue) }
      else { dismissTop() }
    }
  }
  private var dismissingLevel: Int?
  private var isDismissingSheet: Bool { dismissingLevel != nil }

  func sheet(at level: Int) -> Sheet? {
    sheets.indices.contains(level) ? sheets[level] : nil
  }

  func dismissSheet(at level: Int, matching route: Sheet) {
    guard sheet(at: level) == route else { return }
    dismissingLevel = level
    sheets.removeSubrange(level...)
  }

  func dismissTop() {
    guard let route = sheet else { return }
    dismissSheet(at: sheets.count - 1, matching: route)
  }

  func dismissAll() {
    guard !sheets.isEmpty else { return }
    dismissingLevel = 0
    sheets.removeAll()
  }

  // StackRouter.tsx:357-392,402-424,451-465: navigate reuses the last matching route or pushes.
  private func navigate(_ route: Sheet) {
    if let index = sheets.lastIndex(of: route) {
      sheets.removeSubrange((index + 1)...)
      sheets[index] = route
    } else {
      sheets.append(route)
    }
  }

  // StackRouter.tsx:228-261: replace changes the focused route without preserving it.
  func replace(_ route: Sheet) {
    if dismissNotificationActivityThen({ self.replace(route) }) { return }
    switch route {
    case .send, .swap:
      guard allowsWalletAction() else { return }
    default: break
    }
    if sheets.isEmpty { sheets.append(route) }
    else { sheets[sheets.count - 1] = route }
  }

  let notificationOverlay = NotificationOverlayCoordinator()
  private let dismissal = SheetDismissal()

  /// Called once per notification that navigates (Activity or a marketing route): like a newer RN navigation action on
  /// the root stack, it supersedes handoffs still queued behind an older presentation or sheet dismissal.
  @discardableResult
  func notificationNavigationBegan() -> Int {
    let generation = notificationOverlay.navigationBegan()
    dismissal.cancel()
    return generation
  }

  private func dismissNotificationActivityThen(_ action: @escaping () -> Void) -> Bool {
    notificationOverlay.dismissThen(action)
  }


  func presentSettings(_ route: SettingsRoute = .root) {
    present(.settings(route))
  }
  func dismissThen(_ action: @escaping () -> Void) {
    if dismissNotificationActivityThen({ self.dismissThen(action) }) { return }
    guard sheet != nil || isDismissingSheet else { action(); return }
    dismissal.dismissThen(action) {
      if !isDismissingSheet { dismissTop() }
    }
  }


  func presentAfterDismiss(_ next: Sheet) {
    dismissThen {
      self.selectedTab = .wallet
      self.present(next)
    }
  }

  func sheetDidDismiss(at level: Int) {
    guard dismissingLevel == level else { return }
    dismissingLevel = nil
    dismissal.didDismiss()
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
    default: navigate(sheet)
    }
  }

  func presentSend(_ prefill: SendPrefill?) {
    if dismissNotificationActivityThen({ self.presentSend(prefill) }) { return }
    guard allowsWalletAction() else { return }
    navigate(.send(prefill))
  }


  func presentSwap(_ prefill: SwapPrefill?) {
    if dismissNotificationActivityThen({ self.presentSwap(prefill) }) { return }
    guard allowsWalletAction() else { return }
    navigate(.swap(prefill))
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
    if isCashEnabled {
      let screen = CashSetupSession.shared.initialScreen(requested: nil)
      navigate(.cash(initialScreen: screen, showPaymentMethods: false))
    } else {
      navigate(.fiatOnRamp)
    }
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
