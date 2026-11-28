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
          router.notificationTransaction = ActivityRowModel(source: .platform(PlatformActivityRowModel(transaction: transaction, network: network)))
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
      guard Self.marketingRoutes.contains(route) else { return }
      router.notificationNavigationBegan()
      if route == "PROFILE_SCREEN" {
        navigate(route, props: props, router: router)
      } else {
        router.dismissThen { [weak self, weak router] in
          guard let self, let router else { return }
          self.navigate(route, props: props, router: router)
        }
      }
    case "wc":
      Log.debug("[NotificationsHandler]: handling wallet connect notification")
    default:
      Log.warn("[NotificationsHandler]: received unknown notification")
    }
  }

  private static let marketingRoutes: Set<String> = [
    "STACK", "SWIPE_LAYOUT", "PROFILE_SCREEN", "WALLET_SCREEN", "DISCOVER_SCREEN", "DAPP_BROWSER_SCREEN", "SPORTS_SCREEN", "QR_SCANNER_SCREEN",
    "SEND_FLOW", "SEND_SHEET", "SEND_SHEET_NAVIGATOR", "RECEIVE_MODAL", "CHANGE_WALLET_SHEET",
    "SETTINGS_SHEET", "SETTINGS_SECTION", "SETTINGS_SECTION_APP_ICON", "SETTINGS_SECTION_BACKUP",
    "SETTINGS_SECTION_CURRENCY", "SETTINGS_SECTION_LANGUAGE", "SETTINGS_SECTION_NOTIFICATIONS",
    "SETTINGS_SECTION_PRIVACY", "SETTINGS_SECTION_SUPPORT", "SETTINGS_SECTION_SUPPORT_CATEGORY_PICKER",
    "SWAP", "CONNECTED_DAPPS", "IMPORT_OR_WATCH_WALLET_SHEET", "ADD_WALLET_NAVIGATOR", "ADD_WALLET_SHEET",
    "CHOOSE_WALLET_GROUP", "PAIR_HARDWARE_WALLET_NAVIGATOR", "PAIR_HARDWARE_WALLET_INTRO_SHEET",
    "LEARN_WEB_VIEW_SCREEN", "EXTERNAL_LINK_WARNING_SHEET", "SPOT_PNL_EXCLUDED_TOKENS_SHEET", "CHOOSE_BACKUP_SHEET", "APP_ICON_UNLOCK_SHEET",
    "AIRDROPS_SHEET", "FIAT_ON_RAMP_SHEET", "ADD_CASH_SHEET", "NO_NEED_WC_SHEET",
    "RESTORE_SHEET", "NOTIFICATION_PERMISSION_SCREEN", "WALLET_ERROR_SHEET", "POLYMARKET_MARKET_DESCRIPTION_SHEET",
    "CASH_DEPOSIT_INTRO_PANEL", "CASH_DEPOSIT_SETUP_SCREEN", "CASH_SIGN_IN_SCREEN", "CASH_PAYMENT_METHODS_SHEET",
    "PROFILE_SHEET", "PROFILE_PREVIEW_SHEET",
    "WALLET_CONNECT_REDIRECT_SHEET", "PERPS_NAVIGATOR", "PERPS_SEARCH_SCREEN", "PERPS_ACCOUNT_SCREEN",
    "PERPS_DEPOSIT_SCREEN", "PERPS_WITHDRAWAL_SCREEN", "PERPS_TRADE_HISTORY_SCREEN", "PERPS_EXPLAIN_SHEET",
    "POLYMARKET_BROWSE_EVENTS_SCREEN", "POLYMARKET_ACCOUNT_SCREEN", "POLYMARKET_SEARCH_SCREEN",
    "POLYMARKET_DEPOSIT_SCREEN", "POLYMARKET_WITHDRAWAL_SCREEN", "POLYMARKET_EXPLAIN_SHEET",
    "POLYMARKET_EVENT_SCREEN", "POLYMARKET_NAVIGATOR", "RNBW_AIRDROP_SCREEN", "RNBW_MEMBERSHIP_SCREEN",
    "RNBW_REWARDS_SCREEN", "RNBW_STAKING_SCREEN", "RNBW_REWARDS_CLAIM_SHEET",
    "RNBW_MEMBERSHIP_TIERS_SHEET", "RNBW_UNSTAKE_SHEET", "RNBW_STAKING_LEARN_SCREEN",
    "RNBW_REWARDS_ESTIMATE_SHEET", "REGISTER_ENS_NAVIGATOR", "ENS_INTRO_SHEET", "ENS_SEARCH_SHEET"
  ]

  private func navigate(_ route: String, props: [String: Any], router: AppRouter) {
    switch route {
    case "STACK", "SWIPE_LAYOUT": router.selectedTab = .wallet
    case "PROFILE_SCREEN": openActivity(router)
    case "WALLET_SCREEN": router.sheet = nil; router.selectedTab = .wallet
    case "DISCOVER_SCREEN": router.sheet = nil; router.selectedTab = .discover
    case "DAPP_BROWSER_SCREEN":
      if let url = props["url"] as? String { BrowserStore.shared.open(url) }
      router.sheet = nil; router.selectedTab = .browser
    case "SPORTS_SCREEN": router.sheet = nil; router.selectedTab = .sports
    case "APP_ICON_UNLOCK_SHEET":
      guard let key = props["appIconKey"] as? String, SettingsAppIcon.all.contains(where: { $0.id == key }) else { return }
      router.notificationIconKey = key
    case "QR_SCANNER_SCREEN":
      router.selectedTab = .wallet
      router.scannerRequested = true
    case "SEND_FLOW", "SEND_SHEET", "SEND_SHEET_NAVIGATOR":
      let sendProps = props["params"] as? [String: Any] ?? props
      let asset = sendProps["asset"] as? [String: Any]
      router.presentSend(SendPrefill(
        recipient: sendProps["address"] as? String,
        assetAddress: asset?["address"] as? String,
        chainId: (asset?["chainId"] as? NSNumber)?.intValue,
        amount: (sendProps["nativeAmount"] as? String).flatMap { Decimal(string: $0) }
      ))
    case "RECEIVE_MODAL": router.present(.receive)
    case "CHANGE_WALLET_SHEET": router.present(.changeWallet)
    case "SETTINGS_SHEET":
      if let screen = props["screen"] as? String {
        guard let settings = settingsRoute(screen) else { return }
        router.presentSettings(settings)
      } else {
        router.presentSettings()
      }
    case "SETTINGS_SECTION", "SETTINGS_SECTION_APP_ICON", "SETTINGS_SECTION_BACKUP",
         "SETTINGS_SECTION_CURRENCY", "SETTINGS_SECTION_LANGUAGE", "SETTINGS_SECTION_NOTIFICATIONS",
         "SETTINGS_SECTION_PRIVACY", "SETTINGS_SECTION_SUPPORT", "SETTINGS_SECTION_SUPPORT_CATEGORY_PICKER":
      if let settings = settingsRoute(route) { router.presentSettings(settings) }
    case "SWAP": router.presentSwap(nil)
    case "RESTORE_SHEET": router.present(.restore)
    case "NOTIFICATION_PERMISSION_SCREEN": router.present(.notificationPermission)
    case "WALLET_ERROR_SHEET": router.present(.walletError)
    case "PROFILE_SHEET", "PROFILE_PREVIEW_SHEET":
      guard let address = props["address"] as? String, !address.isEmpty else { return }
      router.notificationProfileAddress = address
      router.notificationProfilePreview = route == "PROFILE_PREVIEW_SHEET"
      router.present(.profile)
    case "CASH_DEPOSIT_INTRO_PANEL": router.cashInitialScreen = .intro; router.present(.cash)
    case "CASH_DEPOSIT_SETUP_SCREEN": router.cashInitialScreen = .setup; router.present(.cash)
    case "CASH_SIGN_IN_SCREEN": router.cashInitialScreen = .signIn; router.present(.cash)
    case "CASH_PAYMENT_METHODS_SHEET":
      router.cashInitialScreen = .addCash
      router.cashShowPaymentMethods = true
      router.present(.cash)
    case "POLYMARKET_MARKET_DESCRIPTION_SHEET":
      guard let description = props["description"] as? String else { return }
      router.polymarketDescription = description
      router.present(.polymarketDescription)
    case "CONNECTED_DAPPS": router.present(.connectedApps)
    case "IMPORT_OR_WATCH_WALLET_SHEET":
      router.importWalletWatch = (props["type"] as? String) == "watch"
      router.present(.importWallet)
    case "ADD_WALLET_NAVIGATOR", "ADD_WALLET_SHEET": router.present(.addWallet)
    case "CHOOSE_WALLET_GROUP": router.present(.chooseWalletGroup)
    case "PAIR_HARDWARE_WALLET_NAVIGATOR", "PAIR_HARDWARE_WALLET_INTRO_SHEET": router.present(.pairHardware)
    case "CHOOSE_BACKUP_SHEET": router.present(.restore)
    case "SPOT_PNL_EXCLUDED_TOKENS_SHEET": router.present(.spotExcluded)
    case "LEARN_WEB_VIEW_SCREEN", "EXTERNAL_LINK_WARNING_SHEET":
      guard let value = props["url"] as? String, let url = URL(string: value),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
      router.learnURL = url
      router.present(route == "LEARN_WEB_VIEW_SCREEN" ? .learn : .externalLink)
    case "AIRDROPS_SHEET": router.present(.airdrops)
    case "FIAT_ON_RAMP_SHEET": router.present(.fiatOnRamp)
    case "ADD_CASH_SHEET": router.present(.cash)
    case "NO_NEED_WC_SHEET": router.present(.noNeedWC)
    case "WALLET_CONNECT_REDIRECT_SHEET":
      switch props["type"] as? String {
      case "connect": router.notificationWCNotice = .connect
      case "sign": router.notificationWCNotice = .sign
      case "sign-canceled": router.notificationWCNotice = .signCanceled
      case "transaction": router.notificationWCNotice = .transaction
      case "transaction-canceled": router.notificationWCNotice = .transactionCanceled
      default: return
      }
      router.present(.wcNotice)
    case "PERPS_NAVIGATOR": router.present(.perps)
    case "PERPS_SEARCH_SCREEN":
      router.perpsDestination = (props["type"] as? String) == "search" ? .search : .searchNewPosition
      router.present(.perps)
    case "PERPS_ACCOUNT_SCREEN": router.present(.perps)
    case "PERPS_DEPOSIT_SCREEN": router.perpsDestination = .deposit; router.present(.perps)
    case "PERPS_WITHDRAWAL_SCREEN": router.perpsDestination = .withdrawal; router.present(.perps)
    case "PERPS_TRADE_HISTORY_SCREEN": router.perpsDestination = .history; router.present(.perps)
    case "PERPS_EXPLAIN_SHEET": router.perpsDestination = .explain; router.present(.perps)
    case "POLYMARKET_BROWSE_EVENTS_SCREEN": router.polymarketInitialPage = .browse; router.present(.polymarket)
    case "POLYMARKET_ACCOUNT_SCREEN": router.polymarketInitialPage = .portfolio; router.present(.polymarket)
    case "POLYMARKET_SEARCH_SCREEN": router.polymarketInitialPage = .search; router.present(.polymarket)
    case "POLYMARKET_DEPOSIT_SCREEN": router.polymarketDestination = .deposit; router.present(.polymarket)
    case "POLYMARKET_WITHDRAWAL_SCREEN": router.polymarketDestination = .withdrawal; router.present(.polymarket)
    case "POLYMARKET_EXPLAIN_SHEET": router.polymarketDestination = .explain; router.present(.polymarket)
    case "POLYMARKET_EVENT_SCREEN":
      guard let eventID = (props["eventId"] as? String) ?? (props["gameId"] as? String), !eventID.isEmpty else { return }
      router.polymarketDestination = .event(eventID); router.present(.polymarket)
    case "POLYMARKET_NAVIGATOR": router.present(.polymarket)
    case "RNBW_AIRDROP_SCREEN": router.present(.rnbwAirdrop)
    case "RNBW_MEMBERSHIP_SCREEN", "RNBW_REWARDS_SCREEN": router.sheet = nil; router.selectedTab = .rnbw
    case "RNBW_STAKING_SCREEN": router.present(.staking)
    case "RNBW_REWARDS_CLAIM_SHEET": router.membershipDestination = .rewardsClaim; router.present(.membership)
    case "RNBW_MEMBERSHIP_TIERS_SHEET": router.membershipDestination = .tiers; router.present(.membership)
    case "RNBW_UNSTAKE_SHEET": router.membershipDestination = .unstake; router.present(.membership)
    case "RNBW_STAKING_LEARN_SCREEN": router.membershipDestination = .stakingLearn; router.present(.membership)
    case "RNBW_REWARDS_ESTIMATE_SHEET":
      guard let amount = props["estimatedAmount"] as? String else { return }
      router.rewardsEstimatedAmount = amount; router.present(.rewardsEstimate)
    case "REGISTER_ENS_NAVIGATOR", "ENS_INTRO_SHEET", "ENS_SEARCH_SHEET":
      router.notificationENSMode = route == "ENS_SEARCH_SHEET" ? "SEARCH" : props["mode"] as? String
      router.notificationENSName = props["ensName"] as? String
      router.notificationENSFocus = props["autoFocusKey"] as? String
      router.notificationENSAvatar = (props["externalAvatarUrl"] as? String).flatMap(URL.init(string:))
      router.present(.registerENS)
    default: break
    }
  }

  @discardableResult
  private func openActivity(_ router: AppRouter) -> Int {
    let generation = router.notificationNavigationBegan()
    // Activity is the newer action: earlier notification transaction details must not stay above it.
    router.notificationTransaction = nil
    let showSports = RainbowTab.showsSports
    if showSports {
      router.notificationActivityPresented = true
    } else {
      router.selectedTab = .activity
    }
    return generation
  }

  private func settingsRoute(_ screen: String) -> SettingsRoute? {
    switch screen {
    case "SETTINGS_SECTION", "SettingsSection": .root
    case "SETTINGS_SECTION_APP_ICON", "AppIconSection": .appIcon
    case "SETTINGS_SECTION_BACKUP", "BackupSection": .backupSection
    case "SETTINGS_SECTION_CURRENCY", "CurrencySection": .currency
    case "SETTINGS_SECTION_LANGUAGE", "LanguageSection": .language
    case "SETTINGS_SECTION_NOTIFICATIONS", "NotificationsSection": .notifications
    case "SETTINGS_SECTION_PRIVACY", "PrivacySection": .privacy
    case "SETTINGS_SECTION_SUPPORT", "SupportSection": .support
    case "SETTINGS_SECTION_SUPPORT_CATEGORY_PICKER", "SupportCategoryPickerView": .supportCategories
    default: nil
    }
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

  static func key(_ wallet: Account, _ setting: String) -> String {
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
