// Port of src/features/cash/stores/cashAccountStore.ts
import Foundation
import Observation

// Port of src/features/cash/stores/{cashAccountStore,cashAuthTokenStore,cashPaymentMethodStore}.ts.
@MainActor
@Observable final class CashAccountStore {
  static let shared = CashAccountStore()
  private(set) var userID: String?
  private(set) var token: CashUserClient.Credential?
  private(set) var cards: [CashRampClient.Card]?
  private(set) var lastUsedCardID: String?

  private init() {
    userID = UserDefaults.standard.string(forKey: "cash.account.userID")
    lastUsedCardID = UserDefaults.standard.string(forKey: "cash.account.lastUsedCardID")
  }
  var cachedAccessToken: String? {
    guard let token, token.expiresAt.timeIntervalSinceNow > 30 else { return nil }
    return token.token
  }
  var selectedCard: CashRampClient.Card? {
    cards?.first(where: { $0.id == lastUsedCardID }) ?? cards?.first
  }
  func setUserID(_ id: String) {
    guard userID != id else { return }
    clearAccountData()
    userID = id
    UserDefaults.standard.set(id, forKey: "cash.account.userID")
  }
  func clearUserID() {
    clearAccountData()
    userID = nil
    UserDefaults.standard.removeObject(forKey: "cash.account.userID")
  }
  func setToken(_ value: CashUserClient.Credential) { token = value }
  func clearToken() { token = nil }
  func setCards(_ value: [CashRampClient.Card]) { cards = value }
  func addLinkedCard(_ card: CashRampClient.Card) {
    cards = (cards ?? []).filter { $0.id != card.id } + [card]
    lastUsedCardID = card.id
    UserDefaults.standard.set(card.id, forKey: "cash.account.lastUsedCardID")
  }
  func removeCard(id: String) {
    guard let cards else { return }
    self.cards = cards.filter { $0.id != id }
    if lastUsedCardID == id {
      lastUsedCardID = nil
      UserDefaults.standard.removeObject(forKey: "cash.account.lastUsedCardID")
    }
  }
  private func clearAccountData() {
    token = nil
    cards = nil
    lastUsedCardID = nil
    UserDefaults.standard.removeObject(forKey: "cash.account.lastUsedCardID")
  }
}
