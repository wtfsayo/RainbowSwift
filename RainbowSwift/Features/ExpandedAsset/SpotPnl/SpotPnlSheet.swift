// Port of src/features/spot-pnl/ui/SpotPnlSheet.tsx
// Top holders: tabs height 36, gap 8; rows height 58, rank width 40, avatar 32, gap 12.
// PnL panel: radius 38, header inset 22 and top 22, coin 30; content top 44,
// cards radius 22, gap 12, figures inset 4 and vertical 20; empty/loading height 252.
import SwiftUI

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

  static func holders(asset: WalletAsset) async throws -> SpotHolderLists {
    let query = """
    query TopHolders($tokenId: String!, $address: String!, $networkId: Int!, $excludeLabels: [String]) {
      holders(input: { tokenId: $tokenId, limit: 200, sort: { attribute: BALANCE, direction: DESC } }) { status items { address balance wallet { category identityLabels } } }
      token(input: { address: $address, networkId: $networkId }) { decimals info { totalSupply } }
      prices: getTokenPrices(inputs: [{ address: $address, networkId: $networkId }]) { priceUsd }
      unrealized: filterTokenWallets(input: { tokenIds: [$tokenId], limit: 200, excludeLabels: $excludeLabels, rankings: [{ attribute: purchasedTokenBalance, direction: DESC }], filtersV2: { purchasedTokenBalance: { gt: 0 }, tokenBalance: { gt: 0 }, tokenAcquisitionCostUsd: { gt: 0 } } }) { results { \(fields) } }
      realized: filterTokenWallets(input: { tokenIds: [$tokenId], limit: 10, excludeLabels: $excludeLabels, rankings: [{ attribute: realizedProfitUsd1y, direction: DESC }], filtersV2: { tokenAmountSold1y: { gt: 0 } } }) { results { \(fields) } }
    }
    """
    let excluded = ["BOT", "MEV_BOT", "BRIDGE", "DEX"]
    let response: Response = try await request(query, variables: ["tokenId": "\(asset.address):\(asset.chainId)", "address": asset.address, "networkId": asset.chainId, "excludeLabels": excluded])
    let price = response.prices.first.flatMap { $0?.priceUsd?.value } ?? 0
    var lists = SpotHolderLists()
    let traders = response.unrealized.results + response.realized.results
    if price > 0, let token = response.token, response.holders.status == "ENABLED" {
      let supply = token.info?.totalSupply?.value ?? 0
      for holder in response.holders.items {
        guard holder.wallet?.category == "NORMIE", !(holder.wallet?.identityLabels ?? []).contains(where: excluded.contains) else { continue }
        let balance = AmountFormatting.decimalAmount(raw: NSDecimalNumber(decimal: holder.balance.value).stringValue, decimals: token.decimals)
        lists.holding.append(SpotHolder(address: holder.address, value: balance * price, percentage: supply > 0 ? balance / supply * 100 : 0, subtitle: nil, trade: traders.first { $0.address?.lowercased() == holder.address.lowercased() }))
        if lists.holding.count == 10 { break }
      }
    }
    if price > 0 {
      lists.unrealized = response.unrealized.results.compactMap { trade in
        guard let address = trade.address, let pnl = SpotCalculation(trade: trade, balance: trade.tokenBalanceLive?.value ?? 0, price: price), let position = pnl.position, position.value >= 1 else { return nil }
        return SpotHolder(address: address, value: position.amount, percentage: position.percentage, subtitle: AmountFormatting.nativeDisplay(pnl.avgEntry), trade: trade)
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
      position = Position(value: value, amount: value - heldCost, percentage: (value - heldCost) / heldCost * 100, cost: heldCost)
      invested = heldCost; avgEntry = cost / purchased; avgExit = nil; excluded = balance - held
    } else {
      guard sold > 0 else { return nil }
      position = nil; invested = soldCost; avgEntry = soldCost / sold; avgExit = proceeds / sold; excluded = balance
    }
  }
}

struct SpotPnlSheet: View {
  let asset: WalletAsset
  let wallet: String
  let initialTrade: SpotTrade?
  @Environment(AppModel.self) private var model
  @State private var trade: SpotTrade?
  @State private var loaded = false
  @State private var showExcluded = false
  @AppStorage("nativeCurrency") private var currencyCode = "USD"
  @State private var usdToNativeRate: Decimal?
  @State private var liveTokens = LiveTokenStore()
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  private var priceUSD: Decimal { liveTokens.quote.flatMap { Decimal(string: $0.midPrice ?? $0.price) } ?? Decimal(asset.priceUSD ?? 0) }
  private var isOwnWallet: Bool { model.account?.address.lowercased() == wallet.lowercased() }
  private var balance: Decimal { isOwnWallet ? asset.amount : (trade?.tokenBalanceLive?.value ?? 0) }
  private var calculation: SpotCalculation? { trade.flatMap { SpotCalculation(trade: $0, balance: balance, price: priceUSD) } }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, size: 30)
        RText(asset.symbol, .title20, weight: .heavy)
        Spacer()
        RText(AccountProfile.abbreviateAddress(wallet, truncationLength: 4, firstSectionLength: 6), .caption13, weight: .bold, token: .labelSecondary)
          .padding(.horizontal, 12).padding(.vertical, 10).background(RColor.fillSecondary, in: Capsule())
      }.padding(.horizontal, 22).padding(.top, 22)
      if let calculation, usdToNativeRate != nil {
        content(calculation).padding(.horizontal, 16).padding(.top, 44)
      } else {
        VStack(spacing: 22) {
          if loaded && usdToNativeRate != nil {
            RText(L.t("spot_pnl_sheet.nothing_to_show"), .heading22, weight: .heavy, align: .center)
            if (trade?.purchasedTokenBalance?.value ?? 0) <= 0 {
              RText(L.t("spot_pnl_sheet.nothing_to_show_description"), .body17, weight: .bold, token: .labelSecondary, align: .center)
            }
          } else { ProgressView() }
        }.frame(maxWidth: .infinity).frame(height: 252).padding(.horizontal, 24)
      }
    }
    .padding(.bottom, 14).background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 38))
    .presentationDetents([.medium, .large])
    .sheet(isPresented: $showExcluded) { SpotPnlExcludedTokensSheet() }
    .task(id: wallet) {
      trade = isOwnWallet ? nil : initialTrade
      if trade == nil { trade = try? await SpotData.trade(asset: asset, wallet: wallet) }
      loaded = true
    }
    .task(id: currencyCode) {
      usdToNativeRate = nil
      if currencyCode == "USD" {
        usdToNativeRate = 1
      } else {
        struct RateResponse: Decodable {
          struct Result: Decodable { let conversionRate: String }
          let result: Result
        }
        let response: RateResponse? = try? await PlatformClient().get("/rates/GetConversionRate", query: [
          URLQueryItem(name: "fromCurrency", value: "usd"),
          URLQueryItem(name: "toCurrency", value: currencyCode.lowercased())
        ])
        usdToNativeRate = response.flatMap { Decimal(string: $0.result.conversionRate) }
      }
    }
    .task(id: asset.id) {
      while !Task.isCancelled {
        try? await liveTokens.refresh(address: asset.address, chainId: asset.chainId, currency: "USD")
        do { try await Task.sleep(for: LiveTokenStore.refreshInterval) } catch { return }
      }
    }
  }

  private func content(_ pnl: SpotCalculation) -> some View {
    VStack(spacing: 12) {
      HStack(alignment: .bottom) {
        VStack(alignment: .leading, spacing: 16) {
          RText(L.t(pnl.position == nil ? "spot_pnl_sheet.realized_return" : "spot_pnl_sheet.unrealized_position"), .sub15, weight: .bold, token: .labelTertiary)
          RText(nativeDisplay(pnl.position?.value ?? pnl.realized ?? 0), .heading34, weight: .heavy)
        }
        Spacer()
        if let p = pnl.position {
          VStack(alignment: .trailing, spacing: 12) {
            RText(AmountFormatting.percentChange(NSDecimalNumber(decimal: p.percentage).doubleValue), .body17, weight: .heavy, color: p.amount >= 0 ? RColor.positive : RColor.negative)
            RText(nativeDisplay(p.amount), .heading22, weight: .heavy, color: p.amount >= 0 ? RColor.positive : RColor.negative)
          }
        }
      }.padding(.horizontal, 16)
      HStack {
        figure("invested", pnl.invested)
        figure("avg_entry", pnl.avgEntry)
        figure(pnl.position == nil ? "avg_exit" : "current", pnl.avgExit ?? priceUSD)
      }.padding(.vertical, 20).background(RColor.fillSecondary, in: RoundedRectangle(cornerRadius: 22))
      if pnl.position != nil {
        VStack(spacing: 16) {
          returnRow("realized_return", pnl.realized)
          if let realized = pnl.realized, let position = pnl.position {
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            returnRow("total_return", realized + position.amount)
          }
        }.padding(16).background(RColor.fillSecondary, in: RoundedRectangle(cornerRadius: 22))
      }
      if pnl.excluded > 0 {
        Button { showExcluded = true } label: {
          RText("\(AmountFormatting.balanceDisplay(pnl.excluded, decimals: asset.decimals, symbol: asset.symbol)) \(L.t("spot_pnl_sheet.excluded_from_calculation")) 􀅴", .sub15, token: .labelTertiary, align: .center)
        }.buttonStyle(.pressAnimation())
      }
    }
  }
  private func figure(_ key: String, _ value: Decimal) -> some View {
    VStack(spacing: 12) {
      RText(L.t("spot_pnl_sheet.\(key)"), .sub15, weight: .semibold, token: .labelTertiary, align: .center)
      RText(nativeDisplay(value), .sub15, weight: .bold, align: .center)
    }.frame(maxWidth: .infinity)
  }
  private func returnRow(_ key: String, _ value: Decimal?) -> some View {
    HStack {
      RText(L.t("spot_pnl_sheet.\(key)"), .sub15, weight: .semibold, token: .labelTertiary)
      Spacer()
      RText(value.map { nativeDisplay($0) } ?? L.t("spot_pnl_sheet.nothing_sold_yet"), .sub15, weight: .bold, resolvedColor: { [self] mode, contextAccent in value == nil ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : ((value ?? 0) >= 0 ? RColor.positive : RColor.negative) })
    }
  }
  private func nativeDisplay(_ value: Decimal) -> String {
    AmountFormatting.nativeDisplay(value * (usdToNativeRate ?? 0), currency: currency)
  }
}
