// Port of src/navigation/onboardingNavigation.ts
import Foundation
import UserNotifications

extension AppModel {
  /// onboardingNavigation.ts:5-17: awaited by callers (WelcomeScreen.tsx:184) so the loading overlay stays up until the
  /// next route is chosen.
  @MainActor func navigateAfterOnboarding() async {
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
