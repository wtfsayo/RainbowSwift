// Port of src/notifications/settings/firebase.ts and src/notifications/tokens.ts
import Foundation
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseMessaging

final class NotificationAppDelegate: NSObject, UIApplicationDelegate, MessagingDelegate {
  func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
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
}

struct NotificationSubscriptionWallet: Encodable {
  let type: String
  let address: String
  let transaction_action_types: [String]
}

@MainActor enum NotificationSubscriptions {
  static func publish(wallets: [NotificationSubscriptionWallet]) async throws {
    guard FirebaseApp.app() != nil, !Env.notificationsAPIKey.isEmpty else { throw URLError(.userAuthenticationRequired) }
    let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    guard status == .authorized || status == .provisional else { throw URLError(.userAuthenticationRequired) }
    UIApplication.shared.registerForRemoteNotifications()
    var token = try await Messaging.messaging().token()
    guard !token.isEmpty else { throw URLError(.userAuthenticationRequired) }
    struct Body: Encodable {
      let firebase_token: String
      let marketing_topics: [String]
      let wallets: [NotificationSubscriptionWallet]
    }
    var request = URLRequest(url: URL(string: "https://notifications.p.rainbow.me/api/v1/subscriptions")!)
    request.httpMethod = "PUT"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(Env.notificationsAPIKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try JSONEncoder().encode(Body(firebase_token: token, marketing_topics: [], wallets: wallets))
    var (data, response) = try await URLSession.shared.data(for: request)
    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode),
       String(data: data, encoding: .utf8)?.contains("failed to validate FCM token: invalid or expired FCM token") == true {
      try await Messaging.messaging().deleteToken()
      token = try await Messaging.messaging().token()
      request.httpBody = try JSONEncoder().encode(Body(firebase_token: token, marketing_topics: [], wallets: wallets))
      (data, response) = try await URLSession.shared.data(for: request)
    }
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    UserDefaults.standard.set(token, forKey: "rainbowFcmToken")
  }
}
