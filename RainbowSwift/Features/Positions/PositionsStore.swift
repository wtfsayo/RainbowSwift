// Port of src/features/positions/stores/positionsStore.ts
import Foundation
import Observation

// Wire representation of /v1/positions/ListPositions. Protobuf JSON omits empty fields.
struct PositionsResponse: Codable {
  struct Result: Codable {
    let positions: [PositionProtocol]?
    let uniqueTokens: [String]?
    let stats: PositionAggregateStats?
  }
  let result: Result?
  let errors: [String]?
}

struct PositionAggregateStats: Codable {
  let totals: PositionTotals?
  let canonicalProtocol: [String: PositionProtocolStats]?
}

struct PositionProtocolStats: Codable {
  let canonicalProtocolName: String?
  let protocolIds: [String]?
  let totals: PositionTotals?
  let totalsByChain: [String: PositionTotals]?
}

struct PositionTotals: Codable {
  let netTotal: String?
  let totalLocked: String?
  let totalDeposits: String?
  let totalBorrows: String?
  let totalRewards: String?
  let overallTotal: String?
}

struct PositionProtocol: Codable, Identifiable {
  struct Dapp: Codable {
    let name: String?
    let url: String?
    let iconUrl: String?
    let colors: PlatformAsset.Colors?
  }
  let id: String
  let protocolName: String
  let canonicalProtocolName: String
  let protocolVersion: String?
  let chainId: LossyInt
  let tvl: String?
  let portfolioItems: [PositionPortfolioItem]?
  let dapp: Dapp?
}

struct PositionPortfolioItem: Codable {
  struct Stats: Codable {
    let assetValue: String?
    let debtValue: String?
    let netValue: String?
  }
  struct Pool: Codable {
    let id: String?
    let chainId: LossyInt?
  }
  struct Detail: Codable {
    let supplyTokenList: [PositionToken]?
    let rewardTokenList: [PositionToken]?
    let borrowTokenList: [PositionToken]?
    let tokenList: [PositionToken]?
    let description: String?
    let unlockTime: String?
    let healthRate: Double?
    let debtRatio: String?
  }
  let stats: Stats?
  let updateTime: String?
  let name: String?
  let detailTypes: [String]?
  let pool: Pool?
  let positionIndex: String?
  let detail: Detail?
  let assetDict: [String: String]?
}

struct PositionToken: Codable {
  let asset: PlatformAsset?
  let amount: String?
  let assetValue: String?
  let isCollateral: Bool?
  let claimableAmount: String?
}

@MainActor @Observable
final class PositionsStore {
  private(set) var response: PositionsResponse?
  private(set) var error: Error?
  private(set) var isLoading = false
  private(set) var positions: DisplayPositions?
  private var generation = 0
  private let client: PlatformClient
  private var cacheKey: String?

  init(client: PlatformClient = PlatformClient()) {
    self.client = client
    if let address = WalletDataCache.selectedAddress {
      restore(address: address, currency: NativeCurrency.selected.code)
    }
  }

  func load(address: String, currency: String, chainIds: [Int]) async {
    let key = address.lowercased() + "|" + currency.lowercased()
    if cacheKey != key { restore(address: address, currency: currency) }
    generation += 1
    let requestGeneration = generation
    error = nil
    isLoading = positions == nil
    do {
      let result: PositionsResponse = try await client.get(
        "/positions/ListPositions",
        query: [
          URLQueryItem(name: "address", value: address.lowercased()),
          URLQueryItem(name: "currency", value: currency.lowercased()),
          URLQueryItem(name: "chainIds", value: chainIds.map(String.init).joined(separator: ",")),
        ],
        timeout: 30
      )
      guard generation == requestGeneration else { return }
      guard result.result != nil else { throw PositionsStoreError.invalidResponse }
      response = result
      let selectedCurrency = NativeCurrency.all.first { $0.code.caseInsensitiveCompare(currency) == .orderedSame } ?? .usd
      positions = PositionsTransform.transform(result, currency: selectedCurrency)
      WalletDataCache.save(result, name: "positions", address: address, currency: currency, version: 3)
      isLoading = false
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error
      isLoading = false
    }
  }

  func restore(address: String, currency: String) {
    guard cacheKey != address.lowercased() + "|" + currency.lowercased() else { return }
    generation += 1
    isLoading = false
    cacheKey = address.lowercased() + "|" + currency.lowercased()
    response = WalletDataCache.load(PositionsResponse.self, name: "positions", address: address, currency: currency, version: 3, maxAge: 2 * 24 * 60 * 60)
    let selected = NativeCurrency.all.first { $0.code.caseInsensitiveCompare(currency) == .orderedSame } ?? .usd
    positions = response.map { PositionsTransform.transform($0, currency: selected) }
  }
}

enum PositionsStoreError: Error {
  case invalidResponse
}

struct PositionValue {
  let amount: String
  let display: String

  init(_ amount: String, currency: NativeCurrency) {
    self.amount = amount
    self.display = AmountFormatting.nativeDisplay(Decimal(string: amount) ?? 0, currency: currency)
  }
}

struct PositionDisplayTotals {
  var total: PositionValue
  let deposits: PositionValue
  let borrows: PositionValue
  let rewards: PositionValue
  let locked: PositionValue

  init(_ totals: PositionTotals?, currency: NativeCurrency) {
    total = PositionValue(totals?.overallTotal ?? "0", currency: currency)
    deposits = PositionValue(totals?.totalDeposits ?? "0", currency: currency)
    borrows = PositionValue(totals?.totalBorrows ?? "0", currency: currency)
    rewards = PositionValue(totals?.totalRewards ?? "0", currency: currency)
    locked = PositionValue(totals?.totalLocked ?? "0", currency: currency)
  }
}

struct PositionUnderlying {
  let asset: PlatformAsset
  let quantity: String
  let value: PositionValue
}

struct PositionItem {
  let asset: PlatformAsset
  let quantity: String
  let value: PositionValue
  let underlying: [PositionUnderlying]
  let dappVersion: String?
  let poolAddress: String?
  var apy: String?
  var name: String?
  var healthRate: Double?
  var debtRatio: String?
  var unlockAt: String?
  var isLP = false
  var isLocked = false
  var rangeStatus: String?
  var allocation: [Int]?
  var allocationDisplay: String? { allocation?.map { "\($0)%" }.joined(separator: " / ") }
}

struct DisplayPosition: Identifiable {
  var id: String { type }
  let type: String
  let protocolName: String
  var protocolVersion: String?
  let dapp: PositionProtocol.Dapp?
  var totals: PositionDisplayTotals
  var deposits: [PositionItem] = []
  var pools: [PositionItem] = []
  var stakes: [PositionItem] = []
  var borrows: [PositionItem] = []
  var rewards: [PositionItem] = []
  var dappName: String {
    let raw = (dapp?.name).flatMap { $0.isEmpty ? nil : $0 } ?? type
    return raw.replacingOccurrences(of: #"\s+v\d+$"#, with: "", options: [.regularExpression, .caseInsensitive])
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

struct DisplayPositions {
  let positions: [DisplayPosition]
  let totals: PositionDisplayTotals
}

enum PositionsTransform {
  private static let unsupportedNames: Set<String> = [
    "PERPETUALS", "OPTIONS_BUYER", "OPTIONS_SELLER", "INSURANCE_BUYER", "INSURANCE_SELLER",
    "NFT_STAKED", "NFT_LIQUIDITY_POOL", "NFT_LENDING", "NFT_FRACTION", "NFT_P2P_BORROWER", "NFT_P2P_LENDER",
  ]
  private static let concentrated: Set<String> = [
    "uniswap-v3", "uniswap-v4", "pancakeswap-v3", "algebra", "kyberswap-elastic",
    "velodrome-v3", "velodrome-slipstream", "aerodrome-slipstream", "aerodrome-v3",
    "sushiswap-v3", "trader-joe-v2.1", "trader-joe-liquidity-book", "traderjoe-v2.1",
    "traderjoe-liquidity-book", "maverick", "maverick-amm", "ambient", "ambient-finance",
    "crocswap", "iziswap", "izumi", "quickswap-v3", "ekubo",
  ]

  static func filtered(_ item: PositionPortfolioItem) -> Bool {
    let name = (item.name ?? "").replacingOccurrences(of: "POSITION_NAME_", with: "")
    if unsupportedNames.contains(name) { return true }
    if (item.detailTypes ?? []).contains(where: { $0 == "DETAIL_TYPE_UNSPECIFIED" || $0 == "UNRECOGNIZED" }) { return true }
    // RN features/positions/stores/transform/filter.ts:42-44 excludes these derivatives.
    return ["stETH", "wstETH", "rETH"].contains(item.detail?.description ?? "")
  }

  static func allocation(_ assets: [PositionUnderlying]) -> [Int] {
    guard assets.count > 1 else { return [100] }
    let values = assets.map { Double($0.value.amount) ?? 0 }
    let total = values.reduce(0, +)
    guard total != 0 else { return assets.count > 2 ? [50, 50, 0] : [50, 50] }
    let rounded = values.map { Int(floor($0 / total * 100 + 0.5)) }
    var result = assets.count > 2 ? [rounded[0], rounded[1], rounded.dropFirst(2).reduce(0, +)] : rounded
    result[0] += 100 - result.reduce(0, +)
    return result
  }

  private static func underlying(_ tokens: [PositionToken], currency: NativeCurrency, threshold: Bool) -> [PositionUnderlying] {
    tokens.compactMap { token in
      guard let asset = token.asset else { return nil }
      let value = token.assetValue ?? "0"
      if threshold {
        let amount = Double(value) ?? .nan
        if amount != 0 && !(amount >= 0.01) { return nil }
      }
      return PositionUnderlying(asset: asset, quantity: token.amount ?? "0", value: PositionValue(value, currency: currency))
    }
  }

  private static func items(_ tokens: [PositionToken], item: PositionPortfolioItem, source: PositionProtocol,
                            currency: NativeCurrency, threshold: Bool, reward: Bool = false, pool: Bool = false,
                            locked: Bool = false) -> [PositionItem] {
    let assets = underlying(tokens, currency: currency, threshold: threshold)
    if pool {
      guard let first = assets.first else { return [] }
      let canonical = source.canonicalProtocolName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
      let withVersion = canonical + "-" + (source.protocolVersion?.lowercased() ?? "")
      let isConcentrated = concentrated.contains(canonical) || concentrated.contains(withVersion)
      let range = !isConcentrated ? "full_range" :
        (assets.count < 2 || assets.contains { (Double($0.quantity) ?? 0) == 0 } ? "out_of_range" : "in_range")
      var result = PositionItem(asset: first.asset, quantity: tokens.first?.amount ?? "0",
                                value: PositionValue(item.stats?.assetValue ?? "0", currency: currency),
                                underlying: assets, dappVersion: source.protocolVersion, poolAddress: item.pool?.id)
      result.isLP = true
      result.isLocked = locked
      result.rangeStatus = range
      result.allocation = allocation(assets)
      return [result]
    }
    return assets.map { asset in
      var result = PositionItem(asset: asset.asset, quantity: asset.quantity, value: asset.value,
                                underlying: reward ? [] : [asset], dappVersion: source.protocolVersion,
                                poolAddress: reward ? nil : item.pool?.id)
      result.isLocked = locked
      return result
    }
  }

  static func transform(_ response: PositionsResponse, currency: NativeCurrency = .usd,
                        threshold: Bool = true) -> DisplayPositions {
    guard let sources = response.result?.positions, !sources.isEmpty else {
      return DisplayPositions(positions: [], totals: PositionDisplayTotals(nil, currency: currency))
    }
    var grouped: [String: DisplayPosition] = [:]
    var order: [String] = []
    var totalFiltered = 0.0
    for source in sources {
      let key = source.canonicalProtocolName
      if grouped[key] == nil {
        let protocolName = source.protocolVersion.map { key + "-" + $0.lowercased() } ?? key
        grouped[key] = DisplayPosition(type: key, protocolName: protocolName, protocolVersion: source.protocolVersion,
                                       dapp: source.dapp, totals: PositionDisplayTotals(response.result?.stats?.canonicalProtocol?[key]?.totals, currency: currency))
        order.append(key)
      }
      guard var position = grouped[key] else { continue }
      if position.protocolVersion == nil { position.protocolVersion = source.protocolVersion }
      var filteredValue = 0.0
      for item in source.portfolioItems ?? [] {
        if filtered(item) {
          filteredValue += Double(item.stats?.netValue ?? "0") ?? 0
          continue
        }
        guard let detail = item.detail, let kind = item.detailTypes?.last else { continue }
        let description = detail.description.flatMap { $0.isEmpty || $0.hasPrefix("#") ? nil : $0 }
        let supply = detail.supplyTokenList ?? []
        let borrow = detail.borrowTokenList ?? []
        let rewards = detail.rewardTokenList ?? []
        func decorate(_ values: [PositionItem]) -> [PositionItem] {
          values.map { value in
            var value = value
            switch kind {
            case "DETAIL_TYPE_COMMON": value.name = description
            case "DETAIL_TYPE_LENDING": value.healthRate = detail.healthRate
            case "DETAIL_TYPE_LEVERAGED_FARMING": value.debtRatio = detail.debtRatio
            case "DETAIL_TYPE_LOCKED": value.name = description; value.unlockAt = detail.unlockTime
            default: break
            }
            return value
          }
        }
        switch kind {
        case "DETAIL_TYPE_COMMON":
          if supply.count > 1 {
            position.pools += decorate(items(supply, item: item, source: source, currency: currency, threshold: threshold, pool: true))
          } else {
            position.deposits += decorate(items(supply, item: item, source: source, currency: currency, threshold: threshold))
          }
        case "DETAIL_TYPE_LENDING":
          position.deposits += decorate(items(supply, item: item, source: source, currency: currency, threshold: threshold))
        case "DETAIL_TYPE_LEVERAGED_FARMING", "DETAIL_TYPE_LOCKED":
          position.stakes += decorate(items(supply, item: item, source: source, currency: currency, threshold: threshold,
                                            pool: supply.count > 1, locked: kind == "DETAIL_TYPE_LOCKED"))
        default: break
        }
        if ["DETAIL_TYPE_COMMON", "DETAIL_TYPE_LENDING", "DETAIL_TYPE_LEVERAGED_FARMING"].contains(kind) {
          position.borrows += decorate(items(borrow, item: item, source: source, currency: currency, threshold: threshold))
        }
        let rewardTokens: [PositionToken]
        switch kind {
        case "DETAIL_TYPE_REWARD": rewardTokens = detail.tokenList ?? []
        case "DETAIL_TYPE_VESTING": rewardTokens = detail.tokenList ?? rewards
        case "DETAIL_TYPE_COMMON", "DETAIL_TYPE_LENDING", "DETAIL_TYPE_LEVERAGED_FARMING", "DETAIL_TYPE_LOCKED": rewardTokens = rewards
        default: rewardTokens = []
        }
        position.rewards += decorate(items(rewardTokens, item: item, source: source, currency: currency, threshold: threshold, reward: true))
      }
      if filteredValue > 0 {
        let adjusted = (Double(position.totals.total.amount) ?? 0) - filteredValue
        position.totals.total = PositionValue(String(adjusted), currency: currency)
      }
      totalFiltered += filteredValue
      grouped[key] = position
    }
    func sorted(_ values: [PositionItem]) -> [PositionItem] {
      values.sorted { (Double($0.value.amount) ?? 0) > (Double($1.value.amount) ?? 0) }
    }
    // RN features/positions/stores/transform/filter.ts:12 excludes Hyperliquid.
    var positions: [DisplayPosition] = order.compactMap { key in
      guard var position = grouped[key], key.lowercased() != "hyperliquid",
            !threshold || (Double(position.totals.total.amount) ?? 0) >= 1,
            !position.deposits.isEmpty || !position.pools.isEmpty || !position.stakes.isEmpty ||
              !position.borrows.isEmpty || !position.rewards.isEmpty else { return nil }
      position.deposits = sorted(position.deposits)
      position.pools = sorted(position.pools)
      position.stakes = sorted(position.stakes)
      position.borrows = sorted(position.borrows)
      position.rewards = sorted(position.rewards)
      return position
    }
    positions.sort { (Double($0.totals.total.amount) ?? 0) > (Double($1.totals.total.amount) ?? 0) }
    var totals = PositionDisplayTotals(response.result?.stats?.totals, currency: currency)
    if totalFiltered > 0 {
      totals.total = PositionValue(String((Double(totals.total.amount) ?? 0) - totalFiltered), currency: currency)
    }
    return DisplayPositions(positions: positions, totals: totals)
  }
}

extension UserAssetsStore {
  static func chainsWithBalance(assets: [WalletAsset], positions: DisplayPositions?) -> [Int] {
    let poolAddresses = Set((positions?.positions ?? []).flatMap {
      ($0.deposits + $0.pools + $0.stakes + $0.borrows + $0.rewards).compactMap { $0.poolAddress?.lowercased() }
    })
    var balances: [Int: Decimal] = [:]
    for asset in assets where !poolAddresses.contains(asset.address.lowercased()) {
      balances[asset.chainId, default: 0] += asset.nativeValue
    }
    return balances.compactMap { $0.value == 0 ? nil : $0.key }
  }
}
