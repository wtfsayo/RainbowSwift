import Foundation
import UserNotifications

extension AppModel {
  @MainActor func navigateAfterOnboarding() {
    Task { @MainActor in
      let defaults = UserDefaults.standard
      guard !defaults.bool(forKey: "hasShownNotificationPermissionScreen") else {
        completeOnboarding()
        return
      }
      let settings = await UNUserNotificationCenter.current().notificationSettings()
      switch settings.authorizationStatus {
      case .authorized, .provisional, .ephemeral:
        completeOnboarding()
      default:
        defaults.set(true, forKey: "hasShownNotificationPermissionScreen")
        defaults.set(true, forKey: "onboarding.notification.pending")
      }
    }
  }
}
