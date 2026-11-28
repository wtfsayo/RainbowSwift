// Port of src/utils/reviewAlert.ts
import Foundation

@MainActor
enum ReviewPrompt {
  enum Action: String {
    case userPrompt = "UserPrompt"
    case viewedWalletScreen = "ViewedWalletScreen"
    case addingContact = "AddingContact"
    case ensNameSearch = "EnsNameSearch"
    case ensNameRegistration = "EnsNameRegistration"
  }

  static func handle(_ action: Action, requestReview: () -> Void) {
    guard !AppEnvironment.isTest, action == .userPrompt else { return }
    requestReview()
    var timestamps = Preference<[Double]>.reviewPromptTimestamps.value
    timestamps.append(Date().timeIntervalSince1970 * 1000)
    Preference<[Double]>.reviewPromptTimestamps.set(timestamps)
  }
}
