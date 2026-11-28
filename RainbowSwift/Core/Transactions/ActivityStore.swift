import Foundation
import Observation
/// Swap screen params (RN `navigateToSwaps({ inputAsset, outputAsset })` from the expanded asset sheet and other entry points).
struct SwapPrefill: Equatable {
  var inputAsset: WalletAsset?
  var outputAsset: WalletAsset?
}

enum TransactionPresentation {
  static func title(type: String, status: String?) -> String {
    let normalized = status == "pending" ? "pending" : status == "failed" ? "failed" : "confirmed"
    return L.t("transactions.type.\(type).\(normalized)")
  }

  static func icon(type: String) -> String {
    switch type {
    case "airdrop": return "􀐚"
    case "approve", "delegate": return "􀁢"
    case "contract_interaction": return "􀉆"
    case "receive", "claim", "borrow", "deployment": return "􀄩"
    case "send": return "􀈟"
    case "swap": return "􀖅"
    case "bid": return "􀑍"
    case "burn": return "􀙬"
    case "mint": return "􀫸"
    case "purchase": return "􀍣"
    case "sale": return "􀋡"
    case "wrap", "unwrap": return "􀑉"
    case "cancel": return "􀁠"
    case "bridge", "repay": return "􀄹"
    case "stake", "deposit": return "􀄷"
    case "unstake", "withdraw": return "􀄲"
    case "revoke", "revoke_delegation": return "􀁎"
    case "speed_up", "launch": return "􀓎"
    default: return ""
    }
  }
}

struct PlatformActivityRowModel: Identifiable {
  let transaction: PlatformTransaction
  let network: BackendNetwork?
  var purchaseDescription: String? = nil
  var id: String { "\(transaction.chainId.value)-\(transaction.hash)" }
  var type: String {
    let value = transaction.meta?.type ?? ""
    return Self.types.contains(value) ? value : "contract_interaction"
  }
  var date: Date? {
    guard let value = transaction.minedAt else { return nil }
    let formatter = ISO8601DateFormatter()
    if let date = formatter.date(from: value) { return date }
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: value)
  }
  var title: String {
    TransactionPresentation.title(type: type, status: transaction.status)
  }
  var changes: [PlatformTransaction.Change] { (transaction.changes ?? []).filter { $0.asset != nil } }
  var asset: PlatformTransaction.ChangeAsset? {
    if let meta = transaction.meta?.asset, meta.assetCode != nil { return meta }
    if type == "sale" { return changes.first { $0.direction == "out" }?.asset }
    if type == "launch" { return changes.first { $0.asset?.type != "native" }?.asset }
    return changes.first?.asset ?? (type == "approve" ? transaction.meta?.asset : nil)
  }
  var description: String {
    if type == "purchase", let purchaseDescription { return purchaseDescription }
    if type == "delegate" || type == "revoke_delegation" { return L.t("transactions.\(type)_description") }
    if type == "contract_interaction", let to = transaction.addressTo {
      return transaction.meta?.contractName ?? AccountProfile.abbreviateAddress(to, truncationLength: 6, firstSectionLength: 4)
    }
    if type == "mint" { return changes.first { $0.direction == "in" }?.asset?.name ?? "" }
    if ["swap", "wrap", "unwrap"].contains(type),
       let incoming = changes.first(where: { $0.direction == "in" })?.asset,
       let outgoing = changes.first(where: { $0.direction == "out" })?.asset {
      return "\(outgoing.symbol ?? "") 􀄫 \(incoming.symbol ?? "")"
    }
    if asset?.type == "nft" {
      if let symbol = asset?.symbol, !symbol.isEmpty { return symbol }
      return asset?.name ?? ""
    }
    if let name = asset?.name, !name.isEmpty { return name }
    return transaction.meta?.action ?? ""
  }
  var tag: String? {
    let count = changes.filter { $0.asset?.type == "nft" && $0.asset?.address == asset?.address }.count
    if count > 0 { return String(count) }
    if type == "contract_interaction", transaction.addressTo != nil {
      return asset?.name ?? transaction.meta?.action
    }
    return nil
  }
  func values(currency: NativeCurrency) -> (String, String) {
    if ["approve", "revoke"].contains(type), let quantity = transaction.meta?.quantity, let asset {
      if quantity == "UNLIMITED" { return ("", L.t("transactions.approvals.unlimited")) }
      if type == "revoke" { return ("", L.t("transactions.approvals.no_allowance")) }
      return ("", display(quantity, asset: asset))
    }
    if ["swap", "wrap", "unwrap"].contains(type) {
      guard let outgoing = changes.first(where: { $0.direction == "out" }), let incoming = changes.first(where: { $0.direction == "in" }), let outAsset = outgoing.asset, let inAsset = incoming.asset else { return ("", "") }
      func sum(_ direction: String) -> Decimal {
        changes.filter { $0.direction == direction }.reduce(0) { total, change in
          let raw = transaction.status == "pending" ? change.value : change.quantity
          return total + (AmountFormatting.decimalAmount(raw: raw ?? "0", decimals: direction == "in" ? (inAsset.decimals ?? 18) : (outAsset.decimals ?? 18)) ?? 0)
        }
      }
      return (AmountFormatting.balanceDisplay(sum("out"), decimals: outAsset.decimals ?? 18, symbol: outAsset.symbol ?? ""), "+" + AmountFormatting.balanceDisplay(sum("in"), decimals: inAsset.decimals ?? 18, symbol: inAsset.symbol ?? ""))
    }
    if type == "send" && transaction.status == "pending" {
      guard let pending = PendingSendStore.find(hash: transaction.hash, chainID: transaction.chainId.value),
            let asset, asset.type != "nft", let price = asset.price?.value?.value else { return ("", "") }
      let amount = AmountFormatting.decimalAmount(raw: pending.amountUnits, decimals: pending.decimals) ?? 0
      return ("\(AmountFormatting.plainString(amount)) \(pending.symbol)", "- " + AmountFormatting.nativeDisplay(amount * Decimal(price), currency: currency))
    }
    let outTypes = ["burn", "send", "deposit", "repay", "stake", "sale", "bridge", "bid", "speed_up", "revoke", "deployment", "contract_interaction"]
    let direction = transaction.direction ?? (outTypes.contains(type) ? "out" : "in")
    guard let change = changes.first(where: { $0.direction == direction && $0.asset?.type != "nft" }), let asset = change.asset else { return ("", "") }
    let amount = AmountFormatting.decimalAmount(raw: change.quantity ?? "0", decimals: asset.decimals ?? 18) ?? 0
    let balance = AmountFormatting.balanceDisplay(amount, decimals: asset.decimals ?? 18, symbol: asset.symbol ?? "")
    let price = asset.price.map { Decimal($0.value?.value ?? 0) } ?? 0
    let native = amount * price
    let sign = type == "send" ? "-" : type == "receive" ? "+" : direction == "out" ? "-" : "+"
    return native > 0 ? (balance, sign + AmountFormatting.nativeDisplay(native, currency: currency)) : (L.t("transactions.no_value"), sign + balance)
  }
  private func display(_ raw: String, asset: PlatformTransaction.ChangeAsset) -> String {
    let decimals = asset.decimals ?? 18
    return AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: raw, decimals: decimals) ?? 0, decimals: decimals, symbol: asset.symbol ?? "")
  }
  private static let types: Set<String> = [
    "burn", "cancel", "speed_up", "send", "receive", "withdraw", "deposit", "mint",
    "approve", "contract_interaction", "launch", "swap", "borrow", "claim", "deployment",
    "repay", "stake", "unstake", "purchase", "revoke", "delegate", "revoke_delegation",
    "sale", "bridge", "airdrop", "wrap", "unwrap", "bid"
  ]
}

struct ActivityRowModel: Identifiable {
  enum Source {
    case platform(PlatformActivityRowModel)
    case pending(PendingSend)
  }
  let source: Source

  func swapRetryPrefill(assets: [WalletAsset]) -> SwapPrefill {
    func asset(address: String, chainID: Int, symbol: String, name: String, decimals: Int,
               iconURL: URL?, isNative: Bool) -> WalletAsset {
      assets.first { $0.chainId == chainID && $0.address.caseInsensitiveCompare(address) == .orderedSame }
        ?? WalletAsset(token: address, chainId: chainID, chainName: nil, symbol: symbol, name: name,
                       decimals: decimals, iconURL: iconURL, primaryColor: nil, isNativeAsset: isNative)
    }
    switch source {
    case .pending(let pending):
      let address = pending.contract ?? EthereumAssetMetadata.address
      let input = asset(address: address, chainID: pending.chainID, symbol: pending.symbol, name: pending.assetName,
                        decimals: pending.decimals, iconURL: pending.iconURL, isNative: pending.contract == nil)
      let output = pending.swapOutput.map {
        asset(address: $0.address, chainID: $0.chainID ?? pending.chainID, symbol: $0.symbol, name: $0.name,
              decimals: $0.decimals, iconURL: $0.iconURL, isNative: $0.address.lowercased() == EthereumAssetMetadata.address)
      }
      return SwapPrefill(inputAsset: input, outputAsset: output)
    case .platform(let row):
      if row.changes.isEmpty,
         let pending = PendingSendStore.find(hash: row.transaction.hash, chainID: row.transaction.chainId.value) {
        return ActivityRowModel(source: .pending(pending)).swapRetryPrefill(assets: assets)
      }
      func changedAsset(_ direction: String) -> WalletAsset? {
        guard let token = row.changes.first(where: { $0.direction == direction })?.asset,
              let address = token.address else { return nil }
        return asset(address: address, chainID: token.chainId?.value ?? row.transaction.chainId.value,
                     symbol: token.symbol ?? "", name: token.name ?? "", decimals: token.decimals ?? 18,
                     iconURL: token.iconUrl.flatMap(URL.init(string:)), isNative: token.type == "native")
      }
      return SwapPrefill(inputAsset: changedAsset("out"), outputAsset: changedAsset("in"))
    }
  }

  var id: String {
    switch source {
    case .platform(let row): return row.id
    case .pending(let pending): return pending.id
    }
  }
  var date: Date? {
    switch source {
    case .platform(let row): return row.date
    case .pending(let pending): return pending.resolvedAt ?? pending.createdAt
    }
  }
  var isPending: Bool {
    switch source {
    case .platform(let row): return row.transaction.status == "pending"
    case .pending(let pending): return pending.resolution == nil
    }
  }
}

extension PendingSend {
  func activityValues(assets: [WalletAsset]?, currency: NativeCurrency) -> (String, String) {
    if action == "swap", let output = swapOutput {
      let outgoing = AmountFormatting.decimalAmount(raw: amountUnits, decimals: decimals) ?? 0
      let incoming = AmountFormatting.decimalAmount(raw: output.amountUnits, decimals: output.decimals) ?? 0
      return (AmountFormatting.balanceDisplay(outgoing, decimals: decimals, symbol: symbol),
              "+" + AmountFormatting.balanceDisplay(incoming, decimals: output.decimals, symbol: output.symbol))
    }
    if let selector = call?.data.prefix(4),
       selector.elementsEqual([0x42, 0x84, 0x2e, 0x0e]) || selector.elementsEqual([0xf2, 0x42, 0x43, 0x2a]) { return ("", "") }
    guard action == "send", resolution == nil,
          let asset = assets?.first(where: { $0.chainId == chainID && $0.address.caseInsensitiveCompare(contract ?? "eth") == .orderedSame }),
          let price = asset.priceUSD else { return ("", "") }
    let amount = AmountFormatting.decimalAmount(raw: amountUnits, decimals: decimals) ?? 0
    return ("\(AmountFormatting.plainString(amount)) \(symbol)", "- " + AmountFormatting.nativeDisplay(amount * Decimal(price), currency: currency))
  }
}

enum PendingTransactionMerge {
  static func unresolved(_ pending: [PendingSend], platform: [PlatformTransaction], receiptIDs: Set<String>) -> [PendingSend] {
    pending.filter { item in
      !receiptIDs.contains(item.id) && !platform.contains { transaction in
        transaction.chainId.value == item.chainID &&
          transaction.hash.caseInsensitiveCompare(item.hash) == .orderedSame
      }
    }
  }
}

struct ActivitySection: Identifiable {
  let title: String
  var rows: [ActivityRowModel]
  var id: String { title }
}

@MainActor @Observable final class ActivityStore {
  private(set) var rows: [ActivityRowModel] = []
  private(set) var pendingTransactions: [PendingSend] = []
  private(set) var hasPendingCashPurchases = false
  var hasPendingTransactions: Bool { !pendingTransactions.isEmpty || hasPendingCashPurchases }
  private(set) var isLoading = false
  private(set) var hasLoaded = false
  private(set) var error: String?
  private var cursor: String?
  private var loadedPageCount = 0
  private var address: String?
  private var currency: String?
  private var networks: [BackendNetwork] = []
  private var generation = 0
  private var minedPendingIDs: Set<String> = []
  private var pendingIndex = 0
  private var cashPendingIndex = 0
  private var pollCashNext = false
  private struct CachedActivity: Codable {
    let transactions: [PlatformTransaction]
    let cursor: String?
    let chainIDs: [Int]
    let pageCount: Int?
  }

  private struct TransactionStatusResponse: Decodable {
    struct Transaction: Decodable {
      let status: String
      let minedAt: String?
      var minedDate: Date? {
        guard let minedAt else { return nil }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: minedAt) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: minedAt)
      }
    }
    let result: Transaction?
  }

  private func transactionStatus(hash: String, chainID: Int, address: String) async throws -> TransactionStatusResponse.Transaction? {
    if let status = try await CashTestMode.transactionStatus(hash: hash) {
      return TransactionStatusResponse.Transaction(status: status, minedAt: nil)
    }
    do {
      let response: TransactionStatusResponse = try await PlatformClient().get(
        "/transactions/GetTransactionByHash",
        query: [
          URLQueryItem(name: "currency", value: NativeCurrency.selected.code.lowercased()),
          URLQueryItem(name: "hash", value: hash),
          URLQueryItem(name: "address", value: address),
          URLQueryItem(name: "chainIds", value: String(chainID))
        ]
      )
      return response.result
    } catch PlatformAPIError.http(404, _) {
      return nil
    }
  }

  init() {
    observePendingSends()
    guard let address = WalletDataCache.selectedAddress else { return }
    pendingTransactions = PendingSendStore.forAddress(address).filter { $0.resolution == nil }
    hasPendingCashPurchases = PendingCashPurchaseStore.forAddress(address).contains { $0.resolution == nil }
    restore(address: address)
  }

  private func observePendingSends() {
    withObservationTracking {
      _ = PendingSendStore.shared.records
      _ = PendingCashPurchaseStore.shared.records
    } onChange: { [weak self] in
      Task { @MainActor [weak self] in
        guard let self else { return }
        self.observePendingSends()
        self.mergePending(platform: self.platformTransactions)
      }
    }
  }


  private func restore(address: String) {
    currency = NativeCurrency.selected.code
    self.address = address
    networks = BackendNetworksStore.currentNetworks
    let cached = WalletDataCache.load(CachedActivity.self, name: "activity", address: address, currency: NativeCurrency.selected.code, version: 2, maxAge: 4 * 7 * 24 * 60 * 60)
    guard let cached, cached.chainIDs == networks.map(\.id) else {
      rows = []
      cursor = nil
      loadedPageCount = 0
      hasLoaded = false
      return
    }
    cursor = cached.cursor
    loadedPageCount = cached.pageCount ?? max(1, (cached.transactions.count + 29) / 30)
    hasLoaded = true
    mergePending(platform: cached.transactions)
  }

  private func persistActivity() {
    guard let address else { return }
    WalletDataCache.save(CachedActivity(transactions: platformTransactions, cursor: cursor, chainIDs: networks.map(\.id), pageCount: loadedPageCount), name: "activity", address: address, currency: NativeCurrency.selected.code, version: 2)
  }

  var hasNextPage: Bool { cursor?.isEmpty == false }

  var sections: [ActivitySection] {
    let calendar = Calendar.current
    let now = Date()
    let today = calendar.startOfDay(for: now)
    let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
    let month = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
    let previousMonthEnd = calendar.date(byAdding: .day, value: -1, to: month)!
    let year = calendar.date(from: calendar.dateComponents([.year], from: now))!
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: L.shared.language)
    var grouped: [String: [ActivityRowModel]] = [:]
    var order: [String] = []
    for row in rows.sorted(by: { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }) {
      let title: String
      if row.isPending { title = L.t("transactions.pending_title") }
      else if let date = row.date {
        if date > today { title = L.t("time.today_caps") }
        else if date > yesterday { title = L.t("time.yesterday_caps") }
        else if date > previousMonthEnd { title = L.t("time.this_month_caps") }
        else { formatter.dateFormat = date > year ? "MMMM" : "MMMM yyyy"; title = formatter.string(from: date).capitalized(with: formatter.locale) }
      } else { continue }
      if grouped[title] == nil { order.append(title) }
      grouped[title, default: []].append(row)
    }
    let pendingTitle = L.t("transactions.pending_title")
    if let pending = order.firstIndex(of: pendingTitle) { order.remove(at: pending); order.insert(pendingTitle, at: 0) }
    return order.map { ActivitySection(title: $0, rows: grouped[$0] ?? []) }
  }

  func refresh(address: String) async {
    generation += 1
    let requestGeneration = generation
    let selectedCurrency = NativeCurrency.selected.code
    let changedAccount = self.address?.caseInsensitiveCompare(address) != .orderedSame
    let changedCurrency = currency != selectedCurrency
    self.address = address
    isLoading = true
    error = nil
    if changedAccount || changedCurrency { restore(address: address); minedPendingIDs = [] }
    if changedAccount {
      pendingTransactions = PendingSendStore.forAddress(address).filter { $0.resolution == nil }
    }
    mergePending(platform: platformTransactions)
    do {
      let fetchedNetworks = try await BackendNetworksClient().fetchNetworks()
      let pageLimit = fetchedNetworks.map(\.id) == networks.map(\.id) ? max(1, loadedPageCount) : 1
      var transactions: [PlatformTransaction] = []
      var seen: Set<String> = []
      var nextCursor: String?
      var pageCount = 0
      repeat {
        let response = try await PlatformClient().fetchTransactions(address: address, currency: selectedCurrency, chainIds: fetchedNetworks.map(\.id), cursor: nextCursor)
        guard generation == requestGeneration, NativeCurrency.selected.code == selectedCurrency else { return }
        transactions += (response.result ?? []).filter { seen.insert("\($0.chainId.value)-\($0.hash.lowercased())").inserted }
        let previousCursor = nextCursor
        nextCursor = response.pagination?.cursor
        if nextCursor == previousCursor { nextCursor = nil }
        pageCount += 1
      } while pageCount < pageLimit && nextCursor?.isEmpty == false
      networks = fetchedNetworks
      mergePending(platform: transactions)
      cursor = nextCursor
      loadedPageCount = pageCount
      persistActivity()
      hasLoaded = true
      isLoading = false
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error.localizedDescription
      mergePending(platform: platformTransactions)
      hasLoaded = true
      isLoading = false
    }
  }

  func loadNextPage() async {
    guard !isLoading, let address, let cursor, !cursor.isEmpty else { return }
    let requestGeneration = generation
    isLoading = true
    error = nil
    do {
      let selectedCurrency = NativeCurrency.selected.code
      let response = try await PlatformClient().fetchTransactions(address: address, currency: selectedCurrency, chainIds: networks.map(\.id), cursor: cursor)
      guard generation == requestGeneration, currency == selectedCurrency, NativeCurrency.selected.code == selectedCurrency else { return }
      let existing = platformTransactions
      var seen = Set(existing.map { "\($0.chainId.value)-\($0.hash.lowercased())" })
      let added = (response.result ?? []).filter { seen.insert("\($0.chainId.value)-\($0.hash.lowercased())").inserted }
      mergePending(platform: existing + added)
      self.cursor = response.pagination?.cursor == cursor ? nil : response.pagination?.cursor
      loadedPageCount += 1
      persistActivity()
      isLoading = false
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error.localizedDescription
      isLoading = false
    }
  }
  private var platformTransactions: [PlatformTransaction] {
    let cashIDs = Set(address.map { PendingCashPurchaseStore.forAddress($0).map(\.id) } ?? [])
    return rows.compactMap {
      if case .platform(let item) = $0.source, !cashIDs.contains(item.id) { return item.transaction }
      return nil
    }
  }

  func clearAccount() {
    generation += 1
    address = nil
    pendingTransactions = []
    hasPendingCashPurchases = false
    rows = []
    hasLoaded = false
    isLoading = false
    cursor = nil
    loadedPageCount = 0
    minedPendingIDs = []
  }

  func pendingCashPurchaseSaved(_ purchase: PendingCashPurchase) {
    guard address?.caseInsensitiveCompare(purchase.walletAddress) == .orderedSame else { return }
    mergePending(platform: platformTransactions)
  }


  func pollPending(address: String) async throws -> Bool {
    guard self.address?.caseInsensitiveCompare(address) == .orderedSame else { return false }
    let pending = PendingSendStore.forAddress(address).filter { $0.resolution == nil }
    let cash = PendingCashPurchaseStore.forAddress(address).filter { $0.resolution == nil }
    if !cash.isEmpty && (pending.isEmpty || pollCashNext) {
      pollCashNext = false
      let purchase = cash[cashPendingIndex % cash.count]
      cashPendingIndex = (cashPendingIndex + 1) % cash.count
      let requestGeneration = generation
      guard let status = try await transactionStatus(hash: purchase.hash, chainID: purchase.chainID, address: address),
            status.status == "confirmed" || status.status == "failed",
            !Task.isCancelled, generation == requestGeneration,
            var current = PendingCashPurchaseStore.find(id: purchase.id), current.resolution == nil else { return false }
      current.resolution = status.status
      current.resolvedAt = status.minedDate
      PendingCashPurchaseStore.save(current)
      mergePending(platform: platformTransactions)
      return true
    }
    pollCashNext = !cash.isEmpty
    guard !pending.isEmpty else { pendingIndex = 0; return false }
    let item = pending[pendingIndex % pending.count]
    pendingIndex = (pendingIndex + 1) % pending.count
    if let executionID = item.relayExecutionID {
      let requestGeneration = generation
      let status = try await DelegationExecutionService(remoteConfig: .shared).status(executionId: executionID)
      guard !Task.isCancelled, generation == requestGeneration,
            var current = PendingSendStore.find(hash: item.hash, chainID: item.chainID), current.resolution == nil else { return false }
      let oldHash = current.hash
      let oldDestinationHashes = current.relayDestinationTxHashes
      if let origin = status.originHash { current.hash = origin }
      if !status.destinationHashes.isEmpty { current.relayDestinationTxHashes = status.destinationHashes }
      if status.status == "CONFIRMED" { current.resolution = "confirmed" }
      if status.status == "FAILED" || status.status == "REVERTED" { current.resolution = "failed" }
      if current.resolution == nil, current.hash != executionID,
         let status = try await transactionStatus(hash: current.hash, chainID: current.chainID, address: address),
         status.status == "confirmed" || status.status == "failed" {
        guard !Task.isCancelled, generation == requestGeneration,
              PendingSendStore.find(hash: oldHash, chainID: item.chainID)?.resolution == nil else { return false }
        current.resolution = status.status
        current.resolvedAt = status.minedDate
      }
      if current.resolution != nil || current.hash != oldHash || current.relayDestinationTxHashes != oldDestinationHashes {
        PendingSendStore.save(current)
        if current.resolution != nil { minedPendingIDs.insert(current.id) }
        mergePending(platform: platformTransactions)
      }
      return current.resolution != nil
    }
    let requestGeneration = generation
    guard let status = try await transactionStatus(hash: item.hash, chainID: item.chainID, address: address),
          status.status == "confirmed" || status.status == "failed",
          !Task.isCancelled, generation == requestGeneration,
          var current = PendingSendStore.find(hash: item.hash, chainID: item.chainID),
          current.resolution == nil else { return false }
    current.resolution = status.status
    current.resolvedAt = status.minedDate
    PendingSendStore.save(current)
    minedPendingIDs.insert(item.id)
    mergePending(platform: platformTransactions)
    return true
  }

  private func mergePending(platform: [PlatformTransaction], receiptIDs: Set<String> = []) {
    guard let address else { return }
    let all = PendingSendStore.forAddress(address)
    let resolvedIDs = Set(all.filter { $0.resolution != nil }.map(\.id)).union(minedPendingIDs).union(receiptIDs)
    let visiblePlatform = platform.filter { transaction in
      transaction.status != "pending" || !resolvedIDs.contains("\(transaction.chainId.value)-\(transaction.hash.lowercased())")
    }
    let unresolved = PendingTransactionMerge.unresolved(all.filter { $0.resolution == nil }, platform: visiblePlatform, receiptIDs: resolvedIDs)
    let resolved = all.filter { pending in
      guard pending.resolution != nil else { return false }
      let indexed = visiblePlatform.contains {
        $0.status != "pending" && $0.chainId.value == pending.chainID &&
          $0.hash.caseInsensitiveCompare(pending.hash) == .orderedSame
      }
      if indexed && pending.swapOutput == nil { PendingSendStore.remove(pending) }
      return !indexed
    }
    pendingTransactions = PendingSendStore.forAddress(address).filter { $0.resolution == nil }
    var cashIDs = Set<String>()
    var purchaseDescriptions: [String: String] = [:]
    let purchases = PendingCashPurchaseStore.forAddress(address).compactMap { purchase -> PlatformTransaction? in
      if let indexed = visiblePlatform.first(where: {
        ($0.status == "confirmed" || $0.status == "failed") && $0.chainId.value == purchase.chainID && $0.hash.caseInsensitiveCompare(purchase.hash) == .orderedSame
      }) {
        if purchase.resolution == nil {
          var settled = purchase
          settled.resolution = indexed.status
          settled.resolvedAt = Date()
          PendingCashPurchaseStore.save(settled)
        }
        PendingCashPurchaseStore.remove(purchase)
        return nil
      }
      cashIDs.insert(purchase.id)
      purchaseDescriptions[purchase.id] = purchase.description
      return purchase.platformTransaction
    }
    hasPendingCashPurchases = PendingCashPurchaseStore.forAddress(address).contains { $0.resolution == nil }
    let history = visiblePlatform.filter { !cashIDs.contains("\($0.chainId.value)-\($0.hash.lowercased())") }
    rows = (unresolved + resolved).sorted { $0.createdAt > $1.createdAt }.map { ActivityRowModel(source: .pending($0)) } + makeRows(purchases + history, purchaseDescriptions: purchaseDescriptions)
  }
  private func makeRows(_ transactions: [PlatformTransaction], purchaseDescriptions: [String: String]) -> [ActivityRowModel] {
    let byID = Dictionary(networks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    return transactions.map {
      let id = "\($0.chainId.value)-\($0.hash)"
      return ActivityRowModel(source: .platform(PlatformActivityRowModel(transaction: $0, network: byID[$0.chainId.value], purchaseDescription: purchaseDescriptions[id])))
    }
  }
}
