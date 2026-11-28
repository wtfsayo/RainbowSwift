// Port of src/notifications/settings/firebase.ts and src/notifications/tokens.ts
import Foundation
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseMessaging

extension Preference where Value == [String: Bool] {
  static var globalNotificationSettings: Self { Self(key: "globalNotificationSettings", defaultValue: [:]) }
}

extension Preference where Value == Bool {
  static var ownerNotifications: Self { Self(key: "notificationGroup.owner", defaultValue: true) }
  static var watcherNotifications: Self { Self(key: "notificationGroup.watcher", defaultValue: false) }
}

final class NotificationAppDelegate: NSObject, UIApplicationDelegate, MessagingDelegate, UNUserNotificationCenterDelegate {
  func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    if FirebaseApp.app() == nil, !Env.googleServiceAPIKey.isEmpty {
      let options = FirebaseOptions(googleAppID: Env.firebaseAppID, gcmSenderID: Env.firebaseSenderID)
      options.apiKey = Env.googleServiceAPIKey
      options.projectID = Env.firebaseProjectID
      FirebaseApp.configure(options: options)
    }
    if FirebaseApp.app() != nil { Messaging.messaging().delegate = self }
    Task { @MainActor in
      let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
      if status == .authorized || status == .provisional { application.registerForRemoteNotifications() }
    }
    return true
  }

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    if FirebaseApp.app() != nil { Messaging.messaging().apnsToken = deviceToken }
  }

  func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
    if let fcmToken { Preference<String>.rainbowFcmToken.set(fcmToken) }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let type = notification.request.content.userInfo["type"] as? String
    // RN useRainbowToastEnabled.ts forces toast delivery in tests.
    let toastsEnabled = AppEnvironment.isTest || ExperimentalFlags.isOn(.rainbowToasts)
      || RemoteConfigStore.shared.bool("rainbow_toasts_enabled")
    if type == "wc" || (type == "transaction" && toastsEnabled) {
      completionHandler([])
    } else {
      completionHandler([.banner, .sound, .list])
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let payload = response.notification.request.content.userInfo
    Task { @MainActor in
      NotificationHandler.shared.open(payload)
      completionHandler()
    }
  }
}

@MainActor final class NotificationHandler {
  static let shared = NotificationHandler()
  private weak var app: AppModel?
  private weak var router: AppRouter?
  private var deferred: [AnyHashable: Any]?

  func configure(app: AppModel, router: AppRouter) {
    self.app = app
    self.router = router
    walletReadinessChanged()
  }

  func walletReadinessChanged() {
    guard let app, app.onboardingComplete, app.account != nil, let payload = deferred else { return }
    deferred = nil
    open(payload)
  }

  func open(_ payload: [AnyHashable: Any]) {
    guard let app, let router, app.onboardingComplete, app.account != nil else {
      deferred = payload
      return
    }
    switch payload["type"] as? String {
    case "transaction":
      guard let address = payload["address"] as? String, !address.isEmpty,
            let hash = payload["hash"] as? String, !hash.isEmpty,
            let chain = payload["chain"] as? String, let chainID = Int(chain),
            let type = payload["transaction_type"] as? String, !type.isEmpty,
            let wallet = app.wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame }) else { return }
      if app.account?.address.caseInsensitiveCompare(address) != .orderedSame { app.select(wallet) }
      openActivity(router)
      Task {
        do {
          let response: NotificationTransactionResponse = try await PlatformClient().get(
            "/transactions/GetTransactionByHash",
            query: [
              URLQueryItem(name: "currency", value: NativeCurrency.selected.code.lowercased()),
              URLQueryItem(name: "hash", value: hash),
              URLQueryItem(name: "address", value: wallet.address),
              URLQueryItem(name: "chainIds", value: String(chainID))
            ]
          )
          // NotificationsHandler.tsx:137-150: the details open when the lookup completes, over whatever is current.
          guard let transaction = response.result else {
            Log.warn("[notifications] Transaction lookup returned no result")
            return
          }
          let network = BackendNetworksStore.currentNetworks.first { $0.id == chainID }
          // The completion is the latest navigation action: it supersedes routes still queued behind the overlay.
          router.notificationNavigationBegan()
          router.notificationOverlay.transaction = ActivityRowModel(source: .platform(PlatformActivityRowModel(transaction: transaction, network: network)))
        } catch PlatformAPIError.http(404, _) {
          Log.warn("[notifications] Transaction was not found")
        } catch {
          Log.error("[notifications] Failed to fetch transaction: \(error.localizedDescription)")
        }
      }
    case "marketing":
      Log.debug("[NotificationsHandler]: handling marketing notification")
      guard let route = payload["route"] as? String, !route.isEmpty else {
        Log.warn("[notifications] Marketing notification is missing a route")
        return
      }
      let propsString = payload["routeProps"] as? String ?? "{}"
      let props: [String: Any]
      do {
        guard let data = propsString.data(using: .utf8),
              let decoded = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
          Log.warn("[notifications] Invalid marketing route properties")
          return
        }
        props = decoded
      } catch {
        Log.error("[notifications] Invalid marketing route properties: \(error.localizedDescription)")
        return
      }
      guard let action = marketingRoutes[route] else { return }
      router.notificationNavigationBegan()
      if route == "PROFILE_SCREEN" {
        action(route, props, router)
      } else {
        router.dismissThen { [weak router] in
          guard let router else { return }
          action(route, props, router)
        }
      }
    case "wc":
      Log.debug("[NotificationsHandler]: handling wallet connect notification")
    default:
      Log.warn("[NotificationsHandler]: received unknown notification")
    }
  }

  private typealias MarketingAction = (String, [String: Any], AppRouter) -> Void

  private lazy var marketingRoutes: [String: MarketingAction] = {
    var routes: [String: MarketingAction] = [:]
    func add(_ names: [String], _ action: @escaping MarketingAction) {
      for name in names { routes[name] = action }
    }
    add(["STACK", "SWIPE_LAYOUT"]) { _, _, router in router.selectedTab = .wallet }
    add(["PROFILE_SCREEN"]) { [weak self] _, _, router in _ = self?.openActivity(router) }
    add(["WALLET_SCREEN"]) { _, _, router in router.sheet = nil; router.selectedTab = .wallet }
    add(["DISCOVER_SCREEN"]) { _, _, router in router.sheet = nil; router.selectedTab = .discover }
    add(["DAPP_BROWSER_SCREEN"]) { _, props, router in
      if let url = props["url"] as? String { BrowserStore.shared.open(url) }
      router.sheet = nil; router.selectedTab = .browser
    }
    add(["SPORTS_SCREEN"]) { _, _, router in router.sheet = nil; router.selectedTab = .sports }
    add(["APP_ICON_UNLOCK_SHEET"]) { _, props, router in
      guard let key = props["appIconKey"] as? String, let icon = SettingsAppIcon.all.first(where: { $0.id == key }) else { return }
      router.present(.iconUnlock(icon))
    }
    add(["QR_SCANNER_SCREEN"]) { _, _, router in router.selectedTab = .wallet; router.scannerRequested = true }
    add(["SEND_FLOW", "SEND_SHEET", "SEND_SHEET_NAVIGATOR"]) { _, props, router in
      let sendProps = props["params"] as? [String: Any] ?? props
      let asset = sendProps["asset"] as? [String: Any]
      router.presentSend(SendPrefill(recipient: sendProps["address"] as? String,
        assetAddress: asset?["address"] as? String, chainId: (asset?["chainId"] as? NSNumber)?.intValue,
        amount: (sendProps["nativeAmount"] as? String).flatMap { Decimal(string: $0) }))
    }
    add(["RECEIVE_MODAL"]) { _, _, router in router.present(.receive) }
    add(["CHANGE_WALLET_SHEET"]) { _, _, router in router.present(.changeWallet) }
    add(["SETTINGS_SHEET"]) { [weak self] _, props, router in
      if let screen = props["screen"] as? String {
        guard let settings = self?.settingsRoute(screen) else { return }
        router.presentSettings(settings)
      } else { router.presentSettings() }
    }
    for (key, _, destination) in Self.settingsRoutes {
      add([key]) { _, _, router in router.presentSettings(destination) }
    }
    add(["SWAP"]) { _, _, router in router.presentSwap(nil) }
    add(["RESTORE_SHEET", "CHOOSE_BACKUP_SHEET"]) { _, _, router in router.present(.restore) }
    add(["NOTIFICATION_PERMISSION_SCREEN"]) { _, _, router in router.present(.notificationPermission) }
    add(["WALLET_ERROR_SHEET"]) { _, _, router in router.present(.walletError) }
    add(["PROFILE_SHEET", "PROFILE_PREVIEW_SHEET"]) { route, props, router in
      guard let address = props["address"] as? String, !address.isEmpty else { return }
      router.present(.profile(address: address, isPreview: route == "PROFILE_PREVIEW_SHEET"))
    }
    add(["CASH_DEPOSIT_INTRO_PANEL"]) { _, _, router in router.present(.cash(initialScreen: .intro, showPaymentMethods: false)) }
    add(["CASH_DEPOSIT_SETUP_SCREEN"]) { _, _, router in router.present(.cash(initialScreen: .setup, showPaymentMethods: false)) }
    add(["CASH_SIGN_IN_SCREEN"]) { _, _, router in router.present(.cash(initialScreen: .signIn, showPaymentMethods: false)) }
    add(["CASH_PAYMENT_METHODS_SHEET"]) { _, _, router in router.present(.cash(initialScreen: .addCash, showPaymentMethods: true)) }
    add(["POLYMARKET_MARKET_DESCRIPTION_SHEET"]) { _, props, router in
      guard let description = props["description"] as? String else { return }
      router.present(.polymarketDescription(description))
    }
    add(["CONNECTED_DAPPS"]) { _, _, router in router.present(.connectedApps) }
    add(["IMPORT_OR_WATCH_WALLET_SHEET"]) { _, props, router in router.present(.importWallet(watch: (props["type"] as? String) == "watch")) }
    add(["ADD_WALLET_NAVIGATOR", "ADD_WALLET_SHEET"]) { _, _, router in router.present(.addWallet) }
    add(["CHOOSE_WALLET_GROUP"]) { _, _, router in router.present(.chooseWalletGroup) }
    add(["PAIR_HARDWARE_WALLET_NAVIGATOR", "PAIR_HARDWARE_WALLET_INTRO_SHEET"]) { _, _, router in router.present(.pairHardware) }
    add(["SPOT_PNL_EXCLUDED_TOKENS_SHEET"]) { _, _, router in router.present(.spotExcluded) }
    add(["LEARN_WEB_VIEW_SCREEN", "EXTERNAL_LINK_WARNING_SHEET"]) { route, props, router in
      guard let value = props["url"] as? String, let url = URL(string: value),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
      router.present(route == "LEARN_WEB_VIEW_SCREEN" ? .learn(url) : .externalLink(url))
    }
    add(["AIRDROPS_SHEET"]) { _, _, router in router.present(.airdrops) }
    add(["FIAT_ON_RAMP_SHEET"]) { _, _, router in router.present(.fiatOnRamp) }
    add(["ADD_CASH_SHEET"]) { _, _, router in router.present(.cash(initialScreen: nil, showPaymentMethods: false)) }
    add(["NO_NEED_WC_SHEET"]) { _, _, router in router.present(.noNeedWC) }
    add(["WALLET_CONNECT_REDIRECT_SHEET"]) { _, props, router in
      let notice: WalletConnectService.Notice
      switch props["type"] as? String {
      case "connect": notice = .connect
      case "sign": notice = .sign
      case "sign-canceled": notice = .signCanceled
      case "transaction": notice = .transaction
      case "transaction-canceled": notice = .transactionCanceled
      default: return
      }
      router.present(.wcNotice(notice))
    }
    add(["PERPS_NAVIGATOR", "PERPS_ACCOUNT_SCREEN"]) { _, _, router in router.present(.perps(nil)) }
    add(["PERPS_SEARCH_SCREEN"]) { _, props, router in router.present(.perps((props["type"] as? String) == "search" ? .search : .searchNewPosition)) }
    add(["PERPS_DEPOSIT_SCREEN"]) { _, _, router in router.present(.perps(.deposit)) }
    add(["PERPS_WITHDRAWAL_SCREEN"]) { _, _, router in router.present(.perps(.withdrawal)) }
    add(["PERPS_TRADE_HISTORY_SCREEN"]) { _, _, router in router.present(.perps(.history)) }
    add(["PERPS_EXPLAIN_SHEET"]) { _, _, router in router.present(.perps(.explain)) }
    add(["POLYMARKET_BROWSE_EVENTS_SCREEN", "POLYMARKET_NAVIGATOR"]) { _, _, router in router.present(.polymarket(page: .browse, destination: nil, category: nil, sportsScope: nil)) }
    add(["POLYMARKET_ACCOUNT_SCREEN"]) { _, _, router in router.present(.polymarket(page: .portfolio, destination: nil, category: nil, sportsScope: nil)) }
    add(["POLYMARKET_SEARCH_SCREEN"]) { _, _, router in router.present(.polymarket(page: .search, destination: nil, category: nil, sportsScope: nil)) }
    add(["POLYMARKET_DEPOSIT_SCREEN"]) { _, _, router in router.present(.polymarket(page: .browse, destination: .deposit, category: nil, sportsScope: nil)) }
    add(["POLYMARKET_WITHDRAWAL_SCREEN"]) { _, _, router in router.present(.polymarket(page: .browse, destination: .withdrawal, category: nil, sportsScope: nil)) }
    add(["POLYMARKET_EXPLAIN_SHEET"]) { _, _, router in router.present(.polymarket(page: .browse, destination: .explain, category: nil, sportsScope: nil)) }
    add(["POLYMARKET_EVENT_SCREEN"]) { _, props, router in
      guard let eventID = (props["eventId"] as? String) ?? (props["gameId"] as? String), !eventID.isEmpty else { return }
      router.present(.polymarket(page: .browse, destination: .event(eventID), category: nil, sportsScope: nil))
    }
    add(["RNBW_AIRDROP_SCREEN"]) { _, _, router in router.present(.rnbwAirdrop) }
    add(["RNBW_MEMBERSHIP_SCREEN", "RNBW_REWARDS_SCREEN"]) { _, _, router in router.sheet = nil; router.selectedTab = .rnbw }
    add(["RNBW_STAKING_SCREEN"]) { _, _, router in router.present(.staking) }
    add(["RNBW_REWARDS_CLAIM_SHEET"]) { _, _, router in router.present(.membership(.rewardsClaim)) }
    add(["RNBW_MEMBERSHIP_TIERS_SHEET"]) { _, _, router in router.present(.membership(.tiers)) }
    add(["RNBW_UNSTAKE_SHEET"]) { _, _, router in router.present(.membership(.unstake)) }
    add(["RNBW_STAKING_LEARN_SCREEN"]) { _, _, router in router.present(.membership(.stakingLearn)) }
    add(["RNBW_REWARDS_ESTIMATE_SHEET"]) { _, props, router in
      guard let amount = props["estimatedAmount"] as? String else { return }
      router.present(.rewardsEstimate(amount))
    }
    add(["REGISTER_ENS_NAVIGATOR", "ENS_INTRO_SHEET", "ENS_SEARCH_SHEET"]) { route, props, router in
      router.present(.registerENS(mode: route == "ENS_SEARCH_SHEET" ? "SEARCH" : props["mode"] as? String,
        name: props["ensName"] as? String, focus: props["autoFocusKey"] as? String,
        avatar: (props["externalAvatarUrl"] as? String).flatMap(URL.init(string:))))
    }
    return routes
  }()

  @discardableResult
  private func openActivity(_ router: AppRouter) -> Int {
    let generation = router.notificationNavigationBegan()
    // Activity is the newer action: earlier notification transaction details must not stay above it.
    router.notificationOverlay.transaction = nil
    let showSports = RainbowTab.showsSports
    if showSports {
      router.notificationOverlay.activityPresented = true
    } else {
      router.selectedTab = .activity
    }
    return generation
  }

  private static let settingsRoutes: [(String, String, SettingsRoute)] = [
    ("SETTINGS_SECTION", "SettingsSection", .root),
    ("SETTINGS_SECTION_APP_ICON", "AppIconSection", .appIcon),
    ("SETTINGS_SECTION_BACKUP", "BackupSection", .backupSection),
    ("SETTINGS_SECTION_CURRENCY", "CurrencySection", .currency),
    ("SETTINGS_SECTION_LANGUAGE", "LanguageSection", .language),
    ("SETTINGS_SECTION_NOTIFICATIONS", "NotificationsSection", .notifications),
    ("SETTINGS_SECTION_PRIVACY", "PrivacySection", .privacy),
    ("SETTINGS_SECTION_SUPPORT", "SupportSection", .support),
    ("SETTINGS_SECTION_SUPPORT_CATEGORY_PICKER", "SupportCategoryPickerView", .supportCategories)
  ]

  private func settingsRoute(_ screen: String) -> SettingsRoute? {
    Self.settingsRoutes.first { $0.0 == screen || $0.1 == screen }?.2
  }
}

private struct NotificationTransactionResponse: Decodable {
  let result: PlatformTransaction?
}

struct NotificationSubscriptionWallet: Encodable {
  let type: String
  let address: String
  let transaction_action_types: [String]
}

@MainActor enum NotificationSubscriptions {
  static let topics = ["sent", "received", "purchased", "sold", "minted", "swapped", "approvals", "other"]

  nonisolated static func key(_ wallet: Account, _ setting: String) -> String {
    "notifications.\(wallet.address.lowercased()).\(setting)"
  }

  static func value(_ wallet: Account, _ setting: String, overrides: [String: Bool] = [:]) -> Bool {
    let key = key(wallet, setting)
    return overrides[key] ?? (UserDefaults.standard.object(forKey: key) as? Bool ?? !wallet.isReadOnly)
  }

  static func payload(wallets: [Account], overrides: [String: Bool] = [:]) -> [NotificationSubscriptionWallet] {
    wallets.compactMap { wallet in
      guard value(wallet, "enabled", overrides: overrides) else { return nil }
      return NotificationSubscriptionWallet(
        type: wallet.isReadOnly ? "watcher" : "owner",
        address: wallet.address.lowercased(),
        transaction_action_types: topics.filter { value(wallet, $0, overrides: overrides) }
      )
    }
  }

  static func republish(wallets: [Account]) async throws {
    try await publish(wallets: payload(wallets: wallets))
  }

  static func publish(wallets: [NotificationSubscriptionWallet]) async throws {
    guard !Env.notificationsAPIKey.isEmpty else { throw URLError(.userAuthenticationRequired) }
    func refreshToken() async throws -> String {
      guard FirebaseApp.app() != nil else { throw URLError(.userAuthenticationRequired) }
      let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
      guard status == .authorized || status == .provisional else { throw URLError(.userAuthenticationRequired) }
      UIApplication.shared.registerForRemoteNotifications()
      let token = try await Messaging.messaging().token()
      guard !token.isEmpty else { throw URLError(.userAuthenticationRequired) }
      Preference<String>.rainbowFcmToken.set(token)
      return token
    }
    var token: String
    let savedToken = Preference<String>.rainbowFcmToken.value
    if !savedToken.isEmpty {
      token = savedToken
    } else {
      token = try await refreshToken()
    }
    // RN notifications/settings/constants.ts currently defines no global topics.
    let globalSettings = Preference<[String: Bool]>.globalNotificationSettings.value
    let marketingTopics = globalSettings.filter { $0.value }.map(\.key).sorted()
    struct Body: Encodable {
      let firebase_token: String
      let marketing_topics: [String]
      let wallets: [NotificationSubscriptionWallet]
    }
    var request = URLRequest(url: URL(string: "https://notifications.p.rainbow.me/api/v1/subscriptions")!)
    request.httpMethod = "PUT"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(Env.notificationsAPIKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try JSONEncoder().encode(Body(firebase_token: token, marketing_topics: marketingTopics, wallets: wallets))
    var (data, response) = try await URLSession.shared.data(for: request)
    // RN notifications/settings/firebase.ts retries this exact backend error.
    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode),
       String(data: data, encoding: .utf8)?.contains("failed to validate FCM token: invalid or expired FCM token") == true {
      token = try await refreshToken()
      request.httpBody = try JSONEncoder().encode(Body(firebase_token: token, marketing_topics: marketingTopics, wallets: wallets))
      (data, response) = try await URLSession.shared.data(for: request)
    }
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
  }
}
