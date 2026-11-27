// Port of src/features/perps/screens/PerpsNavigator.tsx
// Pager and footer: PerpsNavigator.tsx:37-65, PerpsNavigatorFooter.tsx:69-181.
import SwiftUI

struct PerpsNavigator: View {
  @Environment(AppModel.self) private var app
  @State private var store = PerpsStore()

  var body: some View {
    NavigationStack {
      PerpsPager()
      .background(perpsBackground.ignoresSafeArea())
      .toolbar(.hidden, for: .navigationBar)
    }
    .environment(store)
    .task(id: app.account?.address) {
      if let address = app.account?.address { await store.refresh(address: address) }
    }
  }
}

struct PerpsAccountScreen: View {
  @Environment(PerpsStore.self) private var store
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @State private var sort = 0
  @State private var showingExplain = false
  @State private var showingDeposit = false
  @State private var showingWithdrawal = false
  var onSearch: (Bool) -> Void
  @State private var closePosition: PerpsClearinghouse.PositionEntry.Position?

  init(onSearch: @escaping (Bool) -> Void) {
    self.onSearch = onSearch
  }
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
    ZStack(alignment: .bottom) {
      ScrollView {
        VStack(spacing: 20) {
          balanceCard
          VStack(spacing: 24) {
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            positionsSection
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            marketsSection
          }
        }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 118)
      }
      Button {
        if store.availableBalance == 0 {
          if app.userAssets?.isEmpty == true { router.presentBuy() }
          else if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showingDeposit = true }
        } else { onSearch(true) }
      } label: {
        let label = app.userAssets?.isEmpty == true ? "perps.actions.fund_wallet" : store.availableBalance == 0 ? "perps.deposit.title" : "perps.actions.new_position"
        RText(L.t(label), .title20, weight: .black, color: colorScheme == .dark ? .black : .white).frame(maxWidth: .infinity).frame(height: 48).background(accent, in: Capsule())
      }
      .disabled(store.availableBalance == nil)
      .buttonStyle(.pressAnimation())
      .padding(.horizontal, 20)
      .padding(.top, 18)
      .padding(.bottom, 24)
      .background(colorScheme == .dark ? Color(hex: 0x15171A) : Color.white)
      .overlay(alignment: .top) {
        if colorScheme == .dark { accent.opacity(0.1).frame(height: 2) }
      }
    }.background(colorScheme == .dark ? Color(hex: 0x15171A) : Color(hex: 0xFAFAFA))
      .sheet(isPresented: $showingExplain) { PerpsExplainSheet() }
      .panModalSheet(isPresented: Binding(get: { closePosition != nil }, set: { if !$0 { closePosition = nil } }), longFormHeight: .content, cornerRadius: 0, background: .clear, showsHandle: false) {
        if let closePosition { PerpsClosePositionSheet(position: closePosition).panModalContent() }
      }
      .watchingModeAlert(inSheet: true)
      .navigationDestination(isPresented: $showingDeposit) { PerpsDepositScreen() }
      .navigationDestination(isPresented: $showingWithdrawal) { PerpsWithdrawalScreen() }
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
      if let balance = store.availableBalance {
        if balance > 0 {
          Button {
            if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showingWithdrawal = true }
          } label: {
            RText("\u{10017D}", .title20, weight: .black, color: accent).frame(width: 48, height: 40).background(accent.opacity(0.1), in: Capsule())
          }.buttonStyle(.pressAnimation()).accessibilityLabel(L.t("perps.withdraw.title"))
        }
        Button {
          if balance == 0 && app.userAssets?.isEmpty == true { router.presentBuy() }
          else if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showingDeposit = true }
        } label: {
          if balance > 0 {
            RText("\u{10017C}", .title20, weight: .black, color: colorScheme == .dark ? .black : .white).frame(width: 48, height: 40).background(accent, in: Capsule())
          } else {
            RText(L.t(app.userAssets?.isEmpty == true ? "perps.actions.fund_wallet" : "perps.deposit.title"), .body17, weight: .black, color: colorScheme == .dark ? .black : .white).padding(.horizontal, 16).frame(height: 40).background(accent, in: Capsule())
          }
        }.buttonStyle(.pressAnimation()).accessibilityLabel(L.t("perps.deposit.title"))
      }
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
          Image("infinity").renderingMode(.template).foregroundStyle(accent)
          RText(L.t("perps.positions.no_open_positions"), .title20, weight: .heavy, token: .labelSecondary)
          Button { showingExplain = true } label: {
            HStack(spacing: 4) {
              RText(L.t("perps.positions.learn_more_about_perps"), .sub15, weight: .bold, token: .labelTertiary)
              RText("\u{10018A}", .mini11, weight: .heavy, token: .labelQuaternary)
            }
          }.buttonStyle(.pressAnimation())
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
              .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { closePosition = position }
              })
          }
        }
      }
    }
  }

  private var marketsSection: some View {
    VStack(spacing: 14) {
      HStack {
        Button { onSearch(false) } label: {
          HStack(spacing: 8) { RText(L.t("perps.markets.title"), .heading22, weight: .heavy); RText("\u{10018A}", .body17, weight: .bold, token: .labelQuaternary) }
        }.buttonStyle(.pressAnimation())
        Spacer()
        Button { onSearch(false) } label: {
          RText("\u{1002AB}", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .heavy), weight: .heavy, token: .labelTertiary).frame(width: 28, height: 28).rainbowBackground(.fillTertiary, in: Circle())
        }.buttonStyle(.pressAnimation())
        Menu {
          Button(L.t("perps.sort.by_volume")) { sort = 0 }; Button(L.t("perps.sort.by_change")) { sort = 1 }; Button(L.t("perps.sort.by_price")) { sort = 2 }
        } label: {
          HStack(spacing: 5) { RText(L.t(["perps.sort.by_volume", "perps.sort.by_change", "perps.sort.by_price"][sort]), .sub15, weight: .heavy, token: .labelTertiary); RText("\u{10018F}", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .bold), weight: .bold, token: .labelQuaternary) }
            .padding(.horizontal, 11).frame(height: 28).overlay(Capsule().strokeBorder(RColor.separatorSecondary, lineWidth: 2))
        }
      }.padding(.leading, 4)
      VStack(spacing: 0) {
        ForEach(Array(markets.prefix(8))) { market in
          NavigationLink { PerpsDetailScreen(symbol: market.symbol) } label: {
            PerpsMarketRow(market: market)
          }.buttonStyle(.pressAnimation(scaleTo: 0.975))
        }
        Button { onSearch(false) } label: {
          RText(L.t("perps.markets.view_all"), .body17, weight: .bold, color: accent).frame(maxWidth: .infinity).padding(12).background(accent.opacity(0.03), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(accent.opacity(0.06), lineWidth: 1))
        }.buttonStyle(.pressAnimation()).padding(.top, 12)
      }.padding(.bottom, 20)
    }
  }
}
