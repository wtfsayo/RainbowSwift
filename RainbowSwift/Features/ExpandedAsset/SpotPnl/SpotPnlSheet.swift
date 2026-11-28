// Port of src/features/spot-pnl/ui/SpotPnlSheet.tsx
// Top holders: tabs height 36, gap 8; rows height 58, rank width 40, avatar 32, gap 12.
// PnL panel: radius 38, header inset 22 and top 22, coin 30; content top 44,
// cards radius 22, gap 12, figures inset 4 and vertical 20; empty/loading height 252.
import SwiftUI



struct SpotPnlSheet: View {
  let asset: WalletAsset
  let wallet: String
  let initialTrade: SpotTrade?
  var marketCap: Double?
  @Environment(AppModel.self) private var model
  @State private var trade: SpotTrade?
  @State private var loaded = false
  @State private var showExcluded = false
  @AppStorage(.nativeCurrency) private var currencyCode: String
  @State private var conversionStore = CurrencyConversionStore.shared
  @Environment(\.colorScheme) private var colorScheme
  @State private var ensName: String?
  @State private var ensAvatar: URL?
  @State private var liveTokens = LiveTokenStore()
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  private var usdToNativeRate: Decimal { conversionStore.rate(for: currencyCode) }
  private var priceUSD: Decimal {
    let fallback = Decimal(asset.priceUSD ?? 0)
    guard let quote = liveTokens.quote, let time = quote.updateTime,
          let updated = ISO8601DateFormatter().date(from: time) ?? ISO8601DateFormatter.fractional.date(from: time) else { return fallback }
    let fallbackTime = asset.priceChangedAt.flatMap { Double($0) ?? ISO8601DateFormatter().date(from: $0)?.timeIntervalSince1970 } ?? 0
    guard updated.timeIntervalSince1970 >= fallbackTime else { return fallback }
    return Decimal(string: quote.price) ?? fallback
  }
  private var account: Account? { model.wallets.first { $0.address.lowercased() == wallet.lowercased() } }
  private var circulatingSupply: Decimal? {
    let liveCap = liveTokens.quote?.marketData?.circulatingMarketCap.flatMap { Decimal(string: $0) } ?? 0
    let cap = liveCap > 0 ? liveCap : Decimal(marketCap ?? 0)
    guard priceUSD > 0, priceUSD < 1, cap > 0 else { return nil }
    return cap / priceUSD
  }
  private var cardFill: Color {
    RBackground.fillQuaternary.resolve(mode: colorScheme == .dark ? .dark : .light, accent: nil).color
  }
  private var isOwnWallet: Bool { model.account?.address.lowercased() == wallet.lowercased() }
  private var balance: Decimal { isOwnWallet ? asset.amount : (trade?.tokenBalanceLive?.value ?? 0) }
  private var calculation: SpotCalculation? { trade.flatMap { SpotCalculation(trade: $0, balance: balance, price: priceUSD) } }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, size: 30)
        RText(asset.symbol, .title20, weight: .heavy)
        Spacer()
        HStack(spacing: 6) {
          Group {
            if let url = account?.avatarURL ?? ensAvatar {
              AccountAvatarImage(url: url) { RColor.Legacy.skeleton }.clipShape(Circle())
            } else {
              Text(account?.emoji ?? AccountProfile.addressHashedEmoji(wallet))
                .font(.system(size: 11, weight: .heavy))
                .frame(width: 18, height: 18)
                .background(account?.accentColor ?? RColor.avatarPalette[AccountProfile.addressHashedColorIndex(wallet)], in: Circle())
            }
          }.frame(width: 18, height: 18)
          RText(abbreviatedName(account?.ens ?? ensName) ?? AccountProfile.abbreviateAddress(wallet, truncationLength: 4, firstSectionLength: 6), .caption13, weight: .bold, token: .labelSecondary, numberOfLines: 1)
        }
        .padding(.leading, 6).padding(.trailing, 12).padding(.vertical, 10)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(RColor.separatorTertiary, lineWidth: 1))
      }.padding(.horizontal, 22).padding(.top, 22)
      if let calculation {
        content(calculation).padding(.horizontal, 16).padding(.top, 44)
      } else {
        VStack(spacing: 22) {
          if loaded {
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
      ensName = try? await EnsResolver().name(forAddress: wallet)
      if account?.avatarURL == nil, let name = ensName,
         let record = try? await EnsResolver().text(forName: name, key: "avatar") {
        ensAvatar = try? await EnsResolver().imageURL(record: record)
      }
    }
    .task(id: wallet) {
      trade = isOwnWallet ? nil : initialTrade
      if trade == nil { trade = try? await SpotData.trade(asset: asset, wallet: wallet) }
      loaded = true
    }
    .task(id: currencyCode) {
      await conversionStore.refresh(currency: currencyCode)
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
      if let position = pnl.position {
        HStack(alignment: .bottom, spacing: 16) {
          VStack(alignment: .leading, spacing: 16) {
            RText(L.t("spot_pnl_sheet.unrealized_position"), .sub15, weight: .bold, token: .labelTertiary)
            RText(nativeDisplay(position.value), .heading30, weight: .heavy, numberOfLines: 1)
          }
          Spacer()
          VStack(alignment: .trailing, spacing: 12) {
            percentageView(position.percentage, amount: position.amount, color: pnlColor(position.amount))
            RText(signedDisplay(position.amount), .heading22, weight: .heavy, color: pnlColor(position.amount))
          }
        }.padding(.horizontal, 16)
      } else if let realized = pnl.realized {
        VStack(spacing: 16) {
          RText(L.t("spot_pnl_sheet.realized_return"), .sub15, weight: .bold, token: .labelTertiary)
          RText(signedDisplay(realized), .heading34, weight: .heavy, color: pnlColor(realized))
          if let percentage = pnl.realizedPercentage {
            percentageView(percentage, amount: realized, color: pnlColor(realized))
          }
        }.frame(maxWidth: .infinity)
      }
      HStack {
        figure("invested", nativeDisplay(pnl.invested))
        figure(circulatingSupply == nil ? "avg_entry" : "avg_entry_mc", perTokenDisplay(pnl.avgEntry))
        figure(pnl.position == nil ? (circulatingSupply == nil ? "avg_exit" : "avg_exit_mc") : (circulatingSupply == nil ? "current" : "current_mc"), perTokenDisplay(pnl.avgExit ?? priceUSD))
      }
      .padding(.horizontal, 4).padding(.vertical, 20)
      .background(cardFill, in: RoundedRectangle(cornerRadius: 22))
      .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(RColor.separatorTertiary, lineWidth: 1))
      .padding(.top, pnl.position == nil ? 16 : 8)
      if pnl.position != nil {
        VStack(spacing: 16) {
          returnRow("realized_return", pnl.realized, pnl.realizedPercentage)
          if let realized = pnl.realized, let position = pnl.position {
            Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
            returnRow("total_return", realized + position.amount, pnl.totalPercentage)
          }
        }
        .padding(16).background(cardFill, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(RColor.separatorTertiary, lineWidth: 1))
      }
      if pnl.excluded > 0 {
        Button { showExcluded = true } label: {
          RText("\(AmountFormatting.balanceDisplay(pnl.excluded, decimals: asset.decimals, symbol: asset.symbol)) \(L.t("spot_pnl_sheet.excluded_from_calculation")) 􀅴", .sub15, token: .labelTertiary, align: .center)
        }.buttonStyle(.pressAnimation())
      }
    }
  }
  private func figure(_ key: String, _ value: String) -> some View {
    VStack(spacing: 12) {
      RText(L.t("spot_pnl_sheet.\(key)"), .sub15, weight: .semibold, token: .labelTertiary, align: .center)
      RText(value, .sub15, weight: .bold, align: .center)
    }.frame(maxWidth: .infinity)
  }
  private func returnRow(_ key: String, _ value: Decimal?, _ percentage: Decimal?) -> some View {
    HStack(spacing: 10) {
      RText(L.t("spot_pnl_sheet.\(key)"), .sub15, weight: .semibold, token: .labelTertiary)
      Spacer()
      if let value {
        HStack(spacing: 8) {
          if let percentage {
            percentageView(percentage, amount: value, color: RColor.labelTertiary, small: true)
          }
          RText(signedDisplay(value), .sub15, weight: .bold, color: pnlColor(value))
        }
      } else {
        RText(L.t("spot_pnl_sheet.nothing_sold_yet"), .sub15, weight: .bold, token: .labelQuaternary)
      }
    }
  }
  private func percentageView(_ percentage: Decimal, amount: Decimal, color: Color, small: Bool = false) -> some View {
    HStack(spacing: 2) {
      if amount != 0 {
        Image(systemName: amount < 0 ? "arrow.down" : "arrow.up")
          .font(.system(size: small ? 11 : 12, weight: .heavy)).foregroundStyle(color)
      }
      RText(percentageDisplay(percentage), small ? .sub15 : .body17, weight: .bold, color: color)
    }
  }
  private func percentageDisplay(_ value: Decimal) -> String {
    let magnitude = abs(value)
    if magnitude == 0 { return "0%" }
    if magnitude < 1 { return "<1%" }
    if AmountFormatting.round(magnitude, places: 0) >= 1000 { return "\(compact(magnitude))%" }
    return "\(AmountFormatting.grouped(AmountFormatting.round(magnitude, places: 0), fractionDigits: 0))%"
  }
  private func compact(_ value: Decimal) -> String {
    let tiers: [(Decimal, String)] = [(1_000, "K"), (1_000_000, "M"), (1_000_000_000, "B"), (1_000_000_000_000, "T")]
    var tier = 0
    while tier < tiers.count - 1 && AmountFormatting.round(value / tiers[tier].0, places: 1) >= 1000 { tier += 1 }
    return AmountFormatting.grouped(AmountFormatting.round(value / tiers[tier].0, places: 1), fractionDigits: 1) + tiers[tier].1
  }
  private func perTokenDisplay(_ price: Decimal) -> String {
    guard let supply = circulatingSupply else { return nativeDisplay(price) }
    let value = price * supply * usdToNativeRate
    guard AmountFormatting.round(value, places: 0) >= 1000 else { return AmountFormatting.nativeDisplay(value, currency: currency) }
    let display = compact(value)
    return currency.code == "RUB" ? "\(display) \(currency.symbol)" : "\(currency.symbol)\(display)"
  }
  private func pnlColor(_ value: Decimal) -> Color {
    value == 0 ? RColor.labelSecondary : (value > 0 ? RColor.positive : RColor.negative)
  }
  private func signedDisplay(_ value: Decimal) -> String {
    (value == 0 ? "" : value > 0 ? "+" : "-") + nativeDisplay(abs(value))
  }
  private func abbreviatedName(_ name: String?) -> String? {
    guard let name else { return nil }
    let parts = name.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count > 1, let first = parts.first, first.count > 22 else { return name }
    return "\(first.prefix(16))...\(first.suffix(4)).\(parts.dropFirst().joined(separator: "."))"
  }
  private func nativeDisplay(_ value: Decimal) -> String {
    AmountFormatting.nativeDisplay(value * usdToNativeRate, currency: currency)
  }
}

extension ISO8601DateFormatter {
  static var fractional: ISO8601DateFormatter {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }
}
