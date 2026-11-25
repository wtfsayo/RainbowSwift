import Foundation
import Observation

struct ActivityRowModel: Identifiable {
  let transaction: PlatformTransaction
  let network: BackendNetwork?
  var id: String { "\(transaction.chainId.value)-\(transaction.hash)" }
  var type: String {
    let value = transaction.meta?.type ?? ""
    return Self.titles[value] == nil ? "contract_interaction" : value
  }
  var date: Date? {
    guard let value = transaction.minedAt else { return nil }
    let formatter = ISO8601DateFormatter()
    if let date = formatter.date(from: value) { return date }
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: value)
  }
  var title: String {
    let labels = Self.titles[type]!
    return labels[transaction.status == "pending" ? 0 : transaction.status == "failed" ? 2 : 1]
  }
  var changes: [PlatformTransaction.Change] { (transaction.changes ?? []).filter { $0.asset != nil } }
  var asset: PlatformTransaction.ChangeAsset? {
    if let meta = transaction.meta?.asset, meta.assetCode != nil { return meta }
    if type == "sale" { return changes.first { $0.direction == "out" }?.asset }
    if type == "launch" { return changes.first { $0.asset?.type != "native" }?.asset }
    return changes.first?.asset ?? (type == "approve" ? transaction.meta?.asset : nil)
  }
  var description: String {
    if type == "delegate" || type == "revoke_delegation" { return "Wallet Delegation" }
    if type == "contract_interaction", let to = transaction.addressTo {
      return transaction.meta?.contractName ?? AccountProfile.abbreviateAddress(to, truncationLength: 6, firstSectionLength: 4)
    }
    if type == "mint" { return changes.first { $0.direction == "in" }?.asset?.name ?? "" }
    if ["swap", "wrap", "unwrap"].contains(type),
       let incoming = changes.first(where: { $0.direction == "in" })?.asset,
       let outgoing = changes.first(where: { $0.direction == "out" })?.asset {
      return "\(outgoing.symbol ?? "") 􀄫 \(incoming.symbol ?? "")"
    }
    if asset?.type == "nft" { return asset?.symbol ?? asset?.name ?? "" }
    return asset?.name ?? transaction.meta?.action ?? ""
  }
  var tag: String? {
    if type == "contract_interaction", transaction.addressTo != nil {
      return asset?.name ?? transaction.meta?.action
    }
    let count = changes.filter { $0.asset?.type == "nft" && $0.asset?.address == asset?.address }.count
    return count > 0 ? String(count) : nil
  }
  var values: (String, String) {
    if ["approve", "revoke"].contains(type), let quantity = transaction.meta?.quantity, let asset {
      if quantity == "UNLIMITED" { return ("", "Unlimited") }
      if type == "revoke" { return ("", "No Allowance") }
      return ("", display(quantity, asset: asset))
    }
    if ["swap", "wrap", "unwrap"].contains(type) {
      guard let outgoing = changes.first(where: { $0.direction == "out" }), let incoming = changes.first(where: { $0.direction == "in" }), let outAsset = outgoing.asset, let inAsset = incoming.asset else { return ("", "") }
      func sum(_ direction: String) -> Decimal {
        changes.filter { $0.direction == direction }.reduce(0) { total, change in
          let raw = transaction.status == "pending" ? change.value : change.quantity
          return total + AmountFormatting.decimalAmount(raw: raw ?? "0", decimals: direction == "in" ? (inAsset.decimals ?? 18) : (outAsset.decimals ?? 18))
        }
      }
      return (AmountFormatting.balanceDisplay(sum("out"), decimals: outAsset.decimals ?? 18, symbol: outAsset.symbol ?? ""), "+" + AmountFormatting.balanceDisplay(sum("in"), decimals: inAsset.decimals ?? 18, symbol: inAsset.symbol ?? ""))
    }
    if type == "send" && transaction.status == "pending" { return ("", "") }
    let outTypes = ["burn", "send", "deposit", "repay", "stake", "sale", "bridge", "bid", "speed_up", "revoke", "deployment", "contract_interaction"]
    let direction = transaction.direction ?? (outTypes.contains(type) ? "out" : "in")
    guard let change = changes.first(where: { $0.direction == direction && $0.asset?.type != "nft" }), let asset = change.asset else { return ("", "") }
    let amount = AmountFormatting.decimalAmount(raw: change.quantity ?? "0", decimals: asset.decimals ?? 18)
    let balance = AmountFormatting.balanceDisplay(amount, decimals: asset.decimals ?? 18, symbol: asset.symbol ?? "")
    let price = asset.price.map { Decimal($0.value?.value ?? 0) } ?? 0
    let native = amount * price
    let sign = type == "send" ? "-" : type == "receive" ? "+" : direction == "out" ? "-" : "+"
    return native > 0 ? (balance, sign + AmountFormatting.nativeDisplayUSD(native)) : ("No value", sign + balance)
  }
  private func display(_ raw: String, asset: PlatformTransaction.ChangeAsset) -> String {
    let decimals = asset.decimals ?? 18
    return AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: raw, decimals: decimals), decimals: decimals, symbol: asset.symbol ?? "")
  }
  private static let titles: [String: [String]] = [
    "burn": ["Burning", "Burned", "Burn Failed"], "cancel": ["Cancelling", "Cancelled", "Cancel Failed"],
    "speed_up": ["Speeding Up", "Sped Up", "Speed Up Failed"], "send": ["Sending", "Sent", "Send Failed"],
    "receive": ["Receiving", "Received", "Receive Failed"], "withdraw": ["Withdrawing", "Withdrew", "Withdraw Failed"],
    "deposit": ["Depositing", "Deposited", "Deposit Failed"], "mint": ["Minting", "Minted", "Mint Failed"],
    "approve": ["Approving", "Approved", "Approve Failed"], "contract_interaction": ["Interaction Pending", "Interacted", "Interaction Failed"],
    "launch": ["Launching", "Launched", "Launch Failed"], "swap": ["Swapping", "Swapped", "Swap Failed"],
    "borrow": ["Borrowing", "Borrowed", "Borrow Failed"], "claim": ["Claiming", "Claimed", "Claim Failed"],
    "deployment": ["Deploying", "Deployed", "Deploy Failed"], "repay": ["Repaying", "Repayed", "Repay Failed"],
    "stake": ["Staking", "Staked", "Stake Failed"], "unstake": ["Unstaking", "Unstaked", "Unstake Failed"],
    "purchase": ["Purchasing", "Purchased", "Purchase Failed"], "revoke": ["Revoking", "Revoked", "Revoke Failed"],
    "delegate": ["Delegating", "Approved", "Delegation Failed"], "revoke_delegation": ["Revoking", "Revoked", "Revoke Failed"],
    "sale": ["Selling", "Sold", "Sale Failed"], "bridge": ["Bridging", "Bridged", "Bridge Failed"],
    "airdrop": ["", "Airdropped", ""], "wrap": ["Wrapping", "Wrapped", "Wrap Failed"],
    "unwrap": ["Unwrapping", "Unwrapped", "Unwrap Failed"], "bid": ["Bidding", "Bid", "Bid Failed"]
  ]
}

struct ActivitySection: Identifiable {
  let title: String
  var rows: [ActivityRowModel]
  var id: String { title }
}

@MainActor @Observable final class ActivityStore {
  private(set) var rows: [ActivityRowModel] = []
  private(set) var isLoading = false
  private(set) var hasLoaded = false
  private(set) var error: String?
  private var cursor: String?
  private var address: String?
  private var networks: [BackendNetwork] = []
  private var generation = 0

  var sections: [ActivitySection] {
    let calendar = Calendar.current
    let now = Date()
    let today = calendar.startOfDay(for: now)
    let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
    let month = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
    let previousMonthEnd = calendar.date(byAdding: .day, value: -1, to: month)!
    let year = calendar.date(from: calendar.dateComponents([.year], from: now))!
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US")
    var grouped: [String: [ActivityRowModel]] = [:]
    var order: [String] = []
    for row in rows.sorted(by: { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }) {
      let title: String
      if row.transaction.status == "pending" { title = "Pending" }
      else if let date = row.date {
        if date > today { title = "Today" }
        else if date > yesterday { title = "Yesterday" }
        else if date > previousMonthEnd { title = "This Month" }
        else { formatter.dateFormat = date > year ? "MMMM" : "MMMM yyyy"; title = formatter.string(from: date) }
      } else { continue }
      if grouped[title] == nil { order.append(title) }
      grouped[title, default: []].append(row)
    }
    if let pending = order.firstIndex(of: "Pending") { order.remove(at: pending); order.insert("Pending", at: 0) }
    return order.map { ActivitySection(title: $0, rows: grouped[$0] ?? []) }
  }

  func refresh(address: String) async {
    generation += 1
    let requestGeneration = generation
    let changedAccount = self.address != address
    self.address = address
    cursor = nil
    isLoading = true
    error = nil
    if changedAccount { rows = []; hasLoaded = false }
    do {
      let fetchedNetworks = try await BackendNetworksClient().fetchNetworks()
      let response = try await PlatformClient().fetchTransactions(address: address, currency: "USD", chainIds: fetchedNetworks.map(\.id), cursor: nil)
      guard generation == requestGeneration else { return }
      networks = fetchedNetworks
      rows = makeRows(response.result ?? [])
      cursor = response.pagination?.cursor
      hasLoaded = true
      isLoading = false
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error.localizedDescription
      isLoading = false
    }
  }

  func loadNextPage() async {
    guard !isLoading, let address, let cursor, !cursor.isEmpty else { return }
    let requestGeneration = generation
    isLoading = true
    error = nil
    do {
      let response = try await PlatformClient().fetchTransactions(address: address, currency: "USD", chainIds: networks.map(\.id), cursor: cursor)
      guard generation == requestGeneration else { return }
      var seen = Set(rows.map(\.id))
      rows.append(contentsOf: makeRows(response.result ?? []).filter { seen.insert($0.id).inserted })
      self.cursor = response.pagination?.cursor == cursor ? nil : response.pagination?.cursor
      isLoading = false
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error.localizedDescription
      isLoading = false
    }
  }
  private func makeRows(_ transactions: [PlatformTransaction]) -> [ActivityRowModel] {
    let byID = Dictionary(networks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    return transactions.map { ActivityRowModel(transaction: $0, network: byID[$0.chainId.value]) }
  }
}
