// Port of src/navigation/onboardingNavigation.ts
import SwiftUI
import UserNotifications

private struct OnboardingNotificationHandoffKey: EnvironmentKey {
  static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
  var onboardingNotificationHandoff: () -> Void {
    get { self[OnboardingNotificationHandoffKey.self] }
    set { self[OnboardingNotificationHandoffKey.self] = newValue }
  }
}

@MainActor
enum ImportedAccountProfile {
  static func name(for address: String) async -> String {
    (try? await EnsResolver().name(forAddress: address)) ?? ""
  }

  static func avatarURL(for name: String, profilesEnabled: Bool) async -> URL? {
    guard profilesEnabled, !name.isEmpty, let record = try? await EnsResolver().text(forName: name, key: "avatar") else { return nil }
    return try? await EnsResolver().imageURL(record: record)
  }

  static func apply(to app: AppModel, avatar: (emoji: String, colorIndex: Int)?, avatarURL: URL?, profilesEnabled: Bool) {
    if let avatar {
      app.account?.emoji = avatar.emoji
      app.account?.colorIndex = avatar.colorIndex
      app.account?.avatarURL = nil
    } else {
      app.account?.avatarURL = profilesEnabled ? avatarURL : nil
    }
  }
}

@MainActor
enum WalletCreation {
  static func group(app: AppModel, name: String) async throws {
    let count = Set(app.wallets.compactMap(\.groupID)).count + 1
    let defaultName = L.t("wallet.action.create_wallet_group_placeholder", ["numWalletGroups": count])
    try await app.addSigningWallet(.create, imported: false)
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    app.account?.groupName = trimmed.isEmpty ? defaultName : trimmed
  }

  static func account(app: AppModel, groupID: UUID, name: String, emoji: String?, color: Int?) async throws {
    try await app.createAccount(inGroup: groupID)
    if let account = app.account, !name.isEmpty { app.rename(account, label: name) }
    if let emoji { app.account?.emoji = emoji }
    if let color { app.account?.colorIndex = color }
  }
}

extension AppModel {
  /// onboardingNavigation.ts:5-17: awaited by callers (WelcomeScreen.tsx:184) so the loading overlay stays up until the
  /// next route is chosen.
  @MainActor func navigateAfterOnboarding() async -> Bool {
    guard !Preference<Bool>.hasShownNotificationPermissionScreen.value else {
      completeOnboarding()
      return false
    }
    let settings = await UNUserNotificationCenter.current().notificationSettings()
    switch settings.authorizationStatus {
    case .authorized, .provisional, .ephemeral:
      completeOnboarding()
      return false
    default:
      Preference<Bool>.hasShownNotificationPermissionScreen.set(true)
      return true
    }
  }
}
