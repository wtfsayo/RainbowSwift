// Port of src/features/discover/components/DiscoverSection.tsx
// DiscoverSection.tsx:38-43; MarketList.tsx:58-73; MarketCell.tsx:22,46-47,65-135.
// Sections follow the Firestore surface; loading cards preserve RN's dimensions.
import SwiftUI

struct DiscoverSections: View {
  let surface: DiscoverSurfaceStore
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var selectedEvent: PolymarketEvent?
  @AppStorage("hasSeenPerpsExplainSheet") private var hasSeenPerpsExplainSheet = false
  @State private var showingPerpsExplain = false
  let tab: String
  let scrollToTop: Int
  @Binding var scrollOffset: CGFloat
  let onSelect: (DiscoverMarketToken) -> Void
  let onTapSearch: () -> Void

  var body: some View {
    ScrollViewReader { proxy in
    ScrollView {
      GeometryReader { geometry in
        Color.clear.preference(key: DiscoverScrollOffsetKey.self, value: -geometry.frame(in: .named("discover-scroll")).minY)
      }.frame(height: 0).id("discover-top")
      if let sections = surface.tabs.first(where: { $0.id == tab })?.items {
        VStack(alignment: .leading, spacing: 32) {
          ForEach(sections) { section in
            if ["market_pill.carousel", "market_tile.carousel", "market_tile.grid"].contains(section.display ?? ""),
               let placement = section.placement {
              let isPerp = surface.placementSources[placement] == "hyperliquid"
              let tokenItems = isPerp ? nil : surface.tokens[placement]
              let perpItems = isPerp ? surface.perps[placement] : nil
              let isGrid = section.display == "market_tile.grid"
              let isTile = section.display != "market_pill.carousel"
              if (!isPerp || remoteConfig.bool("perps_enabled")) &&
                  (tokenItems == nil && perpItems == nil || !(tokenItems?.isEmpty ?? true) || !(perpItems?.isEmpty ?? true)) {
                VStack(alignment: .leading, spacing: 20) {
                  title(section, root: isPerp ? "perps" : "tokens",
                        loaded: !(tokenItems?.isEmpty ?? true) || !(perpItems?.isEmpty ?? true))
                  if isGrid {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                      if let tokenItems {
                        ForEach(tokenItems) { token in
                          Button { onSelect(token) } label: { DiscoverTokenCard(token: token, tile: true, flexible: true) }
                            .buttonStyle(.pressAnimation(scaleTo: 0.96))
                        }
                      } else if let perpItems {
                        ForEach(Array(perpItems.prefix(section.limit ?? perpItems.count))) { market in
                          Button { router.present(.perps) } label: { DiscoverPerpCard(market: market, tile: true, flexible: true) }
                            .buttonStyle(.pressAnimation(scaleTo: 0.96))
                        }
                      } else {
                        ForEach(0..<4) { _ in BlockSkeleton(borderRadius: 24).frame(height: 186) }
                      }
                    }.padding(.horizontal, 12)
                  } else {
                    ScrollView(.horizontal) {
                      HStack(spacing: 12) {
                        if let tokenItems {
                          ForEach(tokenItems) { token in
                            Button { onSelect(token) } label: { DiscoverTokenCard(token: token, tile: isTile) }
                              .buttonStyle(.pressAnimation(scaleTo: 0.96))
                          }
                        } else if let perpItems {
                          ForEach(perpItems) { market in
                            Button { router.present(.perps) } label: { DiscoverPerpCard(market: market, tile: isTile) }
                              .buttonStyle(.plain)
                          }
                        } else {
                          ForEach(0..<5) { _ in
                            BlockSkeleton(borderRadius: isTile ? 24 : 99)
                              .frame(width: isTile ? 176 : 220, height: isTile ? 186 : 68)
                          }
                        }
                      }.padding(.horizontal, 12)
                    }.scrollIndicators(.hidden)
                  }
                }
              }
            } else if section.display == "market_cell.list", let placement = section.placement {
              let items = surface.tokens[placement]
              let perpItems = surface.perps[placement]
              if (surface.placementSources[placement] != "hyperliquid" || remoteConfig.bool("perps_enabled")) &&
                  (items == nil && perpItems == nil || !(items?.isEmpty ?? true) || !(perpItems?.isEmpty ?? true)) {
                VStack(alignment: .leading, spacing: 20) {
                  title(section, root: surface.placementSources[placement] == "hyperliquid" ? "perps" : "tokens",
                        loaded: !(items?.isEmpty ?? true) || !(perpItems?.isEmpty ?? true))
                  VStack(spacing: 8) {
                    if let items {
                      ForEach(items) { token in
                        Button { onSelect(token) } label: { DiscoverMarketRow(token: token) }
                          .buttonStyle(.pressAnimation(scaleTo: 0.96))
                      }
                    } else if let perpItems {
                      ForEach(Array(perpItems.prefix(section.limit ?? perpItems.count))) { market in
                        Button { router.present(.perps) } label: {
                          DiscoverPerpRow(market: market)
                        }.buttonStyle(.plain)
                      }
                    } else {
                      ForEach(0..<(section.limit ?? 5), id: \.self) { _ in
                        BlockSkeleton(borderRadius: 24).frame(height: 64)
                      }
                    }
                  }.padding(.horizontal, 12)
                }
              }
            } else if section.display == "prediction_tile_widget.carousel",
                      remoteConfig.bool("polymarket_enabled") || ExperimentalFlags.isOn(.polymarket),
                      let placement = section.placement {
              let items = surface.predictions[placement]
              if items == nil || !(items?.isEmpty ?? true) {
                VStack(alignment: .leading, spacing: 20) {
                  title(section, root: "predictions", loaded: items?.isEmpty == false)
                  ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                      if let items {
                        ForEach(items) { event in
                          DiscoverPredictionCard(event: event) { selectedEvent = event }
                        }
                      } else {
                        ForEach(0..<5) { _ in BlockSkeleton(borderRadius: 30).frame(width: 280, height: 280) }
                      }
                    }.padding(.horizontal, 12)
                  }.scrollIndicators(.hidden)
                }
              }
            }
          }
        }
        .padding(.top, 20)
        .padding(.bottom, 24)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("discover-section-page-\((surface.tabs.firstIndex(where: { $0.id == tab }) ?? 0) + 1)")
      } else {
        VStack(alignment: .leading, spacing: 32) {
          ForEach(0..<3) { section in
            VStack(alignment: .leading, spacing: 20) {
              BlockSkeleton(borderRadius: 12)
                .frame(width: section == 0 ? 96 : 148, height: 30)
              GeometryReader { geometry in
                HStack(spacing: 12) {
                  ForEach(0..<2) { _ in
                    BlockSkeleton(borderRadius: 20)
                      .frame(width: geometry.size.width * 0.48, height: 166)
                  }
                }
              }.frame(height: 166)
            }
          }
        }.padding(.horizontal, 20).padding(.top, 20)
      }
    }
    .coordinateSpace(name: "discover-scroll")
    .onPreferenceChange(DiscoverScrollOffsetKey.self) { scrollOffset = $0 }
    .onChange(of: scrollToTop) { _, _ in
      withAnimation { proxy.scrollTo("discover-top", anchor: .top) }
    }
    .refreshable { await surface.refresh() }
    .scrollIndicators(.hidden)
    .sheet(item: $selectedEvent) { event in
      NavigationStack { PolymarketEventScreen(eventId: event.id) }
    }
    .sheet(isPresented: $showingPerpsExplain, onDismiss: {
      hasSeenPerpsExplainSheet = true
      router.present(.perps)
    }) {
      PerpsExplainSheet()
        .presentationDetents([.large])
    }
    }
  }

  private func title(_ section: DiscoverSurfaceNode, root: String, loaded: Bool) -> some View {
    let localized = L.t("discover.sections.\(section.id)")
    let canNavigate = loaded && section.destination?.first == root
    return Button {
      switch root {
      case "tokens": onTapSearch()
      case "predictions": router.present(.polymarket)
      default: navigateToPerps()
      }
    } label: {
      HStack(spacing: 4) {
        RText(localized.hasPrefix("[missing ") ? section.label : localized, .heading22, weight: .heavy)
        if canNavigate {
          RText("\u{100BFB}", RainbowType(size: 15, lineHeight: 20, tracking: 0, weight: .heavy), weight: .heavy, token: .labelQuaternary)
        }
      }
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .disabled(!canNavigate)
    .padding(.leading, 24)
  }

  private func navigateToPerps() {
    if hasSeenPerpsExplainSheet {
      router.present(.perps)
    } else {
      showingPerpsExplain = true
    }
  }
}

private struct DiscoverScrollOffsetKey: PreferenceKey {
  static let defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct DiscoverPerpCard: View {
  let market: PerpsMarket
  let tile: Bool
  var flexible = false
  @Environment(\.colorScheme) private var colorScheme
  private var accent: Color {
    let hex = market.metadata?.colors.color ?? market.metadata?.colors.fallbackColor ?? "#3ECFAD"
    return Color(hex: UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x3ECFAD)
  }

  private var change: Double {
    let previous = Double(market.context.prevDayPx) ?? 0
    return previous > 0 ? ((Double(market.price) ?? 0) / previous - 1) * 100 : 0
  }

  var body: some View {
    Group {
      if tile {
        VStack(alignment: .leading, spacing: 0) {
          HStack(alignment: .top) {
            icon(size: 52)
            Spacer(minLength: 0)
            RText(String(format: "%@ %.2f%%", change >= 0 ? "↑" : "↓", abs(change)), .sub15, weight: .bold,
                  color: change >= 0 ? RColor.positive : RColor.negative)
          }
          DiscoverPerpSparkline(market: market).frame(height: 52).padding(.top, 6)
          Spacer(minLength: 0)
          VStack(alignment: .leading, spacing: 12) {
            RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .bold, numberOfLines: 1)
            RText(perpsAssetPrice(market.price), .sub15, weight: .bold, token: .labelSecondary)
          }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 18)
        .frame(maxWidth: flexible ? .infinity : nil, minHeight: 186, maxHeight: 186, alignment: .topLeading)
        .frame(width: flexible ? nil : 176)
        .background {
          RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(colorScheme == .dark ? Color(hex: 0x202429).opacity(0.4) : Color.white.opacity(0.92))
            .overlay {
              RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [accent.opacity(colorScheme == .dark ? 0.16 : 0.06), .clear],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
          .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.05 : 0.8), lineWidth: 5.0 / 3))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.06), radius: 24, y: 4)
      } else {
        HStack(spacing: 12) {
          icon(size: 48)
          VStack(alignment: .leading, spacing: 12) {
            RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .bold, numberOfLines: 1)
            HStack(spacing: 8) { priceText; changeText }
          }
        }
        .padding(.leading, 10).padding(.trailing, 22).frame(height: 68)
        .background {
          Capsule().fill(colorScheme == .dark ? Color(hex: 0x202429).opacity(0.3) : .clear)
            .overlay {
              Capsule().fill(LinearGradient(colors: [accent.opacity(colorScheme == .dark ? 0.16 : 0.06), .clear],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .overlay(Capsule().strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.05 : 0.8)))
      }
    }
  }

  private func icon(size: CGFloat) -> some View {
    DiscoverPerpIcon(market: market, size: size, badgeOnRight: !tile)
  }
  private var priceText: some View {
    RText(perpsAssetPrice(market.price), .caption13, weight: .bold, token: .labelSecondary)
  }
  private var changeText: some View {
    RText(String(format: "%@ %.2f%%", change >= 0 ? "↑" : "↓", abs(change)), .caption13, weight: .bold,
          color: change >= 0 ? RColor.positive : RColor.negative)
  }
}

// MarketIcon.tsx:9-12,51-74; MarketLeverageBadge.tsx:27-40.
private struct DiscoverPerpIcon: View {
  let market: PerpsMarket
  let size: CGFloat
  let badgeOnRight: Bool
  private var accent: Color {
    let hex = market.metadata?.colors.color ?? market.metadata?.colors.fallbackColor ?? "#3ECFAD"
    return Color(hex: UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x3ECFAD)
  }
  var body: some View {
    RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market.symbol, size: size - 8)
      .frame(width: size, height: size)
      .overlay(Circle().strokeBorder(accent, lineWidth: 8 / 3))
      .overlay(alignment: badgeOnRight ? .topTrailing : .topLeading) {
        RText("\(market.asset.maxLeverage)x", .mini11, weight: .heavy, color: .black)
          .padding(5).background(accent, in: RoundedRectangle(cornerRadius: 8))
          .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.24)))
          .offset(x: badgeOnRight ? 4 : -4, y: -4)
      }
  }
}

// hyperliquidLineChartsStore.ts:34-49: one-day, one-hour candle closes.
private struct DiscoverPerpSparkline: View {
  let market: PerpsMarket
  @State private var points: [Double] = []
  private var positive: Bool { (Double(market.price) ?? 0) >= (Double(market.context.prevDayPx) ?? 0) }
  var body: some View {
    ZStack {
      DiscoverSparkline(points: points, filled: true)
        .fill(LinearGradient(colors: [(positive ? RColor.positive : RColor.negative).opacity(0.35), .clear],
                             startPoint: .top, endPoint: .bottom))
      DiscoverSparkline(points: points)
        .stroke(positive ? RColor.positive : RColor.negative, style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
    }
      .task(id: market.symbol) {
        let end = Int64(Date().timeIntervalSince1970 * 1000)
        let candles: [PerpsCandle]? = try? await HyperliquidInfoClient().request(["type": "candleSnapshot", "req": [
          "coin": market.symbol, "interval": "1h", "startTime": end - 86_400_000, "endTime": end
        ]])
        points = (candles ?? []).filter { $0.T > end - 86_400_000 && $0.T < end }
          .sorted { $0.T < $1.T }.compactMap { Double($0.c) }
      }
  }
}

private struct DiscoverPerpRow: View {
  let market: PerpsMarket
  private var change: Double {
    let previous = Double(market.context.prevDayPx) ?? 0
    return previous > 0 ? ((Double(market.price) ?? 0) / previous - 1) * 100 : 0
  }
  var body: some View {
    HStack(spacing: 12) {
      DiscoverPerpIcon(market: market, size: 40, badgeOnRight: true)
      VStack(alignment: .leading, spacing: 12) {
        RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .heavy, numberOfLines: 1)
        HStack(spacing: 8) {
          RText(AmountFormatting.nativeDisplay(Decimal(string: market.price) ?? 0), .sub15, weight: .bold, token: .labelSecondary)
          RText(String(format: "%@ %.2f%%", change >= 0 ? "↑" : "↓", abs(change)), .sub15, weight: .bold,
                color: change >= 0 ? RColor.positive : RColor.negative)
        }
      }
      Spacer(minLength: 0)
      DiscoverPerpSparkline(market: market).frame(width: 64, height: 34).padding(.trailing, 4)
    }
    .padding(.leading, 12).padding(.trailing, 18).frame(height: 64)
    .background(RColor.surfaceSecondaryElevated.opacity(0.4), in: RoundedRectangle(cornerRadius: 24))
  }
}

// PredictionMarketTileCard.tsx:37-40,63-168.
private struct DiscoverPredictionCard: View {
  let event: PolymarketEvent
  let onPress: () -> Void
  @State private var trade: PredictionTrade?
  @State private var accent = RColor.blue

  private struct PredictionTrade: Identifiable {
    let market: PolymarketMarket
    let index: Int
    var id: String { "\(market.id):\(index)" }
  }

  private var outcomes: [(PolymarketMarket, Int, String, Double)] {
    let markets = (event.markets ?? []).filter { $0.active != false && $0.closed != true }
    guard let first = markets.first else { return [] }
    if markets.count == 1 {
      return Array(first.outcomeNames.prefix(2).enumerated()).map { index, title in
        (first, index, title, index < first.prices.count ? (Double(first.prices[index]) ?? 0) : 0)
      }
    }
    func odds(_ market: PolymarketMarket) -> Double {
      market.lastTradePrice ?? ((market.bestAsk != nil && market.bestBid != nil)
        ? ((market.bestAsk ?? 0) + (market.bestBid ?? 0)) / 2
        : (market.prices.first.flatMap(Double.init) ?? 0))
    }
    let aboveFive = markets.filter { odds($0) >= 0.05 }
    let aboveOne = markets.filter { odds($0) >= 0.01 }
    let selected = aboveFive.count >= 2 ? aboveFive : aboveOne.count >= 2 ? aboveOne : markets
    return selected.prefix(2).map { market in
      (market, 0, market.groupItemTitle ?? market.outcomeNames.first ?? market.question, market.prices.first.flatMap(Double.init) ?? odds(market))
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 16) {
        AsyncImage(url: (event.icon ?? event.image).flatMap(URL.init(string:))) { image in
          image.resizable().scaledToFill()
        } placeholder: { RoundedRectangle(cornerRadius: 10).fill(RColor.surfaceSecondaryElevated) }
        .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 10))
        VStack(alignment: .leading, spacing: 16) {
          RText(event.title, .title20, weight: .heavy, numberOfLines: 2)
          if let volume = event.volume {
            RText("\(AmountFormatting.nativeDisplay(Decimal(volume))) \(L.t("market_data.vol"))", .caption13, weight: .bold, token: .labelTertiary)
          }
        }
      }.padding(.horizontal, 10)
      Spacer(minLength: 0)
      VStack(spacing: 4) {
        ForEach(Array(outcomes.enumerated()), id: \.offset) { _, row in
          HStack(spacing: 10) {
            Button { trade = PredictionTrade(market: row.0, index: row.1) } label: {
              VStack(spacing: 2) {
                RText(String(format: "%.0f%%", row.3 * 100), .caption13, weight: .heavy, color: .white)
                if row.3 > 0 { RText(String(format: "%.1fx", 1 / row.3), .mini11, weight: .bold, color: .white.opacity(0.8)) }
              }
              .frame(width: 60, height: 40)
              .background(accent.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
              .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.1), lineWidth: 2))
            }.buttonStyle(.plain)
            RText(row.2, .body17, weight: .bold, numberOfLines: 1)
            Spacer(minLength: 0)
          }
          .padding(.leading, 6).padding(.trailing, 12).frame(height: 52)
          .background(accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 20))
          .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(accent.opacity(0.08), lineWidth: 2))
        }
      }
    }
    .padding(.horizontal, 10).padding(.top, 20).padding(.bottom, 10)
    .frame(width: 280, height: 280)
    .background(LinearGradient(colors: [accent.opacity(0.24), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
    .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 30))
    .clipShape(RoundedRectangle(cornerRadius: 30))
    .contentShape(RoundedRectangle(cornerRadius: 30))
    .onTapGesture(perform: onPress)
    .sheet(item: $trade) { selected in
      PolymarketTradeSheet(market: selected.market, event: event, outcomeIndex: selected.index, tokenID: nil)
    }
    .task(id: event.id) {
      if let url = (event.icon ?? event.image).flatMap(URL.init(string:)),
         let color = await AssetColor.dominantColor(imageURL: url) { accent = color }
    }
  }
}

private struct DiscoverMarketRow: View {
  @Environment(\.colorScheme) private var colorScheme
  let token: DiscoverMarketToken
  @State private var accent = Color.clear
  private var changeColor: Color {
    token.change > 0 ? RColor.positive : token.change < 0 ? RColor.negative : RColor.labelTertiary
  }

  var body: some View {
    HStack(spacing: 12) {
      Group {
        if token.iconURL != nil {
          AsyncImage(url: token.iconURL) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
            .clipShape(Circle())
        } else {
          RText(String(token.name.prefix(1)), .caption13, weight: .heavy, color: accent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(Circle().strokeBorder(accent, lineWidth: 2))
        }
      }.frame(width: 40, height: 40)
      VStack(alignment: .leading, spacing: 12) {
        RText(token.name, .body17, weight: .heavy, numberOfLines: 1)
        HStack(spacing: 8) {
          RText(token.price >= 1 ? AmountFormatting.nativeDisplay(Decimal(token.price)) : NativeCurrency.selected.symbol + AmountFormatting.significantDecimals(Decimal(token.price), decimals: 8), .sub15, weight: .bold, token: .labelSecondary)
          RText(token.change >= 0 ? "􀄨" : "􀄩", RainbowType(size: 12, lineHeight: 16, tracking: 0, weight: .heavy), color: changeColor)
            .frame(width: 12, height: 8)
          RText(String(format: "%.2f%%", abs(token.change)), .sub15, weight: .bold, color: changeColor)
        }
      }
      Spacer(minLength: 0)
      ZStack {
        DiscoverSparkline(points: token.points, filled: true)
          .fill(LinearGradient(colors: [changeColor.opacity(0.35), changeColor.opacity(0)],
                               startPoint: .top, endPoint: .bottom))
        DiscoverSparkline(points: token.points)
          .stroke(changeColor, style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
      }
      .frame(width: 64, height: 34).padding(.trailing, 4)
    }
    .padding(.leading, 12).padding(.trailing, 18).frame(height: 64)
    .background(LinearGradient(colors: [colorScheme == .dark ? accent.opacity(0.16) : Color(hex: 0x838E99).opacity(0.06), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
    .background(colorScheme == .dark ? Color(hex: 0x202429).opacity(0.4) : Color.white.opacity(0.92))
    .clipShape(RoundedRectangle(cornerRadius: 24))
    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.05 : 0.8), lineWidth: colorScheme == .dark ? 1 : 2))
    .task(id: "\(token.id)-\(colorScheme)") {
      let color = await AssetColor.color(for: token.walletAsset(networks: [:]), isDark: colorScheme == .dark)
      if !Task.isCancelled { accent = color }
    }
  }
}

private struct DiscoverSparkline: Shape {
  let points: [Double]
  var filled = false
  func path(in rect: CGRect) -> Path {
    guard points.count > 1, let low = points.min(), let high = points.max() else { return Path() }
    let range = high - low
    let padding = range == 0 ? max(abs(high) * 0.02, .ulpOfOne) : range * 0.08
    let minPrice = low - padding
    let priceRange = range + padding * 2
    var path = Path()
    for (index, value) in points.enumerated() {
      let point = CGPoint(x: rect.minX + rect.width * CGFloat(index) / CGFloat(points.count - 1),
                          y: rect.minY + 2.25 + (rect.height - 4.5) * (1 - CGFloat((value - minPrice) / priceRange)))
      if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    if filled {
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
      path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
      path.closeSubpath()
    }
    return path
  }
}

struct DiscoverSearchResults: View {
  let store: DiscoverStore
  let query: String
  let onSelect: (DiscoverToken) -> Void
  @State private var unverifiedToken: DiscoverToken?
  @State private var showingUnverified = false

  private var favoriteTokens: [DiscoverToken] {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return store.favorites.filter {
      (store.selectedChain == nil || $0.chainId == store.selectedChain) &&
      (text.isEmpty || $0.name.lowercased().contains(text) || $0.symbol.lowercased().contains(text) || $0.address.lowercased() == text)
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  private var results: [DiscoverToken] {
    store.tokens.filter { token in
      (store.selectedChain == nil || token.chainId == store.selectedChain) &&
      !favoriteTokens.contains(where: { $0.id == token.id })
    }
  }

  var body: some View {
    Group {
    if results.isEmpty && favoriteTokens.isEmpty && !store.isLoading {
      VStack(spacing: 16) {
        Text("👻").font(.system(size: 26))
        RText(L.t("exchange.no_results.nothing_here"), .body17, weight: .bold)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .padding(.bottom, 79)
    } else {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        if store.isLoading && store.tokens.isEmpty && favoriteTokens.isEmpty {
          ForEach(0..<10) { index in AssetListItemSkeleton(index: index) }
        } else {
          section(L.t("exchange.token_sections.favoriteTokenSection"), id: "favorites", tokens: favoriteTokens)
          section(L.t("exchange.token_sections.verifiedTokenSection"), id: "verified", tokens: Array(results.filter(\.isVerified).prefix(24)))
          if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            section(L.t("exchange.token_sections.unverifiedTokenSection"), id: "unverified", tokens: Array(results.filter { !$0.isVerified && $0.highLiquidity }.prefix(6)))
            section(L.t("exchange.token_sections.lowLiquidityTokenSection"), id: "low-liquidity", tokens: Array(results.filter { !$0.isVerified && !$0.highLiquidity }.prefix(6)))
          }
        }
      }
      .padding(.bottom, 24)
    }
    .scrollIndicators(.hidden)
    .scrollDismissesKeyboard(.interactively)
    }
    }
    .sheet(isPresented: $showingUnverified, onDismiss: {
      if let token = unverifiedToken {
        unverifiedToken = nil
        onSelect(token)
      }
    }) {
      if let token = unverifiedToken {
        ExplainSheet(type: .unverified(symbol: token.symbol, explorerURL: store.networks[token.chainId]?.defaultExplorer?.url.flatMap {
          URL(string: $0.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/address/" + token.address)
        }))
      }
    }
  }

  @ViewBuilder private func section(_ title: String, id: String, tokens: [DiscoverToken]) -> some View {
    if !tokens.isEmpty {
      let label = RText(title, .sub15, weight: .heavy,
                        color: id == "favorites" ? RColor.Legacy.yellowFavorite : Color(hex: 0x9DA0A8))
        .frame(maxWidth: .infinity, alignment: .leading)
      Group {
        if id == "verified" {
          label.overlay {
            LinearGradient(stops: [.init(color: Color(hex: 0x6AA2E3), location: 0),
                                   .init(color: Color(hex: 0xFF54BB), location: 0.2867132868),
                                   .init(color: Color(hex: 0xFFA230), location: 1)],
                           startPoint: .leading, endPoint: .trailing).mask(label)
          }
        } else {
          label
        }
      }
      .padding(.leading, 20)
      .frame(maxWidth: .infinity, minHeight: 25, alignment: .leading)
      .accessibilityIdentifier("\(id)-\(id == "favorites" ? 0 : 1)")
      ForEach(tokens) { token in
        HStack(spacing: 0) {
          Button {
            if token.isVerified {
              onSelect(token)
            } else {
              UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
              unverifiedToken = token
              showingUnverified = true
            }
          } label: {
            HStack(spacing: 10) {
              RainbowCoinIcon(icon: token.iconURL.flatMap(URL.init(string:)), symbol: token.symbol, size: 40,
                chainBadge: token.chainId == 1 ? nil : store.networks[token.chainId]?.icons?.badgeURL.flatMap(URL.init(string:)))
              VStack(alignment: .leading, spacing: 8) {
                RText(token.name, .sub15Semibold, token: .primary, numberOfLines: 1)
                RText(token.symbol, .caption13, weight: .medium, color: RColor.Legacy.blueGreyDark50, numberOfLines: 1)
              }
              Spacer(minLength: 0)
            }
            .padding(.leading, 19)
            .frame(maxWidth: .infinity, minHeight: 59, alignment: .leading)
            .contentShape(Rectangle())
          }
          .buttonStyle(.pressAnimation())
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("discover-currency-select-list-exchange-coin-row-\(token.symbol)-\(token.chainId)")
          HStack(spacing: 4) {
            if !token.isNativeAsset {
              Menu {
                Button(L.t("exchange.coin_row.copy_contract_address")) { UIPasteboard.general.string = token.address }
                if let base = store.networks[token.chainId]?.defaultExplorer?.url,
                   let url = URL(string: base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/address/" + token.address) {
                  Link(L.t("exchange.coin_row.view_on", ["blockExplorerName": store.networks[token.chainId]?.defaultExplorer?.label ?? "Explorer"]), destination: url)
                }
              } label: {
                actionIcon("\u{100173}", size: 16, color: RColor.Legacy.blueGreyDark.opacity(0.3))
              }
              .accessibilityLabel("Token info")
            }
            if token.chainId == 1 {
              let favorite = store.favoritesStore.contains(token)
              Button {
                store.toggleFavorite(token)
              } label: {
                actionIcon("\u{1002C3}", size: 13, color: favorite ? RColor.Legacy.yellowFavorite : RColor.Legacy.blueGreyDark.opacity(0.2))
              }
              .accessibilityLabel(favorite ? "Remove from Favorites" : "Add to Favorites")
            }
          }
          .padding(.trailing, 17.5)
          .frame(width: 92, height: 59, alignment: .trailing)
        }
      }
    }
  }

  private func actionIcon(_ glyph: String, size: CGFloat, color: Color) -> some View {
    Text(glyph).font(.custom(RainbowWeight.bold.rawValue, size: size))
      .foregroundStyle(color)
      .frame(width: 30, height: 30)
      .background(RColor.fillTertiary, in: Circle())
  }
}

private struct DiscoverTokenCard: View {
  let token: DiscoverMarketToken
  let tile: Bool
  var flexible = false
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage("nativeCurrency") private var currencyCode = "USD"
  @State private var liveTokens = LiveTokenStore()
  @State private var chartPoints: [Double]?
  @State private var accent = Color.clear

  private var livePrice: Double { liveTokens.quote?.value ?? token.price }
  private var liveChange: Double { liveTokens.quote?.dayChange ?? token.change }
  private var points: [Double] { chartPoints ?? token.points }

  private var changeColor: Color {
    liveChange > 0 ? RColor.positive : liveChange < 0 ? RColor.negative : RColor.labelTertiary
  }
  private var price: String {
    livePrice >= 1 ? AmountFormatting.nativeDisplay(Decimal(livePrice)) : NativeCurrency.selected.symbol + AmountFormatting.significantDecimals(Decimal(livePrice), decimals: 8)
  }
  private var change: String {
    String(format: "%@ %.2f%%", liveChange >= 0 ? "↑" : "↓", abs(liveChange))
  }
  private func icon(size: CGFloat, textSize: CGFloat) -> some View {
    ZStack {
      Circle().strokeBorder(accent, lineWidth: 8.0 / 3)
      if let url = token.iconURL {
        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
          .frame(width: size - 8, height: size - 8).clipShape(Circle())
      } else {
        RText(String(token.name.prefix(1)), RainbowType(size: textSize, lineHeight: textSize + 4, tracking: 0, weight: .heavy), color: accent)
      }
    }.frame(width: size, height: size)
  }
  var body: some View {
    Group {
      if tile {
        VStack(alignment: .leading, spacing: 0) {
          HStack(alignment: .top) {
            icon(size: 52, textSize: 17)
            Spacer(minLength: 0)
            RText(change, .sub15, weight: .bold, color: changeColor)
          }
          ZStack {
            DiscoverSparkline(points: points, filled: true)
              .fill(LinearGradient(colors: [changeColor.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
            DiscoverSparkline(points: points)
              .stroke(changeColor, style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
          }.frame(height: 52).padding(.top, 6)
          Spacer(minLength: 0)
          VStack(alignment: .leading, spacing: 12) {
            RText(token.name, .body17, weight: .bold, numberOfLines: 1)
            RText(price, .sub15, weight: .bold, token: .labelSecondary, numberOfLines: 1)
          }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 18)
        .frame(maxWidth: flexible ? .infinity : nil, minHeight: 186, maxHeight: 186, alignment: .topLeading)
        .frame(width: flexible ? nil : 176)
        .background(RoundedRectangle(cornerRadius: 24).fill(colorScheme == .dark ? Color(hex: 0x202429).opacity(0.4) : Color.white.opacity(0.92)))
        .overlay(RoundedRectangle(cornerRadius: 24).fill(LinearGradient(colors: [accent.opacity(colorScheme == .dark ? 0.16 : 0.06), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.05 : 0.8), lineWidth: 5.0 / 3))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.06), radius: 24, y: 4)
      } else {
        HStack(spacing: 12) {
          icon(size: 48, textSize: 15)
          VStack(alignment: .leading, spacing: 12) {
            RText(token.name, .body17, weight: .bold, numberOfLines: 1)
            HStack(spacing: 8) {
              RText(price, .caption13, weight: .bold, token: .labelSecondary)
              RText(change, .caption13, weight: .bold, color: changeColor)
            }
          }
        }
        .padding(.leading, 10).padding(.trailing, 22).frame(height: 68)
        .background(Capsule().fill(colorScheme == .dark ? Color(hex: 0x202429).opacity(0.3) : .clear))
        .overlay(Capsule().fill(LinearGradient(colors: [accent.opacity(colorScheme == .dark ? 0.16 : 0.06), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false))
        .overlay(Capsule().strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.05 : 0.8)))
      }
    }
    .task(id: "\(token.id)-\(colorScheme)") {
      let color = await AssetColor.color(for: token.walletAsset(networks: [:]), isDark: colorScheme == .dark)
      if !Task.isCancelled { accent = color }
    }
    .task(id: "\(token.id)-\(currencyCode)-\(scenePhase)") {
      guard scenePhase == .active else { return }
      while !Task.isCancelled {
        try? await liveTokens.refresh(address: token.address, chainId: token.chainId, currency: currencyCode)
        do { try await Task.sleep(for: LiveTokenStore.refreshInterval) } catch { return }
      }
    }
    .task(id: "\(token.id)-\(currencyCode)-\(scenePhase)") {
      chartPoints = nil
      guard scenePhase == .active else { return }
      let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { priceCharts { day { points } } } }"
      while !Task.isCancelled {
        if let result = try? await ExternalTokenCache.fetch(address: token.address, chainID: token.chainId, currency: currencyCode, query: query),
           !Task.isCancelled,
           let charts = result["priceCharts"] as? [String: Any],
           let day = charts["day"] as? [String: Any],
           let rawPoints = day["points"] as? [[Double]] {
          chartPoints = rawPoints.compactMap { $0.count >= 2 && $0[1].isFinite ? $0[1] : nil }
        }
        do { try await Task.sleep(for: .seconds(120)) } catch { return }
      }
    }
  }
}
