// Port of src/features/cash/stores/cashAccountStore.ts
import Foundation
import Observation

extension Preference where Value == String? {
  static var cashUserID: Self { Self(key: "cash.account.userID", defaultValue: nil) }
  static var cashLastUsedCardID: Self { Self(key: "cash.account.lastUsedCardID", defaultValue: nil) }
}

extension Preference where Value == Data? {
  static var cashPendingOrder: Self { Self(key: "cash.buyOrder.pending", defaultValue: nil) }
}

// Port of src/features/cash/stores/{cashAccountStore,cashAuthTokenStore,cashPaymentMethodStore}.ts.
@MainActor
@Observable final class CashAccountStore {
  static let shared = CashAccountStore()
  private(set) var userID: String?
  private(set) var token: CashUserClient.Credential?
  private(set) var cards: [CashRampClient.Card]?
  private(set) var lastUsedCardID: String?

  private init() {
    userID = Preference<String?>.cashUserID.value
    lastUsedCardID = Preference<String?>.cashLastUsedCardID.value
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
    Preference<String?>.cashUserID.set(id)
  }
  func clearUserID() {
    clearAccountData()
    userID = nil
    Preference<String?>.cashUserID.remove()
  }
  func setToken(_ value: CashUserClient.Credential) { token = value }
  func clearToken() { token = nil }
  func setCards(_ value: [CashRampClient.Card]) { cards = value }
  func addLinkedCard(_ card: CashRampClient.Card) {
    cards = (cards ?? []).filter { $0.id != card.id } + [card]
    lastUsedCardID = card.id
    Preference<String?>.cashLastUsedCardID.set(card.id)
  }
  func removeCard(id: String) {
    guard let cards else { return }
    self.cards = cards.filter { $0.id != id }
    if lastUsedCardID == id {
      lastUsedCardID = nil
      Preference<String?>.cashLastUsedCardID.remove()
    }
  }
  private func clearAccountData() {
    token = nil
    cards = nil
    lastUsedCardID = nil
    Preference<String?>.cashLastUsedCardID.remove()
  }
}
