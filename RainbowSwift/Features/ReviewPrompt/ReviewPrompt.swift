// Port of src/utils/reviewAlert.ts
import Foundation

extension Preference where Value == [Double] {
  static var reviewPromptTimestamps: Self { Self(key: "review.promptTimestamps", defaultValue: []) }
}

@MainActor
enum ReviewPrompt {
  enum Action: String {
    case userPrompt = "UserPrompt"
    case viewedWalletScreen = "ViewedWalletScreen"
    case ensNameRegistration = "EnsNameRegistration"
  }

  static func handle(_ action: Action, requestReview: () -> Void) {
    // RN utils/reviewAlert.ts:54-59 disables test and automatic iOS prompts.
    guard !AppEnvironment.isTest, action == .userPrompt else { return }
    requestReview()
    var timestamps = Preference<[Double]>.reviewPromptTimestamps.value
    timestamps.append(Date().timeIntervalSince1970 * 1000)
    Preference<[Double]>.reviewPromptTimestamps.set(timestamps)
  }
}
