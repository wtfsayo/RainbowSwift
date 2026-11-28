// Port of src/notifications/settings/firebase.ts and src/notifications/tokens.ts
import Foundation
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseMessaging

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
    if let fcmToken { UserDefaults.standard.set(fcmToken, forKey: "rainbowFcmToken") }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let type = notification.request.content.userInfo["type"] as? String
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
      router.sheet = nil
      router.selectedTab = .activity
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
          guard let transaction = response.result else { return }
          let network = (try? BackendNetworksClient.bundledNetworks())?.first { $0.id == chainID }
          router.notificationTransaction = ActivityRowModel(source: .platform(PlatformActivityRowModel(transaction: transaction, network: network)))
        } catch PlatformAPIError.http(404, _) {
          return
        } catch {
          Log.error("[notifications] Failed to fetch transaction: \(error.localizedDescription)")
        }
      }
    case "marketing":
      Log.debug("[NotificationsHandler]: handling marketing notification")
      guard let route = payload["route"] as? String, !route.isEmpty else { return }
      let propsString = payload["routeProps"] as? String ?? "{}"
      guard let propsData = propsString.data(using: .utf8),
            let props = try? JSONSerialization.jsonObject(with: propsData) as? [String: Any] else { return }
      navigate(route, props: props, router: router)
    case "wc":
      Log.debug("[NotificationsHandler]: handling wallet connect notification")
    default:
      Log.warn("[NotificationsHandler]: received unknown notification")
    }
  }

  private func navigate(_ route: String, props: [String: Any], router: AppRouter) {
    switch route {
    case "PROFILE_SCREEN": router.sheet = nil; router.selectedTab = .activity
    case "WALLET_SCREEN": router.sheet = nil; router.selectedTab = .wallet
    case "DISCOVER_SCREEN": router.sheet = nil; router.selectedTab = .discover
    case "DAPP_BROWSER", "DAPP_BROWSER_SCREEN": router.sheet = nil; router.selectedTab = .browser
    case "SPORTS_SCREEN": router.sheet = nil; router.selectedTab = .sports
    case "SEND_FLOW", "SEND_SHEET", "SEND_SHEET_NAVIGATOR":
      router.presentSend(SendPrefill(recipient: props["address"] as? String))
    case "RECEIVE_MODAL": router.present(.receive)
    case "CHANGE_WALLET_SHEET", "CHANGE_WALLET_SHEET_NAVIGATOR": router.present(.changeWallet)
    case "SETTINGS_SHEET", "SETTINGS_SECTION": router.presentSettings()
    case "SWAP": router.presentSwap(nil)
    case "CONNECTED_DAPPS": router.present(.connectedApps)
    case "IMPORT_OR_WATCH_WALLET_SHEET": router.present(.importWallet)
    case "AIRDROPS_SHEET": router.present(.airdrops)
    case "FIAT_ON_RAMP_SHEET": router.present(.fiatOnRamp)
    case "ADD_CASH_SHEET": router.present(.cash)
    case "NO_NEED_WC_SHEET", "WALLET_CONNECT_REDIRECT_SHEET": router.present(.noNeedWC)
    case "PERPS_NAVIGATOR": router.present(.perps)
    case "PERPS_SEARCH_SCREEN", "PERPS_NEW_POSITION_SEARCH_SCREEN":
      router.perpsDestination = .search
      router.present(.perps)
    case "PERPS_ACCOUNT_SCREEN": router.present(.perps)
    case "POLYMARKET_BROWSE_EVENTS_SCREEN": router.polymarketInitialPage = .browse; router.present(.polymarket)
    case "POLYMARKET_ACCOUNT_SCREEN": router.polymarketInitialPage = .portfolio; router.present(.polymarket)
    case "POLYMARKET_NAVIGATOR": router.present(.polymarket)
    case "RNBW_AIRDROP_SCREEN": router.present(.rnbwAirdrop)
    case "RNBW_MEMBERSHIP_SCREEN": router.present(.membership)
    case "RNBW_REWARDS_SCREEN": router.present(.rewards)
    case "RNBW_STAKING_SCREEN": router.present(.staking)
    default: break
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
  static func republish(wallets: [Account]) async throws {
    guard !wallets.isEmpty else { return }
    let topics = ["sent", "received", "purchased", "sold", "minted", "swapped", "approvals", "other"]
    let defaults = UserDefaults.standard
    let payload = wallets.compactMap { wallet -> NotificationSubscriptionWallet? in
      let prefix = "notifications.\(wallet.address.lowercased())."
      func enabled(_ key: String) -> Bool {
        defaults.object(forKey: prefix + key) as? Bool ?? !wallet.isReadOnly
      }
      guard enabled("enabled") else { return nil }
      return NotificationSubscriptionWallet(
        type: wallet.isReadOnly ? "watcher" : "owner",
        address: wallet.address.lowercased(),
        transaction_action_types: topics.filter { enabled($0) }
      )
    }
    try await publish(wallets: payload)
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
      UserDefaults.standard.set(token, forKey: "rainbowFcmToken")
      return token
    }
    var token: String
    if let savedToken = UserDefaults.standard.string(forKey: "rainbowFcmToken"), !savedToken.isEmpty {
      token = savedToken
    } else {
      token = try await refreshToken()
    }
    let globalSettings = UserDefaults.standard.dictionary(forKey: "globalNotificationSettings") as? [String: Bool] ?? [:]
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
    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode),
       String(data: data, encoding: .utf8)?.contains("failed to validate FCM token: invalid or expired FCM token") == true {
      token = try await refreshToken()
      request.httpBody = try JSONEncoder().encode(Body(firebase_token: token, marketing_topics: marketingTopics, wallets: wallets))
      (data, response) = try await URLSession.shared.data(for: request)
    }
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
  }
}
