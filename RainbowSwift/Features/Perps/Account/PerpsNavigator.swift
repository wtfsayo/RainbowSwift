// Port of src/features/perps/screens/PerpsNavigator.tsx
// Navigator: sheet handle + PerpsNavbar (account route: history button → PerpsTradeHistoryScreen,
// Routes.PERPS_TRADE_HISTORY_SCREEN); account content padding horizontal 20/top 8/bottom 118,
// balance card padding 12/icon 40/radius 110; stack gaps 20 and 24; positions
// summary and cards; markets header and first 8 rows; footer button height 48.
import SwiftUI

struct PerpsNavigator: View {
  @Environment(AppModel.self) private var app
  @State private var store = PerpsStore()
  @State private var showingHistory = false

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        PerpsNavbar { showingHistory = true }
        PerpsAccountScreen()
      }
      .background(perpsBackground.ignoresSafeArea())
      .toolbar(.hidden, for: .navigationBar)
    }
    .environment(store)
    .sheet(isPresented: $showingHistory) { PerpsTradeHistoryScreen() }
    .task(id: app.account?.address) {
      if let address = app.account?.address { await store.refresh(address: address) }
    }
  }
}

struct PerpsAccountScreen: View {
  @Environment(PerpsStore.self) private var store
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @State private var sort = 0
  private let accent = perpsGreen

  private var positions: [PerpsClearinghouse.PositionEntry.Position] {
    store.accounts.values.flatMap(\.assetPositions).map(\.position).filter { (Double($0.szi) ?? 0) != 0 }
  }
  private var markets: [PerpsMarket] {
    store.markets.sorted { a, b in
      switch sort {
      case 1:
        let ap = Double(a.context.prevDayPx) ?? 0, bp = Double(b.context.prevDayPx) ?? 0
        return (ap > 0 ? (Double(a.price) ?? 0) / ap : 0) > (bp > 0 ? (Double(b.price) ?? 0) / bp : 0)
      case 2: return (Double(a.price) ?? 0) > (Double(b.price) ?? 0)
      default: return (Double(a.context.dayNtlVlm) ?? 0) > (Double(b.context.dayNtlVlm) ?? 0)
      }
    }
  }
  private var equity: Decimal {
    positions.reduce(.zero) { $0 + (Decimal(string: $1.marginUsed) ?? 0) + (Decimal(string: $1.unrealizedPnl) ?? 0) }
  }
  private var pnl: Decimal { positions.reduce(.zero) { $0 + (Decimal(string: $1.unrealizedPnl) ?? 0) } }

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(spacing: 20) {
          balanceCard
          VStack(spacing: 24) {
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            positionsSection
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            marketsSection
          }
        }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
      }
      if let balance = store.availableBalance, balance > 0 {
        NavigationLink {
          PerpsSearchScreen(choosePosition: true)
        } label: {
          RText(L.t("perps.actions.new_position"), .title20, weight: .black, color: colorScheme == .dark ? .black : .white).frame(maxWidth: .infinity).frame(height: 48).background(accent, in: Capsule())
        }.buttonStyle(.pressAnimation()).padding(.horizontal, 20).padding(.bottom, 12)
      }
    }.background(colorScheme == .dark ? Color(hex: 0x15171A) : Color(hex: 0xFAFAFA))
  }

  private var balanceCard: some View {
    HStack(spacing: 12) {
      RainbowCoinIcon(icon: URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668633498/assets/ethereum/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.png"), symbol: "USDC", size: 40)
      VStack(alignment: .leading, spacing: 10) {
        RText(L.t("perps.account.available_balance").uppercased(), .mini11, weight: .heavy, token: .labelSecondary)
        if let balance = store.availableBalance {
          RText(AmountFormatting.nativeDisplay(balance), .body17, weight: .heavy, color: accent.opacity(balance == 0 ? 0.4 : 1))
        } else {
          ProgressView().controlSize(.small)
        }
      }
      Spacer()
    }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
      .background(accent.opacity(0.08), in: Capsule())
      .overlay(Capsule().strokeBorder(accent.opacity(0.06), lineWidth: 2))
      .rainbowShadow(RShadow.s18)
  }

  private var positionsSection: some View {
    VStack(spacing: 24) {
      VStack(spacing: 16) {
        HStack {
          RText(L.t("perps.positions.open_positions"), .body17, weight: .heavy, resolvedColor: { [self] mode, contextAccent in positions.isEmpty ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
          Spacer()
          if !positions.isEmpty {
            let margin = positions.reduce(Decimal.zero) { $0 + (Decimal(string: $1.marginUsed) ?? 0) }
            if margin != 0 {
              let percentage = NSDecimalNumber(decimal: pnl / margin * 100).doubleValue
              RText(String(format: "%+.2f%%", percentage), .body17, weight: .heavy, color: pnl >= 0 ? RColor.positive : RColor.negative)
            }
          }
        }
        HStack {
          RText(AmountFormatting.nativeDisplay(equity), .heading30, weight: .heavy, resolvedColor: { [self] mode, contextAccent in positions.isEmpty ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : RForeground.label.resolve(mode: mode, accent: contextAccent) })
          Spacer()
          if !positions.isEmpty { RText(AmountFormatting.nativeDisplay(pnl), .heading22, weight: .heavy, color: pnl >= 0 ? RColor.positive : RColor.negative) }
        }
      }.padding(.horizontal, 4)
      if positions.isEmpty {
        VStack(spacing: 20) {
          Image(systemName: "infinity").font(.system(size: 28, weight: .heavy)).foregroundStyle(accent)
          RText(L.t("perps.positions.no_open_positions"), .title20, weight: .heavy, token: .labelSecondary)
        }.frame(height: 124).padding(.bottom, 24)
      } else {
        VStack(spacing: 20) {
          ForEach(positions, id: \.coin) { position in
            NavigationLink { PerpsDetailScreen(symbol: position.coin) } label: {
              HStack {
                VStack(alignment: .leading, spacing: 12) {
                  RText(position.coin, .body17, weight: .heavy)
                  RText("\(position.leverage.value)x \(L.t((Double(position.szi) ?? 0) >= 0 ? "perps.position_side.long" : "perps.position_side.short"))", .sub15, weight: .bold, token: .labelSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 12) {
                  RText(AmountFormatting.nativeDisplay(Decimal(string: position.positionValue) ?? 0), .body17, weight: .heavy)
                  RText(AmountFormatting.nativeDisplay(Decimal(string: position.unrealizedPnl) ?? 0), .sub15, weight: .heavy, color: (Double(position.unrealizedPnl) ?? 0) >= 0 ? RColor.positive : RColor.negative)
                }
              }.padding(16).background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
            }.buttonStyle(.pressAnimation(scaleTo: 0.975))
          }
        }
      }
    }
  }

  private var marketsSection: some View {
    VStack(spacing: 14) {
      HStack {
        NavigationLink { PerpsSearchScreen() } label: {
          HStack(spacing: 8) { RText(L.t("perps.markets.title"), .heading22, weight: .heavy); Image(systemName: "chevron.right").foregroundStyle(RColor.labelQuaternary) }
        }.buttonStyle(.pressAnimation())
        Spacer()
        NavigationLink { PerpsSearchScreen() } label: {
          Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .heavy)).rainbowForeground(.labelTertiary).frame(width: 28, height: 28).rainbowBackground(.fillTertiary, in: Circle())
        }.buttonStyle(.pressAnimation())
        Menu {
          Button(L.t("perps.sort.by_volume")) { sort = 0 }; Button(L.t("perps.sort.by_change")) { sort = 1 }; Button(L.t("perps.sort.by_price")) { sort = 2 }
        } label: {
          HStack(spacing: 5) { RText(L.t(["perps.sort.by_volume", "perps.sort.by_change", "perps.sort.by_price"][sort]), .sub15, weight: .heavy, token: .labelTertiary); Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(RColor.labelQuaternary) }
            .padding(.horizontal, 11).frame(height: 28).overlay(Capsule().strokeBorder(RColor.separatorSecondary, lineWidth: 2))
        }
      }.padding(.leading, 4)
      VStack(spacing: 0) {
        ForEach(Array(markets.prefix(8))) { market in
          NavigationLink { PerpsDetailScreen(symbol: market.symbol) } label: {
            PerpsMarketRow(market: market)
          }.buttonStyle(.pressAnimation(scaleTo: 0.975))
        }
        NavigationLink { PerpsSearchScreen() } label: {
          RText(L.t("perps.markets.view_all"), .body17, weight: .bold, color: accent).frame(maxWidth: .infinity).padding(12).background(accent.opacity(0.03), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(accent.opacity(0.06), lineWidth: 1))
        }.buttonStyle(.pressAnimation()).padding(.top, 12)
      }.padding(.bottom, 20)
    }
  }
}
