// Port of src/notifications/settings/firebase.ts and src/notifications/tokens.ts
import Foundation
import SwiftUI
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


struct NotificationSubscriptionWallet: Encodable {
  let type: String
  let address: String
  let transaction_action_types: [String]
}

struct NotificationTopic {
  let id: String
  let symbol: String
  let color: Color
  var titleKey: String { "settings.notifications_section.\(id)" }
}

@MainActor enum NotificationSubscriptions {
  static let topics: [NotificationTopic] = [
    .init(id: "sent", symbol: "􀈟", color: RColor.Legacy.appleBlue),
    .init(id: "received", symbol: "􀅀", color: .green),
    .init(id: "purchased", symbol: "􀑉", color: .pink),
    .init(id: "sold", symbol: "􀋡", color: .orange),
    .init(id: "minted", symbol: "􀆿", color: RColor.Legacy.yellowOrange),
    .init(id: "swapped", symbol: "􀖅", color: .swapPurple),
    .init(id: "approvals", symbol: "􀁢", color: .green),
    .init(id: "other", symbol: "􀍡", color: RColor.secondary60)
  ]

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
        transaction_action_types: topics.filter { value(wallet, $0.id, overrides: overrides) }.map(\.id)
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
