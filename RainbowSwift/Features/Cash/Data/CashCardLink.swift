// Port of src/features/cash/services/cardLinkService.ts
import Foundation

// Port of src/features/cash/services/cardLinkService.ts:35-61.
@MainActor
final class CashCardLink {
  private struct Progress { let providerID: String; let brand: String }
  private var progress: Progress?
  private let ramp = CashRampClient()

  // RN features/cash/services/cardLinkService.ts:41 simulates test card linking.
  func link(card: BivoCardVault.Card) async throws -> CashRampClient.Card {
    if CashTestMode.enabled {
      _ = try await CashAuthentication.shared.accessToken()
      try await Task.sleep(for: .seconds(3))
      let card = CashRampClient.Card(id: "mock-card-1", brand: "Visa Debit", lastFourDigits: "8990")
      CashAccountStore.shared.addLinkedCard(card)
      return card
    }
    let token = try await CashAuthentication.shared.accessToken()
    let progress: Progress
    if let existing = self.progress {
      progress = existing
    } else {
      let vault = try BivoCardVault(vaultID: Env.bivoVaultID, environment: Env.bivoEnvironment)
      let session = try await ramp.startCardLink(token: token)
      let providerID = try await vault.submit(token: session.token, card: card)
      progress = Progress(providerID: providerID, brand: "CARD_BRAND_VISA")
      self.progress = progress
    }
    let linked = try await ramp.finishCardLink(token: token, providerCardID: progress.providerID, brand: progress.brand)
    self.progress = nil
    CashAccountStore.shared.addLinkedCard(linked)
    return linked
  }
  func reset() { progress = nil }
}
