import Foundation
import Observation

extension Preference where Value == Data? {
  static var pendingSends: Self { Self(key: "rainbow.pendingSends", defaultValue: nil) }
}

struct PendingSend: Codable, Identifiable {
  struct Call: Codable {
    let to: String
    let value: String
    let data: Data
  }
  struct SwapOutput: Codable {
    let symbol: String
    let name: String
    let iconURL: URL?
    let amountUnits: String
    let decimals: Int
    let address: String
    var chainID: Int? = nil
    var price: Decimal? = nil
  }
  var hash: String
  var id: String { "\(chainID)-\(hash.lowercased())" }
  let from: String
  let to: String
  let contract: String?
  let amountUnits: String
  let gasLimit: Int?
  let nonce: Int?
  let chainID: Int
  let symbol: String
  let assetName: String
  let iconURL: URL?
  let decimals: Int
  let createdAt: Date
  let action: String
  var maxFee: String?
  var priorityFee: String?
  var gasPricingType: String? = nil
  var legacyGasPrice: String? = nil
  var call: Call? = nil
  var resolution: String? = nil
  var resolvedAt: Date? = nil
  var swapOutput: SwapOutput? = nil
  var price: Decimal? = nil
  var priceCurrency: String? = nil
  var isDelegation: Bool? = nil
  // callsExecutionTracking.ts:47-55; managed executions are keyed by relay ID before an onchain hash exists.
  var relayExecutionID: String? = nil
  var relayDestinationTxHashes: [String]? = nil
  var assetType: String? = nil
  var replaced: Bool? = nil

  var activityTitle: String {
    let type = ["speed_up", "cancel", "swap"].contains(action) ? action : "send"
    return TransactionPresentation.title(type: type, status: resolution == "confirmed" || resolution == "failed" ? resolution : "pending")
  }

  func hasSamePendingIdentity(as other: PendingSend) -> Bool {
    guard chainID == other.chainID, from.caseInsensitiveCompare(other.from) == .orderedSame else { return false }
    if let relayExecutionID { return relayExecutionID == other.relayExecutionID }
    return other.relayExecutionID == nil && nonce != nil && nonce == other.nonce
  }
}

@Observable final class PendingSendStore {
  static let shared = PendingSendStore()
  private(set) var records: [PendingSend]
  @ObservationIgnored private var subscribers: [UUID: AsyncStream<PendingSend>.Continuation] = [:]
  @ObservationIgnored private let subscriberLock = NSLock()

  private init() {
    guard let data = Preference<Data?>.pendingSends.value else {
      records = []
      return
    }
    do {
      records = try JSONDecoder().decode([PendingSend].self, from: data)
    } catch {
      records = []
      NSLog("Pending sends decode failed: %@", String(describing: error))
    }
  }

  func updates() -> AsyncStream<PendingSend> {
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

  private func publish(_ transaction: PendingSend) {
    subscriberLock.lock()
    let continuations = Array(subscribers.values)
    subscriberLock.unlock()
    for continuation in continuations { continuation.yield(transaction) }
  }

  private func persist(_ records: [PendingSend]) {
    do {
      let data = try JSONEncoder().encode(records)
      Preference<Data?>.pendingSends.set(data)
    } catch {
      NSLog("Pending sends encode failed: %@", String(describing: error))
    }
  }

  static func hasSwapMetadata(hash: String, chainID: Int) -> Bool {
    shared.records.contains { $0.chainID == chainID && $0.hash.caseInsensitiveCompare(hash) == .orderedSame &&
      $0.action == "swap" && $0.swapOutput != nil }
  }

  static func find(hash: String, chainID: Int) -> PendingSend? {
    shared.records.first { $0.replaced != true && $0.chainID == chainID && $0.hash.caseInsensitiveCompare(hash) == .orderedSame }
  }

  static func forAddress(_ address: String) -> [PendingSend] {
    shared.records.filter { $0.replaced != true && $0.from.lowercased() == address.lowercased() }
  }

  static func remove(_ transaction: PendingSend) {
    let records = shared.records.filter { $0.id != transaction.id }
    shared.persist(records)
    shared.records = records
  }


  static func save(_ transaction: PendingSend) {
    var all = shared.records
    let wasPending = all.contains { $0.replaced != true && $0.resolution == nil && $0.hasSamePendingIdentity(as: transaction) }
    all = all.compactMap { existing in
      guard existing.id != transaction.id else { return nil }
      guard existing.hasSamePendingIdentity(as: transaction) else { return existing }
      guard existing.action == "swap", existing.swapOutput != nil else { return nil }
      var archived = existing
      archived.replaced = true
      return archived
    }
    all.append(transaction)
    shared.persist(all)
    shared.records = all
    if !wasPending || transaction.resolution != nil || transaction.relayExecutionID == nil {
      shared.publish(transaction)
    }
  }

}
