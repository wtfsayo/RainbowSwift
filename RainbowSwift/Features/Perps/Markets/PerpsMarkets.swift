// Port of src/features/perps/screens/PerpsSearchScreen.tsx
import SwiftUI

private extension PerpsMarketSortOrder {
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
private func price(_ value: String) -> String { perpsAssetPrice(value) }
private func volume(_ value: String) -> String {
  let n = numeric(value)
  let divisor: Double = n >= 1_000_000_000 ? 1_000_000_000 : n >= 1_000_000 ? 1_000_000 : n >= 1_000 ? 1_000 : 1
  let suffix = divisor == 1_000_000_000 ? "B" : divisor == 1_000_000 ? "M" : divisor == 1_000 ? "K" : ""
  return String(format: "$%.1f%@", n / divisor, suffix)
}

// HyperliquidTokenIcon.tsx:15-38 uses the base symbol and theme accent when metadata is absent.
struct PerpsTokenIcon: View {
  let market: PerpsMarket?
  let symbol: String
  let size: CGFloat
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.rainbowAccentColor) private var accent

  init(market: PerpsMarket?, symbol: String, size: CGFloat) {
    self.market = market
    self.symbol = symbol
    self.size = size
  }

  private var fallback: some View {
    let base = symbol.components(separatedBy: ":").last ?? symbol
    let hex = market?.metadata?.colors.color ?? market?.metadata?.colors.fallbackColor
    let color = hex.flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }
      .map(Color.init(hex:)) ?? RForeground.accent.resolve(mode: colorScheme == .dark ? .dark : .light, accent: accent)
    return Circle().fill(color).overlay {
      RText(size >= 36 ? base : String(base.prefix(1)), RainbowType(size: 8, lineHeight: 10, tracking: 0, weight: .heavy), weight: .heavy, token: .label)
    }
  }

  var body: some View {
    Group {
      if let url = market?.metadata?.iconUrl.flatMap(URL.init(string:)) {
        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
      } else {
        fallback
      }
    }.frame(width: size, height: size).clipShape(Circle())
  }
}

// HyperliquidButton.tsx:26-47 and PerpsAccentColorContext.tsx:74-80.
struct PerpsPrimaryFill: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme
  init() {}
  func body(content: Content) -> some View {
    content.background {
      Capsule().fill(colorScheme == .dark
        ? LinearGradient(colors: [RColor.Perps.buttonGradientStart, RColor.Perps.buttonGradientEnd], startPoint: .leading, endPoint: .trailing)
        : LinearGradient(colors: [perpsGreen.reinterpretedAsSRGB(), perpsGreen.reinterpretedAsSRGB()], startPoint: .leading, endPoint: .trailing))
        .overlay { if colorScheme == .dark { Capsule().fill(RColor.Perps.fundingWash) } }
    }
    .overlay(Capsule().strokeBorder(colorScheme == .dark ? RColor.Perps.sharePillBorder.opacity(4.0 / 3.0) : .clear, lineWidth: 2))
  }
}

private func perpsFixedAmount(_ value: Decimal) -> String {
  String(format: "%.2f", NSDecimalNumber(decimal: value).doubleValue)
}


func perpsAmountInput(_ amount: Binding<String>) -> Binding<String> {
  Binding {
    let value = amount.wrappedValue
    guard !value.isEmpty else { return "" }
    let parts = value.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
    let digits = String(parts[0])
    let grouped = String(digits.reversed().enumerated().flatMap { index, digit -> [Character] in
      index > 0 && index % 3 == 0 ? [",", digit] : [digit]
    }.reversed())
    return "$" + grouped + (parts.count > 1 ? "." + String(parts[1]) : "")
  } set: { text in
    let cleaned = text.filter { $0.isNumber || $0 == "." }
    let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
    guard let first = parts.first, !cleaned.isEmpty else { amount.wrappedValue = ""; return }
    let integer = String(first.drop(while: { $0 == "0" }))
    let normalized = integer.isEmpty ? "0" : integer
    amount.wrappedValue = parts.count > 1 ? normalized + "." + String(parts.dropFirst().joined().prefix(2)) : normalized
  }
}

struct PerpsMarketRow: View {
  let market: PerpsMarket
  var verticalPadding: CGFloat = 10

  private var liveChange: Double { change(market) }
  init(market: PerpsMarket, verticalPadding: CGFloat = 10) {
    self.market = market
    self.verticalPadding = verticalPadding
  }


  var body: some View {
      HStack(spacing: 12) {
        PerpsTokenIcon(market: market, symbol: market.symbol, size: 40)
        VStack(spacing: 12) {
          HStack {
            RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .bold)
            Spacer()
            RText(price(market.price), .body17, weight: .bold)
          }
          HStack(spacing: 7) {
            // PerpMarketRow.tsx:59-65 and LeverageBadge.tsx:19-30.
            RText(L.t("perps.up_to").uppercased(), .mini11, weight: .bold, token: .labelQuaternary)
            RText("\(market.asset.maxLeverage)x", .mini11, weight: .heavy, token: .labelTertiary)
              .padding(.horizontal, 5.5).frame(height: 18)
              .background(perpsNeutralPill, in: Capsule())
              .overlay(Capsule().strokeBorder(perpsNeutralPill, lineWidth: 1))
            Rectangle().fill(RColor.separatorSecondary).frame(width: 1, height: 10)
            RText(L.t("market_data.vol"), .mini11, weight: .bold, token: .labelQuaternary)
            RText(volume(market.context.dayNtlVlm), .mini11, weight: .heavy, token: .labelTertiary)
            Spacer(minLength: 0)
            RText(String(format: "%.2f%%", liveChange), .mini11, weight: .heavy,
                  color: liveChange >= 0 ? RColor.positive : RColor.negative)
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
  var onPositionCreated: (() -> Void)?
  var externalQuery: Binding<String>? = nil
  var onBack: (() -> Void)? = nil
  var onSelectMarket: ((String) -> Void)? = nil
  var onOpenMarket: ((String, PerpsMarket?) -> Void)? = nil
  var hideFooter = false
  @State private var query = ""
  private let accent = perpsGreen

  private var markets: [PerpsMarket] {
    let search = (externalQuery?.wrappedValue ?? query).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let filtered = store.markets.filter { search.isEmpty || $0.symbol.lowercased().contains(search) }
    return filtered.sorted { a, b in
      switch store.marketSortOrder {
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
              if alreadyOpen {
                PerpsMarketDisabledRow(market: market)
              } else if choosePosition {
                Button { onSelectMarket?(market.symbol) } label: {
                  PerpsMarketRow(market: market, verticalPadding: 12)
                }.buttonStyle(.pressAnimation(scaleTo: 0.975))
              } else {
                Button { onOpenMarket?(market.symbol, market) } label: {
                  PerpsMarketRow(market: market, verticalPadding: 12)
                }.buttonStyle(.pressAnimation(scaleTo: 0.975))
              }
            }
          }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 80).panModalContent()
            .contentShape(Rectangle())
        }
        .contentShape(Rectangle())
        // MarketSortOrderDropdown.tsx:12-20; useMarketSortOrderLabels.ts:12-25.
        NativeContextMenu(title: "", primaryAction: true, actions: {
          PerpsMarketSortOrder.allCases.map { value in
            let icon = value == .volume ? "chart.bar.xaxis" : value == .change ? "chart.line.uptrend.xyaxis" : "dollarsign"
            return UIAction(title: value.label, image: UIImage(systemName: icon),
                            state: store.marketSortOrder == value ? .on : .off) { _ in store.marketSortOrder = value }
          }
        }) {
          HStack(spacing: 6) {
            RText(store.marketSortOrder.glyph, .sub15, weight: .heavy, color: accent)
            RText(store.marketSortOrder.label, .body17, weight: .heavy)
            RText("\u{10018F}", .caption13, weight: .heavy, token: .labelTertiary)
          }.padding(.horizontal, 14).frame(height: 40).background(colorScheme == .dark ? RColor.Perps.marketFilterDark : RColor.Perps.marketFilterLight, in: Capsule())
        }.padding(.bottom, 24)
      }
      if !hideFooter {
        HStack(spacing: 12) {
          Button { if let onBack { onBack() } else { dismiss() } } label: { RText("\u{100BF6}", .title20, weight: .black, color: accent).frame(width: 48, height: 48).background(accent.opacity(0.12), in: Circle()) }
            .buttonStyle(.pressAnimation())
          HStack {
            RText("\u{1002AB}", .body17, weight: .heavy, color: accent)
            TextField(L.t("perps.search.search_markets"), text: externalQuery ?? $query).font(.custom(RainbowWeight.heavy.rawValue, size: 17)).foregroundStyle(accent).autocorrectionDisabled().textInputAutocapitalization(.never)
          }.padding(.horizontal, 16).frame(height: 48).background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
        }.padding(.horizontal, 20).padding(.bottom, 12)
      }
    }.background(colorScheme == .dark ? RColor.Perps.navigationDark : RColor.Perps.navigationLight).navigationTitle(L.t("perps.common.title")).navigationBarTitleDisplayMode(.inline)
  }
}

private struct PerpsMarketDisabledRow: View {
  let market: PerpsMarket
  var body: some View {
    HStack(spacing: 12) {
      // PerpMarketDisabledRow.tsx:24 uses the same HyperliquidTokenIcon.
      PerpsTokenIcon(market: market, symbol: market.symbol, size: 40).opacity(0.4)
      VStack(alignment: .leading, spacing: 12) {
        RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .bold, token: .labelQuinary)
        RText(L.t("perps.markets.already_open").uppercased(), .mini11, weight: .heavy, token: .labelQuinary)
      }
      Spacer()
    }.padding(.vertical, 12)
  }
}

private enum TriggerKind: String, Identifiable {
  case takeProfit, stopLoss
  var id: String { rawValue }
  var isProfit: Bool { self == .takeProfit }
}

struct PerpsNewPositionScreen: View {
  let symbol: String
  var onSuccess: (() -> Void)?
  var onBack: (() -> Void)? = nil
  @Environment(PerpsStore.self) private var store
  @Environment(\.colorScheme) private var colorScheme
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var isLong = true
  @State private var amount = ""
  @State private var didInitializeAmount = false
  @State private var leverage = 1.0
  @State private var submitting = false
  @State private var submissionError: String?
  @State private var takeProfit: String?
  @State private var stopLoss: String?
  @State private var editingTrigger: TriggerKind?
  @State private var keyboard = KeyboardFrameTracker.shared
  private let accent = perpsGreen

  var body: some View {
    Group {
      if let market = store.markets.first(where: { $0.symbol == symbol }) {
        VStack(spacing: 0) {
          HStack(spacing: 0) {
            ForEach([true, false], id: \.self) { side in
              Button {
                // PositionSideSelector.tsx:40-61 tabSwitchConfig
                withAnimation(.interpolatingSpring(mass: 1.25, stiffness: 420, damping: 40)) {
                  isLong = side
                }
              } label: {
                RText(L.t(side ? "perps.position_side.long" : "perps.position_side.short"), .body17, weight: .black, resolvedColor: { [self] mode, contextAccent in isLong == side ? (side && mode == .dark ? .black : .white) : RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) })
                  .frame(maxWidth: .infinity).frame(height: 36)
              }.buttonStyle(.plain)
            }
          }
          .background(alignment: .leading) {
            GeometryReader { geometry in
              Capsule()
                .fill(isLong ? RColor.Perps.tradePositive : RColor.Perps.tradeNegative)
                .overlay(Capsule().strokeBorder(RColor.label.opacity(colorScheme == .dark ? 0.16 : 0.02), lineWidth: 2))
                .frame(width: geometry.size.width / 2, height: 36)
                .offset(x: isLong ? 0 : geometry.size.width / 2)
            }
          }
          // PositionSideSelector.tsx:67-88 uses subtly bordered tracks behind the selected pill.
          .background {
            HStack(spacing: 0) {
              Capsule().strokeBorder(RColor.Perps.tradeNegative.opacity(0.06), lineWidth: 2)
              Capsule().strokeBorder(RColor.Perps.tradePositive.opacity(0.06), lineWidth: 2)
            }
          }
          .padding(.horizontal, 20).padding(.top, 8)
          ScrollView {
            VStack(alignment: .leading, spacing: 24) {
              HStack(spacing: 12) {
                PerpsTokenIcon(market: market, symbol: symbol, size: 40)
                VStack(alignment: .leading, spacing: 12) {
                  RText(symbol.components(separatedBy: ":").last ?? symbol, .body17, weight: .bold)
                  // MarketInfoSection.tsx:31-47 formats changes without a positive sign.
                  HStack { RText(price(market.price), .sub15, weight: .bold, token: .labelSecondary); RText(String(format: "%.2f%%", change(market)), .sub15, weight: .bold, color: change(market) >= 0 ? RColor.positive : RColor.negative) }
                }
              }
              Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
              VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 20) {
                  HStack {
                    VStack(alignment: .leading, spacing: 12) {
                      RText(L.t("perps.inputs.amount"), .title20, weight: .heavy, color: accent)
                      // hyperliquidAccountStore.ts:54-62 treats missing account data as zero.
                      let balance = store.availableBalance ?? 0
                      let value = Decimal(string: amount) ?? 0
                      let maximum = min(balance, PerpsRules.maxMargin(market: market, leverage: Int(leverage)) ?? balance)
                      if balance == 0 {
                        RText(L.t("perps.inputs.no_balance"), .sub15, weight: .bold, token: .labelTertiary)
                      } else if value < minimumMargin {
                        RText(perpsFormatUSD(minimumMargin) + " " + L.t("perps.inputs.minimum"), .sub15, weight: .bold, color: RColor.negative)
                      } else if value > maximum {
                        // AmountInputCardSubtitle.tsx:35-45 shows the available balance even when the tier limit is exceeded.
                        RText(perpsFormatUSD(balance) + " " + L.t("perps.inputs.max"), .sub15, weight: .bold, color: RColor.negative)
                      } else {
                        RText(perpsFormatUSD(balance) + " " + L.t("perps.inputs.available"), .sub15, weight: .bold, token: .labelTertiary)
                      }
                    }
                    Spacer()
                    TextField("$0", text: perpsAmountInput($amount)).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                      .font(.custom(RainbowWeight.heavy.rawValue, size: 30)).foregroundStyle(accent)
                  }
                  let balance = store.availableBalance ?? 0
                  PerpsSlider(value: Binding(
                    get: { balance > 0 ? min(1, max(0, NSDecimalNumber(decimal: (Decimal(string: amount) ?? 0) / balance).doubleValue)) : 0 },
                    set: { fraction in
                      var raw = balance * Decimal(fraction), rounded = Decimal()
                      NSDecimalRound(&rounded, &raw, 2, .plain)
                      // AmountInputCard.tsx:145-150 retains two decimals for slider-generated values.
                      amount = perpsFixedAmount(rounded)
                    }
                  ), enabled: balance > 0)
                }.padding(20).frame(height: 106).background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
                VStack(alignment: .leading, spacing: 20) {
                  HStack {
                    VStack(alignment: .leading, spacing: 12) {
                      RText(L.t("perps.leverage"), .title20, weight: .heavy, color: accent)
                      HStack(spacing: 3) {
                        RText(L.t("perps.up_to"), .sub15, weight: .bold, token: .labelQuaternary)
                        RText("\(market.asset.maxLeverage)x", .sub15, weight: .heavy, token: .labelSecondary)
                      }
                    }
                    Spacer()
                    RText("\(Int(leverage))x", RainbowType(size: 30, lineHeight: 36, tracking: 0, weight: .heavy), weight: .heavy, color: accent)
                  }
                  let maximum = max(1, market.asset.maxLeverage)
                  PerpsSlider(value: Binding(
                    get: { maximum > 1 ? (leverage - 1) / Double(maximum - 1) : 0 },
                    set: { progress in
                      let next = (1 + progress * Double(maximum - 1)).rounded()
                      if next != leverage && progress > 0.005 && progress < 0.995 { UISelectionFeedbackGenerator().selectionChanged() }
                      leverage = next
                    }
                  ), enabled: maximum > 1, snapPoints: leverageSnapPoints(maximum), accessibilityTitle: L.t("perps.leverage"))
                }.padding(20).frame(height: 106)
                  .background(RColor.Perps.surfacePrimary, in: RoundedRectangle(cornerRadius: 28))
                  .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(accent.opacity(colorScheme == .dark ? 0.08 : 0), lineWidth: 2))
                  .rainbowShadow(RShadow.s18)
              }
              VStack(alignment: .leading, spacing: 16) {
                if let liquidation = liquidationPrice(market), let current = Double(market.price), current > 0 {
                  HStack(spacing: 7) {
                    PerpsTokenIcon(market: market, symbol: symbol, size: 16)
                    RText(L.t("perps.new_position.liquidated_at"), .sub15, weight: .bold, token: .labelSecondary)
                    RText(price(AmountFormatting.plainString(liquidation)), .sub15, weight: .heavy)
                  }
                  let distance = (NSDecimalNumber(decimal: liquidation).doubleValue / current - 1) * 100
                  HStack(spacing: 4) {
                    RText(String(format: "%+.2f%%", distance), .caption13, weight: .heavy, color: distance > 0 ? RColor.positive : RColor.negative)
                    RText(L.t("perps.new_position.from_current_price"), .caption13, weight: .bold, token: .labelTertiary)
                  }
                } else {
                  RText(L.t("perps.new_position.no_liquidation_risk"), .sub15, weight: .bold, token: .labelSecondary)
                  RText(L.t("perps.new_position.trading_without_leverage"), .caption13, weight: .bold, token: .labelTertiary)
                }
              }.padding(.horizontal, 8)
              VStack(spacing: 12) {
                if let takeProfit { triggerCard(.takeProfit, value: takeProfit, market: market) }
                if let stopLoss { triggerCard(.stopLoss, value: stopLoss, market: market) }
                triggerButton(.takeProfit, disabled: takeProfit != nil)
                triggerButton(.stopLoss, disabled: stopLoss != nil)
              }
              Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
              VStack(alignment: .leading, spacing: 20) {
                RText(L.t("perps.new_position.details"), .title20, weight: .bold, token: .labelSecondary)
                VStack(spacing: 4) {
                  detailsRow("􁎢", L.t("perps.new_position.funding_rate"), String(format: "%.6f%%", numeric(market.context.funding) * 100), highlighted: true)
                  detailsRow("􀘾", L.t("perps.new_position.max_slippage"), "\(PerpsRules.maxSlippagePercent)%")
                }
              }
            }.padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 20)
          }
          // PerpsNewPositionScreen.tsx:9 and PerpsNavigatorFooter.tsx:341-365 reserve footer space.
          .padding(.bottom, onBack == nil ? 0 : 90)
          if onBack == nil { footer(market) }
        }
        .overlay(alignment: .bottom) {
          if onBack != nil {
            GeometryReader { geometry in
              footer(market)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .offset(y: -max(0, geometry.frame(in: .global).maxY - keyboard.top))
                .animation(.easeOut(duration: keyboard.animationDuration), value: keyboard.top)
            }
          }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(item: $editingTrigger) { kind in triggerSheet(kind, market: market) }
        .task(id: symbol) {
          initializeAmount()
          leverage = Double(max(1, market.asset.maxLeverage))
          guard let address = app.account?.address else { return }
          struct AssetData: Decodable {
            struct Leverage: Decodable { let value: Int }
            let leverage: Leverage?
          }
          do {
            let data: AssetData = try await HyperliquidInfoClient().request(["type": "activeAssetData", "coin": symbol, "user": address])
            guard !Task.isCancelled else { return }
            leverage = Double(min(max(1, data.leverage?.value ?? 1), max(1, market.asset.maxLeverage)))
          } catch {
            if !Task.isCancelled { Log.warn("[perps] leverage lookup failed: \(error.localizedDescription)") }
          }
        }
        .onChange(of: store.availableBalance) { _, balance in
          if let balance, (Decimal(string: amount) ?? 0) > balance {
            var raw = balance, rounded = Decimal()
            NSDecimalRound(&rounded, &raw, 2, .plain)
            amount = perpsFixedAmount(rounded)
          } else if !didInitializeAmount {
            initializeAmount()
          }
        }
        .onChange(of: app.account?.address) { _, _ in
          didInitializeAmount = false
          amount = ""
          initializeAmount()
        }
      } else { ProgressView() }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(colorScheme == .dark ? RColor.Perps.navigationDark : RColor.Perps.navigationLight).navigationTitle(L.t("perps.actions.new_position")).navigationBarTitleDisplayMode(.inline)
      .alert(L.t("perps.common.error_submitting_order"), isPresented: Binding(get: { submissionError != nil }, set: { if !$0 { submissionError = nil } })) {
        Button("OK", role: .cancel) { submissionError = nil }
      } message: { Text(submissionError ?? "") }
  }


  private func initializeAmount() {
    // AmountInputCard.tsx:340-373 preserves a cleared input when the balance changes.
    guard !didInitializeAmount, let balance = store.availableBalance else { return }
    didInitializeAmount = true
    var raw = min(balance, max(10, balance / 2)), rounded = Decimal()
    NSDecimalRound(&rounded, &raw, 2, .plain)
    // AmountInputCard.tsx:447-454 initializes the slider amount as currency.
    amount = perpsFixedAmount(rounded)
  }

  private func leverageSnapPoints(_ maximum: Int) -> [Double] {
    guard maximum > 1 else { return [0] }
    if maximum < 10 { return (1...maximum).map { Double($0 - 1) / Double(maximum - 1) } }
    let minimum = Int(ceil(Double(maximum - 1) / 7))
    let interval = [2, 5, 10, 20].first(where: { $0 >= minimum }) ?? minimum
    return [0] + stride(from: interval, to: maximum, by: interval).map { Double($0 - 1) / Double(maximum - 1) } + [1]
  }

  private func detailsRow(_ icon: String, _ title: String, _ value: String, highlighted: Bool = false) -> some View {
    HStack(spacing: 12) {
      RText(icon, .sub15, weight: .medium, token: .labelSecondary).frame(width: 20)
      RText(title, .body17, weight: .medium, token: .labelSecondary)
      Spacer()
      RText(value, .body17, weight: .semibold, token: .labelSecondary)
    }.padding(.leading, 10).padding(.trailing, 12).frame(height: 36)
      .background(highlighted ? RColor.label.opacity(0.025) : .clear, in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(highlighted ? RColor.separatorSecondary.opacity(0.01) : .clear, lineWidth: 5 / 3))
  }

  private func footer(_ market: PerpsMarket) -> some View {
    HStack(spacing: 12) {
      Button { if let onBack { onBack() } else { dismiss() } } label: {
        // PerpsNavigatorFooter.tsx:61-63,201 uses theme-aware text on the back button.
        RText("􀯶", .title20, weight: .black, color: colorScheme == .dark && isLong ? .black : .white)
          .frame(width: 48, height: 48).background(isLong ? RColor.Perps.tradePositive : RColor.Perps.tradeNegative, in: Circle())
      }.buttonStyle(.pressAnimation())
      DelegationHoldToActivateButton(
        backgroundColor: isLong ? RColor.Perps.tradePositive : RColor.Perps.tradeNegative,
        disabledBackgroundColor: (isLong ? RColor.Perps.tradePositive : RColor.Perps.tradeNegative).opacity(0.07),
        disabled: !canSubmit, isProcessing: submitting,
        label: L.t(isLong ? "perps.new_position.hold_to_long" : "perps.new_position.hold_to_short"),
        processingLabel: L.t("perps.common.submitting"),
        showBiometryIcon: false, height: 48,
        textColor: canSubmit ? (colorScheme == .dark && isLong ? .black : .white) : (isLong ? RColor.Perps.tradePositive : RColor.Perps.tradeNegative).opacity(0.4),
        progressColor: canSubmit ? (colorScheme == .dark && isLong ? .black : .white) : (isLong ? RColor.Perps.tradePositive : RColor.Perps.tradeNegative).opacity(0.4)
      ) { Task { await submit(market) } }
    // PerpsNavigatorFooter.tsx:347-365 gives the sticky footer its own surface and top border, and pads its bottom
    // by max(safeAreaInsets.bottom, 20) + 4.
    }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, max(TabBarMetrics.safeBottom, 20) + 4)
      .background(colorScheme == .dark ? RColor.Perps.surfacePrimary : RColor.Perps.navigationLight)
      .overlay(alignment: .top) { if colorScheme == .dark { perpsGreen.opacity(0.1).frame(height: 2) } }
  }

  private var canSubmit: Bool {
    guard let balance = store.availableBalance,
          let value = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")),
          value > 0, value <= balance else { return false }
    if let market = store.markets.first(where: { $0.symbol == symbol }),
       let maximum = PerpsRules.maxMargin(market: market, leverage: Int(leverage)), value > maximum { return false }
    return value >= minimumMargin
  }

  private var minimumMargin: Decimal {
    var minimum = PerpsRules.minimumNotional / Decimal(Int(leverage))
    var rounded = Decimal()
    NSDecimalRound(&rounded, &minimum, 2, .up)
    return rounded
  }

  private func liquidationPrice(_ market: PerpsMarket) -> Decimal? {
    guard let margin = Decimal(string: amount), let entry = Decimal(string: market.price) else { return nil }
    return PerpsRules.liquidationPrice(market: market, margin: margin, entry: entry, leverage: Int(leverage), isLong: isLong)
  }

  private func triggerButton(_ kind: TriggerKind, disabled: Bool) -> some View {
    Button { editingTrigger = kind } label: {
      HStack {
        RText(L.t(kind.isProfit ? "perps.trigger_orders.add_take_profit" : "perps.trigger_orders.add_stop_loss"), .title20, weight: .heavy, color: accent)
        Spacer()
        Image(systemName: "plus").font(.system(size: 20, weight: .heavy)).foregroundStyle(accent)
      }.padding(20).background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
    }.buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.4 : 1)
  }

  private func triggerCard(_ kind: TriggerKind, value: String, market: PerpsMarket) -> some View {
    let entry = numeric(market.price)
    let pnl = entry > 0 ? (numeric(value) / entry - 1) * numeric(amount) * leverage * (isLong ? 1 : -1) : 0
    return HStack {
      VStack(alignment: .leading, spacing: 8) {
        RText(L.t(kind.isProfit ? "perps.trigger_orders.take_profit" : "perps.trigger_orders.stop_loss"), .caption13, weight: .bold, token: .labelSecondary)
        HStack {
          RText(price(value), .body17, weight: .heavy)
          RText(L.t("perps.trigger_orders.sell") + " 100%", .body17, weight: .bold, token: .labelTertiary)
        }
        RText(L.t(kind.isProfit ? "perps.trigger_orders.gain" : "perps.trigger_orders.loss") + " " + perpsFormatUSD(Decimal(pnl)), .caption13, weight: .bold, color: kind.isProfit ? RColor.positive : RColor.negative)
      }
      Spacer()
      Button { if kind.isProfit { takeProfit = nil } else { stopLoss = nil } } label: {
        Image(systemName: "trash").frame(width: 44, height: 44)
      }.accessibilityLabel(L.t("button.delete"))
    }.padding(20).background(accent.opacity(0.03), in: RoundedRectangle(cornerRadius: 28))
  }

  private func triggerSheet(_ kind: TriggerKind, market: PerpsMarket) -> some View {
    PerpsNewTriggerSheet(market: market, isLong: isLong, isProfit: kind.isProfit, liquidation: liquidationPrice(market), margin: amount, leverage: Int(leverage)) { value in
      if kind.isProfit { takeProfit = value } else { stopLoss = value }
    }
  }

  @MainActor private func submit(_ market: PerpsMarket) async {
    // hyperliquid-exchange-client.ts:99-103 treats a read-only wallet as a canceled order.
    guard !submitting, canSubmit, let account = app.account, !account.isReadOnly else { return }
    submitting = true
    defer { submitting = false }
    do {
      let triggers: [(price: String, takeProfit: Bool)] = [(takeProfit, true), (stopLoss, false)].compactMap { price, kind in price.map { ($0, kind) } }
      // PerpsNavigatorFooter.tsx:225-234 reads the latest midprice at submission, not at render time.
      let currentMarket = store.markets.first(where: { $0.symbol == symbol }) ?? market
      try await HyperliquidExchangeClient.shared.openPosition(market: currentMarket, isLong: isLong, margin: amount, leverage: Int(leverage), address: account.address, triggers: triggers)
      await store.refresh(address: account.address)
      if let onSuccess { onSuccess() } else { dismiss() }
    } catch is CancellationError {
      return
    } catch WalletError.noWallet {
      // hyperliquid-exchange-client.ts:38-49,102-103 treats an unavailable signing wallet as canceled.
      return
    } catch LedgerError.status(0x6985) {
      return
    } catch {
      // utils.ts:46-50 strips Hyperliquid's order and asset wrapper from the alert.
      let message = error.localizedDescription
      if let regex = try? NSRegularExpression(pattern: #"Order \d+: (.+)\. asset=\d+"#),
         let match = regex.firstMatch(in: message, range: NSRange(message.startIndex..., in: message)),
         let range = Range(match.range(at: 1), in: message) {
        submissionError = String(message[range])
      } else {
        submissionError = message
      }
    }
  }
}

private struct PerpsNewTriggerSheet: View {
  let market: PerpsMarket
  let isLong: Bool
  let isProfit: Bool
  let liquidation: Decimal?
  let margin: String
  let leverage: Int
  let onAdd: (String) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @FocusState private var focused: Bool
  @State private var target = ""

  private var current: Double { numeric(market.price) }
  private var targetValue: Double { numeric(target) }
  private var above: Bool { isLong == isProfit }
  private var outsideLiquidation: Bool {
    guard !isProfit, let liquidation, liquidation > 0 else { return false }
    let boundary = NSDecimalNumber(decimal: liquidation).doubleValue
    return isLong ? targetValue <= boundary : targetValue >= boundary
  }
  private var valid: Bool {
    // CreateTriggerOrderBottomSheet.tsx:163-170 accepts equality below the current price.
    PerpsRules.triggerIsValid(target: Decimal(targetValue), current: Decimal(current), isLong: isLong, takeProfit: isProfit, liquidation: liquidation, allowsEqualBelow: true)
  }


  var body: some View {
    VStack(spacing: 24) {
      VStack(spacing: 24) {
        HStack {
          RText(L.t(isProfit ? "perps.trigger_orders.take_profit" : "perps.trigger_orders.stop_loss"), .title20, weight: .heavy)
          Spacer()
          VStack(alignment: .trailing, spacing: 12) {
            RText(L.t("perps.common.current_price"), .sub15, weight: .bold, token: .labelTertiary)
            HStack(spacing: 4) {
              RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market.symbol, size: 14)
              RText(price(market.price), .sub15, weight: .heavy, token: .labelSecondary)
            }
          }
        }.padding(.horizontal, 12)
        VStack(alignment: .leading, spacing: 14) {
          HStack {
            RText(L.t("perps.trigger_orders.price"), .title20, weight: .heavy, color: perpsGreen)
            Spacer()
            Text("$").font(.custom(RainbowWeight.heavy.rawValue, size: 30)).foregroundStyle(perpsGreen)
            TextField("0", text: $target).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
              .font(.custom(RainbowWeight.heavy.rawValue, size: 30)).foregroundStyle(perpsGreen)
              .focused($focused).frame(maxWidth: 180)
              .onChange(of: target) { _, value in
                let formatted = PerpsRules.formatTriggerInput(value, sizeDecimals: market.asset.szDecimals)
                if target != formatted { target = formatted }
              }
          }.padding(.horizontal, 20).frame(height: 66).background(perpsGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
          HStack(spacing: 6) {
            if current > 0 {
              RText(valid ? String(format: "%+.2f%%", (targetValue / current - 1) * 100) : "􀇿", .sub15, weight: .bold, color: valid && targetValue > current ? RColor.positive : RColor.negative)
            }
            RText(validationDescription, .sub15, weight: .bold, token: .labelTertiary)
          }.padding(.horizontal, 8)
        }
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        HStack {
          RText(L.t(isProfit ? "perps.trigger_orders.projected_profit" : "perps.trigger_orders.projected_loss"), .body17, token: .labelSecondary)
          Spacer()
          let pnl = current > 0 ? (targetValue / current - 1) * numeric(margin) * Double(leverage) * (isLong ? 1 : -1) : 0
          RText(valid ? perpsFormatUSD(Decimal(pnl)) : "-", .body17, weight: .semibold, token: .labelSecondary)
        }.padding(12).background(perpsGreen.opacity(0.03), in: RoundedRectangle(cornerRadius: 14))
      }.padding(.horizontal, 24)
      HStack(spacing: 12) {
        Button { dismiss() } label: {
          RText(L.t("perps.common.cancel"), .title20, weight: .bold, token: .labelTertiary)
            .frame(maxWidth: .infinity).frame(height: 48).background(RColor.separatorSecondary.opacity(0.3), in: Capsule())
        }
        Button { onAdd(target); dismiss() } label: {
          RText(L.t("perps.trigger_orders.add"), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
            .frame(maxWidth: .infinity).frame(height: 48).background(perpsGreen, in: Capsule())
        }.disabled(!valid).opacity(valid ? 1 : 0.5)
      }.padding(.horizontal, 18)
    }
    .padding(.top, 28)
    .presentationDetents([.height(360)])
    .presentationDragIndicator(.visible)
    .onAppear {
      guard current > 0 else { return }
      let initial = PerpsRules.initialTrigger(current: current,
        liquidation: liquidation.map { NSDecimalNumber(decimal: $0).doubleValue }, isLong: isLong, takeProfit: isProfit,
        upper: 1.05, lower: 0.95, upperBuffer: 1.1, lowerBuffer: 0.9,
        midpoint: { ($0 + $1) / 2 })
      target = PerpsRules.formatTriggerInput(AmountFormatting.plainString(Decimal(initial)), sizeDecimals: market.asset.szDecimals)
      focused = true
    }
  }

  private var validationDescription: String {
    let direction = L.t(above ? "perps.trigger_orders.above" : "perps.trigger_orders.below")
    if !valid {
      if outsideLiquidation, let liquidation {
        return L.t("perps.trigger_orders.must_be") + " " + L.t(isLong ? "perps.trigger_orders.above" : "perps.trigger_orders.below") + " " + L.t("perps.common.liq_price") + " (" + price(AmountFormatting.plainString(liquidation)) + ")"
      }
      return L.t("perps.trigger_orders.must_be") + " " + direction + " " + price(market.price)
    }
    return direction + " " + L.t("perps.common.current_price").lowercased()
  }
}
