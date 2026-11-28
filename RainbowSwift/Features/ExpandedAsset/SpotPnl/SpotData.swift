// Port of src/features/spot-pnl/ui/SpotPnlSheet.tsx
import Foundation
struct SpotTrade: Decodable {
  let address: String?
  let purchasedTokenBalance: SpotNumber?
  let tokenAcquisitionCostUsd: SpotNumber?
  let tokenAmountSold1y: SpotNumber?
  let amountSoldUsd1y: SpotNumber?
  let realizedProfitUsd1y: SpotNumber?
  let tokenBalanceLive: SpotNumber?
}

struct SpotNumber: Decodable {
  let value: Decimal
  init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if let s = try? c.decode(String.self), let n = Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) { value = n }
    else if let n = try? c.decode(Decimal.self) { value = n }
    else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "Invalid decimal") }
  }
}

struct SpotHolder: Identifiable {
  let address: String
  let value: Decimal
  let percentage: Decimal?
  let subtitle: String?
  let trade: SpotTrade?
  var id: String { address }
}

struct SpotHolderLists {
  var holding: [SpotHolder] = []
  var unrealized: [SpotHolder] = []
  var realized: [SpotHolder] = []
  var isEmpty: Bool { holding.isEmpty && unrealized.isEmpty && realized.isEmpty }
}

enum SpotData {
  private static let fields = "address purchasedTokenBalance tokenAcquisitionCostUsd tokenAmountSold1y amountSoldUsd1y realizedProfitUsd1y lastTransactionAt tokenBalanceLive"
  private struct Envelope<T: Decodable>: Decodable { let data: T?; let errors: [GraphError]? }
  private struct GraphError: Decodable { let message: String }
  private struct Holder: Decodable {
    struct Wallet: Decodable { let category: String?; let identityLabels: [String]? }
    let address: String; let balance: SpotNumber; let wallet: Wallet?
  }
  private struct Response: Decodable {
    struct Holders: Decodable { let status: String; let items: [Holder] }
    struct Token: Decodable { struct Info: Decodable { let totalSupply: SpotNumber? }; let decimals: Int; let info: Info? }
    struct Price: Decodable { let priceUsd: SpotNumber? }
    struct Traders: Decodable { let results: [SpotTrade] }
    let holders: Holders; let token: Token?; let prices: [Price?]; let unrealized: Traders; let realized: Traders
  }
  private struct TradeResponse: Decodable { struct Traders: Decodable { let results: [SpotTrade] }; let filterTokenWallets: Traders }

  private static func request<T: Decodable>(_ query: String, variables: [String: Any]) async throws -> T {
    guard !Env.platformAPIKey.isEmpty, let base = URL(string: Env.platformBaseURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: base.appendingPathComponent("v1/proxy/codex"), timeoutInterval: 15)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.platformAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
    let envelope: Envelope<T> = try await decodeSuccessfulResponse(request)
    guard envelope.errors?.isEmpty != false, let data = envelope.data else { throw URLError(.badServerResponse) }
    return data
  }

  static func trade(asset: WalletAsset, wallet: String) async throws -> SpotTrade? {
    let query = "query FilterTokenWallets($wallets: [String], $tokenId: String!, $limit: Int!) { filterTokenWallets(input: { wallets: $wallets, tokenIds: [$tokenId], limit: $limit }) { results { \(fields) } } }"
    let response: TradeResponse = try await request(query, variables: ["wallets": [wallet], "tokenId": "\(asset.address):\(asset.chainId)", "limit": 1])
    return response.filterTokenWallets.results.first
  }

  static func holders(asset: WalletAsset, filter: Any?, currency: NativeCurrency) async throws -> SpotHolderLists {
    let query = """
    query TopHolders($tokenId: String!, $address: String!, $networkId: Int!, $excludeLabels: [String]) {
      holders(input: { tokenId: $tokenId, limit: 200, sort: { attribute: BALANCE, direction: DESC } }) { status items { address balance wallet { category identityLabels } } }
      token(input: { address: $address, networkId: $networkId }) { decimals info { totalSupply } }
      prices: getTokenPrices(inputs: [{ address: $address, networkId: $networkId }]) { priceUsd }
      unrealized: filterTokenWallets(input: { tokenIds: [$tokenId], limit: 200, excludeLabels: $excludeLabels, rankings: [{ attribute: purchasedTokenBalance, direction: DESC }], filtersV2: { purchasedTokenBalance: { gt: 0 }, tokenBalance: { gt: 0 }, tokenAcquisitionCostUsd: { gt: 0 } } }) { results { \(fields) } }
      realized: filterTokenWallets(input: { tokenIds: [$tokenId], limit: 10, excludeLabels: $excludeLabels, rankings: [{ attribute: realizedProfitUsd1y, direction: DESC }], filtersV2: { tokenAmountSold1y: { gt: 0 } } }) { results { \(fields) } }
    }
    """
    let configured = filter as? [String: Any]
    let categories: [String]
    let excluded: [String]
    if let configuredCategories = configured?["categories"] as? [String],
       let configuredExcluded = configured?["excludedLabels"] as? [String] {
      categories = configuredCategories
      excluded = configuredExcluded
    } else {
      categories = ["NORMIE"]
      excluded = ["BOT", "MEV_BOT", "BRIDGE", "DEX"]
    }
    let response: Response = try await request(query, variables: ["tokenId": "\(asset.address):\(asset.chainId)", "address": asset.address, "networkId": asset.chainId, "excludeLabels": excluded])
    let price = response.prices.first.flatMap { $0?.priceUsd?.value } ?? 0
    var lists = SpotHolderLists()
    let traders = response.unrealized.results + response.realized.results
    if price > 0, let token = response.token, response.holders.status == "ENABLED" {
      let supply = token.info?.totalSupply?.value ?? 0
      for holder in response.holders.items {
        guard let category = holder.wallet?.category, categories.contains(category),
              !(holder.wallet?.identityLabels ?? []).contains(where: excluded.contains) else { continue }
        let balance = AmountFormatting.decimalAmount(raw: NSDecimalNumber(decimal: holder.balance.value).stringValue, decimals: token.decimals) ?? 0
        lists.holding.append(SpotHolder(address: holder.address, value: balance * price, percentage: supply > 0 ? balance / supply * 100 : 0, subtitle: nil, trade: traders.first { $0.address?.lowercased() == holder.address.lowercased() }))
        if lists.holding.count == 10 { break }
      }
    }
    if price > 0 {
      lists.unrealized = response.unrealized.results.compactMap { trade in
        guard let address = trade.address, let pnl = SpotCalculation(trade: trade, balance: trade.tokenBalanceLive?.value ?? 0, price: price), let position = pnl.position, position.value >= 1 else { return nil }
        return SpotHolder(address: address, value: position.amount, percentage: position.percentage, subtitle: AmountFormatting.nativeDisplay(pnl.avgEntry, currency: currency), trade: trade)
      }.sorted { $0.value > $1.value }.prefix(10).map { $0 }
    }
    lists.realized = response.realized.results.compactMap { trade in
      guard let address = trade.address else { return nil }
      let profit = trade.realizedProfitUsd1y?.value ?? 0
      let cost = (trade.amountSoldUsd1y?.value ?? 0) - profit
      return SpotHolder(address: address, value: profit, percentage: cost > 0 ? profit / cost * 100 : nil, subtitle: nil, trade: trade)
    }
    return lists
  }
}
struct SpotCalculation {
  struct Position { let value: Decimal; let amount: Decimal; let percentage: Decimal; let cost: Decimal }
  let position: Position?
  let invested: Decimal
  let avgEntry: Decimal
  let avgExit: Decimal?
  let realized: Decimal?
  let realizedPercentage: Decimal?
  let totalPercentage: Decimal?
  let excluded: Decimal
  init?(trade: SpotTrade, balance: Decimal, price: Decimal) {
    let purchased = trade.purchasedTokenBalance?.value ?? 0
    let cost = trade.tokenAcquisitionCostUsd?.value ?? 0
    let sold = trade.tokenAmountSold1y?.value ?? 0
    let proceeds = trade.amountSoldUsd1y?.value ?? 0
    let profit = trade.realizedProfitUsd1y?.value ?? 0
    let soldCost = proceeds - profit
    realized = sold > 0 ? profit : nil
    realizedPercentage = sold > 0 && soldCost > 0 ? profit / soldCost * 100 : nil
    if purchased > 0 && balance > 0 {
      guard price > 0 && cost > 0 else { return nil }
      let held = min(purchased, balance)
      let heldCost = cost * held / purchased
      let value = held * price
      let amount = value - heldCost
      position = Position(value: value, amount: amount, percentage: amount / heldCost * 100, cost: heldCost)
      totalPercentage = sold > 0 && heldCost + soldCost > 0 ? (amount + profit) / (heldCost + soldCost) * 100 : nil
      invested = heldCost; avgEntry = cost / purchased; avgExit = nil; excluded = balance - held
    } else {
      guard sold > 0 else { return nil }
      totalPercentage = nil
      position = nil; invested = soldCost; avgEntry = soldCost / sold; avgExit = proceeds / sold; excluded = balance
    }
  }
}
