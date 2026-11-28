import Foundation

// RN env.ts:12 and App.tsx:89 expose test mode and its deep-link handler.
enum TestLaunch {
  static let isTest = Preference<Bool>.isTest.value

  @MainActor static func prepare(_ model: AppModel, defaults: UserDefaults = .standard) {
    guard defaults.bool(forKey: "UITestFreshInstall") else { return }
    var resetSucceeded = true
    for wallet in model.wallets {
      do { try model.remove(wallet) }
      catch {
        resetSucceeded = false
        Log.error("[test launch] Failed to remove wallet: \(error.localizedDescription)")
      }
    }
    guard resetSucceeded else { return }
    if let domain = Bundle.main.bundleIdentifier { defaults.removePersistentDomain(forName: domain) }
    if let address = defaults.string(forKey: "UITestWatchAddress") {
      model.watch(address: address)
      model.completeOnboarding()
    }
  }
}
