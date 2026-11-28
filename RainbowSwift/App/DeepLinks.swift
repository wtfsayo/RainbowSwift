// Port of src/handlers/deeplinks.ts:73-94,272-276
import Foundation

enum DeepLinks {
  // TestDeeplinkHandler.tsx:20-58 is mounted only in IS_TEST.
  @MainActor
  static func handleTestURL(_ url: URL, app: AppModel, router: AppRouter) throws {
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
      router.sheet = nil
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

  static func walletConnectURI(from url: URL) -> String? {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let scheme = components.scheme?.lowercased() else { return nil }
    if scheme == "wc" { return url.absoluteString }
    let action: String?
    switch scheme {
    case "rainbow": action = components.host
    case "https": action = components.path.split(separator: "/").first.map(String.init)
    default: return nil
    }
    guard action == "wc" else { return nil }
    return components.queryItems?.first(where: { $0.name == "uri" })?.value
  }
}
