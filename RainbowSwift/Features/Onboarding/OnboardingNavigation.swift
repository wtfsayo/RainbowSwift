// Port of src/navigation/onboardingNavigation.ts
import Foundation
import UserNotifications

extension AppModel {
  /// onboardingNavigation.ts:5-17: awaited by callers (WelcomeScreen.tsx:184) so the loading overlay stays up until the
  /// next route is chosen.
  @MainActor func navigateAfterOnboarding() async {
    guard !Preference<Bool>.hasShownNotificationPermissionScreen.value else {
      completeOnboarding()
      return
    }
    let settings = await UNUserNotificationCenter.current().notificationSettings()
    switch settings.authorizationStatus {
    case .authorized, .provisional, .ephemeral:
      completeOnboarding()
    default:
      Preference<Bool>.hasShownNotificationPermissionScreen.set(true)
      Preference<Bool>.notificationPending.set(true)
    }
  }
}
