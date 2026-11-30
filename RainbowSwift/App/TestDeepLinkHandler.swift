// Port of src/app/navigation/TestDeeplinkHandler.tsx
import Foundation

enum TestDeepLinkHandler {
  // RN TestDeeplinkHandler.tsx:17-24 handles the same E2E-only URL scheme.
  @MainActor static func handle(_ url: URL, app: AppModel, router: AppRouter) throws {
    guard AppEnvironment.isTest, let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          components.scheme == "rainbow", components.host == "e2e" else { return }
    let values = components.queryItems ?? []
    func value(_ name: String) -> String? { values.first { $0.name == name }?.value }
    switch components.path.split(separator: "/").first {
    case "import":
      guard let secret = value("privateKey"), !secret.isEmpty else { return }
      if secret.split(whereSeparator: \.isWhitespace).count > 1 {
        try app.importWallet(mnemonic: secret)
      } else {
        try app.importPrivateKey(secret)
      }
      if let name = value("name"), let account = app.account { app.rename(account, label: name) }
      app.completeOnboarding()
      router.dismissAll()
      router.selectedTab = .wallet
    case "setExperimentalFlag":
      guard let name = value("flag"), let flag = ExperimentalFlags.Flag(rawValue: name) else { return }
      ExperimentalFlags.set(flag, to: value("value") == "true")
    case "setCashAccount":
      if value("value") == "true" { CashAccountStore.shared.setUserID("e2e-user-id") }
      else { CashAccountStore.shared.clearUserID() }
    case "setCashLinkedCard":
      if value("value") == "true" {
        CashAccountStore.shared.addLinkedCard(CashRampClient.Card(id: "mock-card-1", brand: "Visa Debit", lastFourDigits: "8990"))
      } else {
        CashAccountStore.shared.setCards([])
      }
    case "sandbox-test":
      SandboxDiagnosticsStore.shared.open()
    default: break
    }
  }
}
