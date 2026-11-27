// Port of src/features/perps/screens/PerpsSearchScreen.tsx
// Search: subtitle 11pt, separator inset 20/top 20; list inset 20, header 12,
// rows icon 40/gap 12/padding 12, sort pill height 40/radius 22; footer 48.
// New position: side selector 36/top 8, content inset 20/gap 24,
// market icon 40, amount and leverage cards 106, details rows 36, footer 48.
import SwiftUI

private enum MarketSort: CaseIterable {
  case volume, change, price
  var label: String {
    switch self {
    case .volume: L.t("perps.sort.by_volume")
    case .change: L.t("perps.sort.by_change")
    case .price: L.t("perps.sort.by_price")
    }
  }
  var glyph: String {
    switch self {
    case .volume: "\u{1008C9}"
    case .change: "\u{100441}"
    case .price: "\u{1013A2}"
    }
  }
}

private func numeric(_ value: String) -> Double { Double(value) ?? 0 }
private func change(_ market: PerpsMarket) -> Double {
  let previous = numeric(market.context.prevDayPx)
  return previous > 0 ? (numeric(market.price) / previous - 1) * 100 : 0
}
private func price(_ value: String) -> String {
  guard let decimal = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) else { return value }
  return "$" + AmountFormatting.significantDigits(decimal, digits: 5, minDecimalPlaces: 2)
}
private func volume(_ value: String) -> String {
  let n = numeric(value)
  let divisor: Double = n >= 1_000_000_000 ? 1_000_000_000 : n >= 1_000_000 ? 1_000_000 : n >= 1_000 ? 1_000 : 1
  let suffix = divisor == 1_000_000_000 ? "B" : divisor == 1_000_000 ? "M" : divisor == 1_000 ? "K" : ""
  return String(format: "$%.1f%@", n / divisor, suffix)
}

struct PerpsMarketRow: View {
  let market: PerpsMarket
  var verticalPadding: CGFloat = 10

  var body: some View {
      HStack(spacing: 12) {
        RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market.symbol, size: 40)
        VStack(spacing: 12) {
          HStack {
            RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .bold)
            Spacer()
            RText(price(market.price), .body17, weight: .bold)
          }
          HStack(spacing: 7) {
            RText(L.t("perps.up_to").uppercased(), .mini11, weight: .bold, token: .labelQuaternary)
            RText("\(market.asset.maxLeverage)x", .mini11, weight: .heavy, token: .labelTertiary)
            Rectangle().fill(RColor.separatorSecondary).frame(width: 1, height: 10)
            RText(L.t("market_data.vol"), .mini11, weight: .bold, token: .labelQuaternary)
            RText(volume(market.context.dayNtlVlm), .mini11, weight: .heavy, token: .labelTertiary)
            Spacer(minLength: 0)
            RText(String(format: "%+.2f%%", change(market)), .mini11, weight: .heavy,
                  color: change(market) >= 0 ? RColor.positive : RColor.negative)
          }
        }
      }.padding(.vertical, verticalPadding).contentShape(Rectangle())
    
  }
}

struct PerpsSearchScreen: View {
  @Environment(PerpsStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  var choosePosition = false
  @State private var query = ""
  @State private var sort: MarketSort = .volume
  private let accent = perpsGreen

  private var markets: [PerpsMarket] {
    let filtered = store.markets.filter { query.isEmpty || $0.symbol.localizedCaseInsensitiveContains(query) || ($0.metadata?.name.localizedCaseInsensitiveContains(query) ?? false) }
    return filtered.sorted { a, b in
      switch sort {
      case .volume: return numeric(a.context.dayNtlVlm) > numeric(b.context.dayNtlVlm)
      case .change: return change(a) > change(b)
      case .price: return numeric(a.price) > numeric(b.price)
      }
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      RText(choosePosition ? L.t("perps.search.choose_a_market") : L.t("perps.search.markets_count", ["count": markets.count]), .mini11, weight: .heavy, token: .labelQuaternary)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.horizontal, 20).padding(.top, 20)
      ZStack(alignment: .bottom) {
        ScrollView {
          LazyVStack(spacing: 0) {
            if markets.isEmpty && !store.isLoading {
              RText(L.t("perps.search.no_markets_found"), .title20, weight: .heavy, token: .labelSecondary).padding(.top, 32)
            }
            ForEach(markets) { market in
              let alreadyOpen = store.accounts.values.contains { $0.assetPositions.contains { $0.position.coin == market.symbol && numeric($0.position.szi) != 0 } }
              NavigationLink {
                if choosePosition { PerpsNewPositionScreen(symbol: market.symbol) }
                else { PerpsDetailScreen(symbol: market.symbol) }
              } label: {
                PerpsMarketRowContent(market: market, alreadyOpen: alreadyOpen && choosePosition)
              }.disabled(alreadyOpen && choosePosition).buttonStyle(.pressAnimation(scaleTo: 0.975))
            }
          }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 80)
        }
        Menu {
          ForEach(MarketSort.allCases, id: \.self) { value in Button(value.label) { sort = value } }
        } label: {
          HStack(spacing: 6) {
            RText(sort.glyph, .sub15, weight: .heavy, color: accent)
            RText(sort.label, .body17, weight: .heavy)
            RText("\u{10018F}", .caption13, weight: .heavy, token: .labelTertiary)
          }.padding(.horizontal, 14).frame(height: 40).background(colorScheme == .dark ? Color(hex: 0x25292E) : Color(hex: 0xF0F1F1), in: Capsule())
        }.padding(.bottom, 24)
      }
      HStack(spacing: 12) {
        Button { dismiss() } label: { RText("\u{100BF6}", .title20, weight: .black, color: accent).frame(width: 48, height: 48).background(accent.opacity(0.12), in: Circle()) }
          .buttonStyle(.pressAnimation())
        HStack {
          RText("\u{1002AB}", .body17, weight: .heavy, color: accent)
          TextField(L.t("perps.search.search_markets"), text: $query).font(.custom(RainbowWeight.heavy.rawValue, size: 17)).foregroundStyle(accent).autocorrectionDisabled().textInputAutocapitalization(.never)
        }.padding(.horizontal, 16).frame(height: 48).background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
      }.padding(.horizontal, 20).padding(.bottom, 12)
    }.background(colorScheme == .dark ? Color(hex: 0x15171A) : Color(hex: 0xFAFAFA)).navigationTitle(L.t("perps.common.title")).navigationBarTitleDisplayMode(.inline)
  }
}

private struct PerpsMarketRowContent: View {
  let market: PerpsMarket
  let alreadyOpen: Bool
  var body: some View {
    HStack(spacing: 12) {
      RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market.symbol, size: 40)
      VStack(spacing: 12) {
        HStack { RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .bold); Spacer(); RText(price(market.price), .body17, weight: .bold) }
        HStack(spacing: 7) {
          RText(L.t("perps.up_to").uppercased(), .mini11, weight: .bold, token: .labelQuaternary)
          RText("\(market.asset.maxLeverage)x", .mini11, weight: .heavy, token: .labelTertiary)
          Rectangle().fill(RColor.separatorSecondary).frame(width: 1, height: 10)
          RText(L.t("market_data.vol"), .mini11, weight: .bold, token: .labelQuaternary)
          RText(volume(market.context.dayNtlVlm), .mini11, weight: .heavy, token: .labelTertiary)
          Spacer(minLength: 0)
          RText(alreadyOpen ? L.t("perps.markets.already_open") : String(format: "%+.2f%%", change(market)), .mini11, weight: .heavy, resolvedColor: { [self] mode, contextAccent in alreadyOpen ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : (change(market) >= 0 ? RColor.positive : RColor.negative) })
        }
      }
    }.padding(.vertical, 12).opacity(alreadyOpen ? 0.4 : 1).contentShape(Rectangle())
  }
}

struct PerpsNewPositionScreen: View {
  let symbol: String
  @Environment(PerpsStore.self) private var store
  @Environment(\.colorScheme) private var colorScheme
  @State private var isLong = true
  @State private var amount = ""
  @State private var leverage = 1.0
  private let accent = perpsGreen

  var body: some View {
    Group {
      if let market = store.markets.first(where: { $0.symbol == symbol }) {
        VStack(spacing: 0) {
          HStack(spacing: 0) {
            ForEach([true, false], id: \.self) { side in
              Button { isLong = side } label: {
                RText(L.t(side ? "perps.position_side.long" : "perps.position_side.short"), .body17, weight: .black, resolvedColor: { [self] mode, contextAccent in isLong == side ? (side ? .black : .white) : RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) })
                  .frame(maxWidth: .infinity).frame(height: 36)
                  .background(isLong == side ? (side ? Color(hex: 0x23D246) : Color(hex: 0xC4362D)) : .clear, in: Capsule())
              }.buttonStyle(.plain)
            }
          }.padding(.horizontal, 20).padding(.top, 8)
          ScrollView {
            VStack(alignment: .leading, spacing: 24) {
              HStack(spacing: 12) {
                RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: symbol, size: 40)
                VStack(alignment: .leading, spacing: 12) {
                  RText(symbol.components(separatedBy: ":").last ?? symbol, .body17, weight: .bold)
                  HStack { RText(price(market.price), .sub15, weight: .bold, token: .labelSecondary); RText(String(format: "%+.2f%%", change(market)), .sub15, weight: .bold, color: change(market) >= 0 ? RColor.positive : RColor.negative) }
                }
              }
              Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
              VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                  HStack { RText(L.t("perps.inputs.amount"), .sub15, weight: .bold, token: .labelSecondary); Spacer(); if let balance = store.availableBalance { RText(AmountFormatting.nativeDisplay(balance) + " " + L.t("perps.inputs.available"), .sub15, weight: .bold, token: .labelTertiary) } }
                  TextField("$0", text: $amount).keyboardType(.decimalPad).font(.custom(RainbowWeight.heavy.rawValue, size: 30)).foregroundStyle(RColor.label)
                }.padding(16).frame(height: 106).background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
                VStack(alignment: .leading, spacing: 12) {
                  HStack { RText(L.t("perps.leverage"), .sub15, weight: .bold, token: .labelSecondary); Spacer(); RText("\(Int(leverage))x", .body17, weight: .heavy) }
                  if market.asset.maxLeverage > 1 { Slider(value: $leverage, in: 1...Double(market.asset.maxLeverage), step: 1).tint(accent) }
                }.padding(16).frame(height: 106).background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
              }
              Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
              VStack(alignment: .leading, spacing: 20) {
                RText(L.t("perps.new_position.details"), .title20, weight: .bold, token: .labelSecondary)
                HStack { RText(L.t("perps.new_position.funding_rate"), .body17, token: .labelSecondary); Spacer(); RText(String(format: "%.6f%%", numeric(market.context.funding) * 100), .body17, weight: .semibold, token: .labelSecondary) }.frame(height: 36)
                HStack { RText(L.t("perps.new_position.max_slippage"), .body17, token: .labelSecondary); Spacer(); RText("5%", .body17, weight: .semibold, token: .labelSecondary) }.frame(height: 36)
              }
            }.padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 110)
          }
          RText(L.t(isLong ? "perps.new_position.hold_to_long" : "perps.new_position.hold_to_short"), .title20, weight: .black, color: (isLong ? Color(hex: 0x23D246) : Color(hex: 0xC4362D)).opacity(0.4))
            .frame(maxWidth: .infinity).frame(height: 48).background((isLong ? Color(hex: 0x23D246) : Color(hex: 0xC4362D)).opacity(0.07), in: Capsule()).padding(.horizontal, 20).padding(.bottom, 12)
            .accessibilityLabel(L.t(isLong ? "perps.new_position.hold_to_long" : "perps.new_position.hold_to_short"))
        }
      } else { ProgressView() }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(colorScheme == .dark ? Color(hex: 0x15171A) : Color(hex: 0xFAFAFA)).navigationTitle(L.t("perps.actions.new_position")).navigationBarTitleDisplayMode(.inline)
  }
}
