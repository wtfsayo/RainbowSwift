// Port of src/features/polymarket/stores/polymarketEventsStore.ts
import Foundation
import Observation
import Combine

enum PolymarketPositionRefresh {
  private static let name = Notification.Name("PolymarketPositionRefresh")
  static var publisher: AnyPublisher<String, Never> {
    NotificationCenter.default.publisher(for: name)
      .compactMap { $0.object as? String }
      .eraseToAnyPublisher()
  }
  static func post(proxy: String) {
    NotificationCenter.default.post(name: name, object: proxy)
  }
}

struct PolymarketPosition: Codable, Identifiable {
  let tokenId: String
  let eventId: String
  let slug: String
  let icon: String?
  let outcome: String
  let currentSize: Double
  let currentValue: Double
  let unrealizedPnl: Double
  let redeemable: Bool
  let proxyWallet: String?
  let conditionId: String?
  let entryCostUSDC: Double?
  let currentPrice: Double?
  let eventSlug: String?
  let outcomeIndex: Int?
  let negativeRisk: Bool?
  var market: PolymarketMarket?
  var event: PolymarketEvent?
  var teams: [PolymarketTeam]? = nil
  var id: String { tokenId }

  enum CodingKeys: String, CodingKey {
    case tokenId = "token_id", eventId = "event_id", slug, icon, outcome
    case currentSize = "current_size", currentValue = "current_value"
    case unrealizedPnl = "unrealized_pnl", redeemable
    case proxyWallet = "proxy_wallet", conditionId = "condition_id", entryCostUSDC = "entry_cost_usdc"
    case currentPrice = "current_price", eventSlug = "event_slug", outcomeIndex = "outcome_index", negativeRisk = "negative_risk"
    case market, event
  }
}

@MainActor @Observable final class PolymarketPositionUpdates {
  static let shared = PolymarketPositionUpdates()

  private struct Redemption {
    let position: PolymarketPosition
    let credit: Decimal
    var settled = false
    var positionPending = true
    var balancePending = true
  }

  private var redemptions: [UUID: Redemption] = [:]
  private var latest: [String: [String: PolymarketPosition]] = [:]
  private struct BuyChange {
    let market: PolymarketMarket
    let event: PolymarketEvent
    let outcomeIndex: Int
    let teams: [PolymarketTeam]?
    var amounts: PolymarketOrderAmounts
  }
  private enum Change {
    case reservation
    case buy(BuyChange)
    case removal(settled: Bool)
  }
  private struct Operation {
    let id: UUID
    var change: Change
  }
  private struct PendingPositions {
    let baseline: PolymarketPosition?
    var operations: [Operation]
    var updatedAt: Date
  }
  private var pendingPositions: [String: [String: PendingPositions]] = [:]

  func beginBuy(proxy: String, tokenID: String) -> UUID {
    let address = key(proxy)
    let id = UUID()
    guard let cached = latest[address] else { return id }
    var pending = pendingPositions[address]?[tokenID] ?? PendingPositions(baseline: cached[tokenID], operations: [], updatedAt: Date())
    pending.operations.append(Operation(id: id, change: .reservation))
    pending.updatedAt = Date()
    pendingPositions[address, default: [:]][tokenID] = pending
    return id
  }

  func publishBuy(proxy: String, tokenID: String, id: UUID, market: PolymarketMarket, event: PolymarketEvent,
                  outcomeIndex: Int, teams: [PolymarketTeam]?, amounts: PolymarketOrderAmounts) {
    let address = key(proxy)
    guard var pending = pendingPositions[address]?[tokenID],
          let index = pending.operations.firstIndex(where: { $0.id == id }),
          case .reservation = pending.operations[index].change else { return }
    pending.operations.remove(at: index)
    pending.operations.append(Operation(id: id, change: .buy(BuyChange(market: market, event: event, outcomeIndex: outcomeIndex, teams: teams, amounts: amounts))))
    pending.updatedAt = Date()
    pendingPositions[address]?[tokenID] = pending
    latest[address]?[tokenID] = expectedPosition(pending, proxy: proxy, tokenID: tokenID)
  }

  func finishBuy(proxy: String, tokenID: String, id: UUID, amounts: PolymarketOrderAmounts?, discard: Bool) {
    let address = key(proxy)
    guard var pending = pendingPositions[address]?[tokenID],
          let index = pending.operations.firstIndex(where: { $0.id == id }) else { return }
    if discard {
      pending.operations.remove(at: index)
    } else if let amounts, case .buy(var buy) = pending.operations[index].change {
      buy.amounts = amounts
      pending.operations[index].change = .buy(buy)
    }
    updatePending(pending, address: address, tokenID: tokenID)
  }

  private func updatePending(_ pending: PendingPositions, address: String, tokenID: String) {
    var pending = pending
    pending.updatedAt = Date()
    latest[address, default: [:]][tokenID] = expectedPosition(pending, proxy: address, tokenID: tokenID)
    if pending.operations.isEmpty {
      pendingPositions[address]?.removeValue(forKey: tokenID)
    } else {
      pendingPositions[address, default: [:]][tokenID] = pending
    }
  }

  private func expectedPosition(_ pending: PendingPositions, proxy: String, tokenID: String) -> PolymarketPosition? {
    pending.operations.reduce(pending.baseline) { current, operation in
      switch operation.change {
      case .reservation: return current
      case .removal: return nil
      case .buy(let change):
        let index = change.outcomeIndex
        guard index >= 0, index < change.market.outcomeNames.count else { return current }
        let size = (current?.currentSize ?? 0) + NSDecimalNumber(decimal: change.amounts.tokens).doubleValue
        let cost = (current?.entryCostUSDC ?? 0) + NSDecimalNumber(decimal: change.amounts.usd).doubleValue
        let price = index < change.market.prices.count ? Double(change.market.prices[index]) ?? (size == 0 ? 0 : cost / size) : (size == 0 ? 0 : cost / size)
        let value = size * price
        return PolymarketPosition(tokenId: tokenID, eventId: change.event.id, slug: change.market.slug ?? "",
          icon: change.market.icon, outcome: change.market.outcomeNames[index], currentSize: size, currentValue: value,
          unrealizedPnl: value - cost, redeemable: false, proxyWallet: proxy, conditionId: change.market.conditionId,
          entryCostUSDC: cost, currentPrice: price, eventSlug: change.event.slug, outcomeIndex: index,
          negativeRisk: change.market.negRisk, market: change.market, event: change.event, teams: current?.teams ?? change.teams)
      }
    }
  }

  func mergeBuys(_ positions: [PolymarketPosition], proxy: String) -> [PolymarketPosition] {
    var result = Dictionary(positions.map { ($0.tokenId, $0) }, uniquingKeysWith: { _, last in last })
    for (token, pending) in pendingPositions[key(proxy)] ?? [:] {
      result[token] = expectedPosition(pending, proxy: proxy, tokenID: token)
    }
    return Array(result.values)
  }

  private func key(_ address: String) -> String { address.lowercased() }

  func position(tokenID: String, proxy: String) -> PolymarketPosition? {
    latest[key(proxy)]?[tokenID]
  }

  func positions(proxy: String) -> [PolymarketPosition]? {
    latest[key(proxy)].map { Array($0.values) }
  }
  func beginRedemption(position: PolymarketPosition) -> UUID {
    let claim = position.currentSize == position.currentValue
    return beginRemoval(position: position, credit: claim ? Decimal(position.currentValue) : 0)
  }

  func finishRedemption(_ id: UUID, succeeded: Bool) {
    guard let update = redemptions[id] else { return }
    if succeeded {
      redemptions[id]?.settled = true
      if let proxy = update.position.proxyWallet {
        let address = key(proxy)
        let token = update.position.tokenId
        if var pending = pendingPositions[address]?[token],
           let index = pending.operations.firstIndex(where: { $0.id == id }) {
          pending.operations[index].change = .removal(settled: true)
          updatePending(pending, address: address, tokenID: token)
        }
      }
    } else {
      redemptions.removeValue(forKey: id)
      if let proxy = update.position.proxyWallet {
        let address = key(proxy)
        let token = update.position.tokenId
        if var pending = pendingPositions[address]?[token] {
          pending.operations.removeAll { $0.id == id }
          updatePending(pending, address: address, tokenID: token)
        }
      }
    }
  }

  func beginSale(position: PolymarketPosition, credit: Decimal) -> UUID {
    beginRemoval(position: position, credit: credit)
  }

  private func beginRemoval(position: PolymarketPosition, credit: Decimal) -> UUID {
    let id = UUID()
    redemptions[id] = Redemption(position: position, credit: credit)
    if let proxy = position.proxyWallet {
      let address = key(proxy)
      let token = position.tokenId
      var pending = pendingPositions[address]?[token] ?? PendingPositions(baseline: latest[address]?[token] ?? position, operations: [], updatedAt: Date())
      pending.operations.append(Operation(id: id, change: .removal(settled: false)))
      updatePending(pending, address: address, tokenID: token)
    }
    return id
  }

  func finishSale(_ id: UUID, succeeded: Bool) {
    finishRedemption(id, succeeded: succeeded)
  }


  func balanceCredit(proxy: String) -> Decimal {
    redemptions.values.reduce(0) { total, update in
      total + (update.balancePending && update.position.proxyWallet?.caseInsensitiveCompare(proxy) == .orderedSame ? update.credit : 0)
    }
  }

  func publish(_ positions: [PolymarketPosition], proxy: String) {
    let address = key(proxy)
    let indexed = Dictionary(positions.map { ($0.tokenId, $0) }, uniquingKeysWith: { _, last in last })
    for (token, pending) in pendingPositions[address] ?? [:] {
      let expected = expectedPosition(pending, proxy: proxy, tokenID: token)
      let ready = pending.operations.allSatisfy { operation in
        switch operation.change {
        case .reservation: return false
        case .buy: return true
        case .removal(let settled): return settled
        }
      }
      let caughtUp: Bool
      if let expected {
        let hasRemoval = pending.operations.contains { operation in
          if case .removal = operation.change { return true }
          return false
        }
        caughtUp = !hasRemoval && (indexed[token].map { $0.currentSize >= expected.currentSize } ?? false)
      } else {
        caughtUp = indexed[token] == nil
      }
      // RN polymarketPositionsStore.ts: OPTIMISTIC_POSITION_CONFLICT_WINDOW is two minutes.
      if Date().timeIntervalSince(pending.updatedAt) >= 120 || (ready && caughtUp) {
        pendingPositions[address]?.removeValue(forKey: token)
      }
    }
    latest[address] = Dictionary(mergeBuys(positions, proxy: proxy).map { ($0.tokenId, $0) }, uniquingKeysWith: { _, last in last })
    for id in redemptions.keys {
      guard var update = redemptions[id], update.settled,
            update.position.proxyWallet?.caseInsensitiveCompare(proxy) == .orderedSame,
            indexed[update.position.tokenId] == nil else { continue }
      update.positionPending = false
      if update.balancePending { redemptions[id] = update } else { redemptions.removeValue(forKey: id) }
    }
  }

  func settledBalanceOperations(proxy: String) -> Set<UUID> {
    Set(redemptions.compactMap { id, update in
      update.settled && update.position.proxyWallet?.caseInsensitiveCompare(proxy) == .orderedSame ? id : nil
    })
  }

  func reconcileBalance(proxy: String, operations: Set<UUID>) {
    for id in operations {
      guard var update = redemptions[id], update.settled,
            update.position.proxyWallet?.caseInsensitiveCompare(proxy) == .orderedSame else { continue }
      update.balancePending = false
      if update.positionPending { redemptions[id] = update } else { redemptions.removeValue(forKey: id) }
    }
  }
}
