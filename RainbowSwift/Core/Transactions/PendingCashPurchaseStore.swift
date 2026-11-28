import Foundation
import Observation
import os

extension Preference where Value == Data? {
  static var pendingCashPurchases: Self { Self(key: "rainbow.pendingCashPurchases", defaultValue: nil) }
}

@Observable final class PendingCashPurchaseStore {
  static let shared = PendingCashPurchaseStore()
  private(set) var records: [PendingCashPurchase]
  @ObservationIgnored private var subscribers: [UUID: AsyncStream<PendingCashPurchase>.Continuation] = [:]
  @ObservationIgnored private let subscriberLock = NSLock()

  private init() {
    if let data = Preference<Data?>.pendingCashPurchases.value {
      do {
        records = try JSONDecoder().decode([PendingCashPurchase].self, from: data)
      } catch {
        Logger(subsystem: "me.rainbow", category: "Cash").error("Unable to decode pending cash purchases: \(error.localizedDescription, privacy: .public)")
        records = []
      }
    } else {
      records = []
    }
  }

  func updates() -> AsyncStream<PendingCashPurchase> {
    let id = UUID()
    return AsyncStream { continuation in
      subscriberLock.lock()
      subscribers[id] = continuation
      subscriberLock.unlock()
      continuation.onTermination = { [weak self] _ in
        guard let self else { return }
        self.subscriberLock.lock()
        self.subscribers.removeValue(forKey: id)
        self.subscriberLock.unlock()
      }
    }
  }

  private func persist() {
    do {
      let data = try JSONEncoder().encode(records)
      Preference<Data?>.pendingCashPurchases.set(data)
    } catch {
      Logger(subsystem: "me.rainbow", category: "Cash").error("Unable to encode pending cash purchases: \(error.localizedDescription, privacy: .public)")
    }
  }

  static func forAddress(_ address: String) -> [PendingCashPurchase] {
    shared.records.filter { $0.walletAddress.caseInsensitiveCompare(address) == .orderedSame }
  }
  static func find(id: String) -> PendingCashPurchase? { shared.records.first { $0.id == id } }
  static func save(_ purchase: PendingCashPurchase) {
    var all = shared.records.filter { $0.id != purchase.id }
    all.append(purchase)
    shared.records = all
    shared.persist()
    shared.subscriberLock.lock()
    let continuations = Array(shared.subscribers.values)
    shared.subscriberLock.unlock()
    for continuation in continuations { continuation.yield(purchase) }
  }
  static func remove(_ purchase: PendingCashPurchase) {
    shared.records.removeAll { $0.id == purchase.id }
    shared.persist()
  }
}
