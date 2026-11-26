// Port of src/features/discover/components/DiscoverSection.tsx
// DiscoverSection.tsx:38-43; MarketList.tsx:58-73; MarketCell.tsx:22,46-47,65-135.
// Sections follow the Firestore surface; loading cards preserve RN's dimensions.
import SwiftUI

struct DiscoverSections: View {
  let surface: DiscoverSurfaceStore
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var selectedEvent: PolymarketEvent?
  let tab: String
  let onSelect: (DiscoverMarketToken) -> Void

  var body: some View {
    ScrollView {
      if let sections = surface.tabs.first(where: { $0.id == tab })?.items {
        VStack(alignment: .leading, spacing: 32) {
          ForEach(sections) { section in
            if (section.display == "market_pill.carousel" || section.display == "market_tile.carousel"),
               let placement = section.placement {
              let items = surface.perps[placement]
              if (surface.placementSources[placement] != "hyperliquid" || remoteConfig.bool("perps_enabled")) &&
                  (items == nil || !(items?.isEmpty ?? true)) {
                VStack(alignment: .leading, spacing: 20) {
                  title(section)
                  ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                      if let items {
                        ForEach(items) { market in
                          Button { router.present(.perps) } label: {
                            DiscoverPerpCard(market: market, tile: section.display == "market_tile.carousel")
                          }.buttonStyle(.plain)
                        }
                      } else {
                        ForEach(0..<5) { _ in
                          BlockSkeleton(borderRadius: section.display == "market_tile.carousel" ? 24 : 99)
                            .frame(width: section.display == "market_tile.carousel" ? 176 : 220,
                                   height: section.display == "market_tile.carousel" ? 186 : 68)
                        }
                      }
                    }.padding(.horizontal, 12)
                  }.scrollIndicators(.hidden)
                }
              }
            } else if section.display == "market_cell.list", let placement = section.placement {
              let items = surface.tokens[placement]
              let perpItems = surface.perps[placement]
              if (surface.placementSources[placement] != "hyperliquid" || remoteConfig.bool("perps_enabled")) &&
                  (items == nil && perpItems == nil || !(items?.isEmpty ?? true) || !(perpItems?.isEmpty ?? true)) {
                VStack(alignment: .leading, spacing: 20) {
                  title(section)
                  VStack(spacing: 8) {
                    if let items {
                      ForEach(items) { token in
                        Button { onSelect(token) } label: { DiscoverMarketRow(token: token) }
                          .buttonStyle(.plain)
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
                  title(section)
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
        .padding(.bottom, 100)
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
    .scrollIndicators(.hidden)
    .sheet(item: $selectedEvent) { event in
      NavigationStack { PolymarketEventScreen(eventId: event.id) }
    }
  }

  private func title(_ section: DiscoverSurfaceNode) -> some View {
    let localized = L.t("discover.sections.\(section.id)")
    return RText(localized.hasPrefix("[missing ") ? section.label : localized, .heading22, weight: .heavy)
      .padding(.leading, 24)
  }
}

private struct DiscoverPerpCard: View {
  let market: PerpsMarket
  let tile: Bool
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
        VStack(alignment: .leading, spacing: 6) {
          HStack { icon(size: 52); Spacer(); changeText }
          DiscoverPerpSparkline(market: market).frame(height: 52)
          RText(market.metadata?.name ?? market.symbol, .body17, weight: .bold, numberOfLines: 1)
          priceText
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 18)
        .frame(width: 176, height: 186)
        .background(RColor.surfaceSecondaryElevated.opacity(0.4), in: RoundedRectangle(cornerRadius: 24))
      } else {
        HStack(spacing: 12) {
          icon(size: 48)
          VStack(alignment: .leading, spacing: 12) {
            RText(market.metadata?.name ?? market.symbol, .body17, weight: .bold, numberOfLines: 1)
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
    RText(AmountFormatting.nativeDisplay(Decimal(string: market.price) ?? 0), .caption13, weight: .bold, token: .labelSecondary)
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
    DiscoverSparkline(points: points)
      .stroke(positive ? RColor.positive : RColor.negative, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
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
      AsyncImage(url: token.iconURL) { image in image.resizable().scaledToFill() } placeholder: { Circle().fill(RColor.surfaceSecondaryElevated) }
        .frame(width: 40, height: 40).clipShape(Circle())
      VStack(alignment: .leading, spacing: 12) {
        RText(token.name, .body17, weight: .heavy, numberOfLines: 1)
        HStack(spacing: 8) {
          RText(token.price >= 1 ? AmountFormatting.nativeDisplay(Decimal(token.price)) : NativeCurrency.selected.symbol + AmountFormatting.significantDecimals(Decimal(token.price), decimals: 8), .sub15, weight: .bold, token: .labelSecondary)
          Image(systemName: token.change >= 0 ? "arrow.up" : "arrow.down")
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(changeColor)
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
    .task(id: token.id) {
      accent = await AssetColor.color(for: token.walletAsset(networks: [:]))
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
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        if store.isLoading && store.tokens.isEmpty && favoriteTokens.isEmpty {
          ForEach(0..<6) { index in AssetListItemSkeleton(index: index) }
        } else {
          section(L.t("exchange.token_sections.favoriteTokenSection"), tokens: favoriteTokens)
          section(L.t("exchange.token_sections.verifiedTokenSection"), tokens: Array(results.filter(\.isVerified).prefix(24)))
          if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            section(L.t("exchange.token_sections.unverifiedTokenSection"), tokens: Array(results.filter { !$0.isVerified && $0.highLiquidity }.prefix(6)))
            section(L.t("exchange.token_sections.lowLiquidityTokenSection"), tokens: Array(results.filter { !$0.isVerified && !$0.highLiquidity }.prefix(6)))
          }
          if results.isEmpty && favoriteTokens.isEmpty && !store.isLoading && !query.isEmpty {
            RText(L.t("token_search.nothing_found"), .body17Semibold, token: .labelSecondary)
              .frame(maxWidth: .infinity).padding(.top, 40)
          }
        }
      }
      .padding(.bottom, 24)
    }
    .scrollIndicators(.hidden)
    .scrollDismissesKeyboard(.interactively)
  }

  @ViewBuilder private func section(_ title: String, tokens: [DiscoverToken]) -> some View {
    if !tokens.isEmpty {
      RText(title, .caption13Semibold, token: .labelSecondary)
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 8)
      ForEach(tokens) { token in
        Button { onSelect(token) } label: {
          HStack(spacing: 10) {
            RainbowCoinIcon(icon: token.iconURL.flatMap(URL.init(string:)), symbol: token.symbol, size: 40,
              chainBadge: token.chainId == 1 ? nil : store.networks[token.chainId]?.icons?.badgeURL.flatMap(URL.init(string:)))
            VStack(alignment: .leading, spacing: 8) {
              RText(token.name, .deprecated16, token: .primary, numberOfLines: 1)
              RText(token.symbol, .deprecated14, color: RColor.Legacy.blueGreyDark50, numberOfLines: 1)
            }
            Spacer(minLength: 0)
            if store.favorites.contains(where: { $0.id == token.id }) {
              Image(systemName: "star.fill").foregroundStyle(Color.yellow50)
            }
          }
          .frame(height: 59)
          .padding(.horizontal, 19)
          .contentShape(Rectangle())
        }
        .buttonStyle(.pressAnimation())
        .contextMenu {
          Button(store.favorites.contains(where: { $0.id == token.id }) ? "Remove from Favorites" : "Add to Favorites") {
            store.toggleFavorite(token)
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
  }
}
